#!/usr/bin/env python3

"""
Helper script for the QuoteOfTheDay Plasma widget.

Fetches a random Latin quote from gnomikologikon.gr, stores the daily
selection in the user's data directory, and falls back to the cached
quote when the network is unavailable.
"""

from __future__ import annotations

import argparse
import json
import os
import random
import sys
import urllib.error
import urllib.request
from dataclasses import dataclass
from datetime import datetime, timezone
from html import unescape
from html.parser import HTMLParser
from pathlib import Path
from typing import List, Optional

DATA_URL = "https://www.gnomikologikon.gr/latin-quotes.html"
APP_NAME = "QuoteOfTheDay"
DEFAULT_USER_AGENT = f"{APP_NAME}/1.0 (+https://www.gnomikologikon.gr/latin-quotes.html)"


def user_cache_dir() -> Path:
    """Return the directory where we store the last fetched quote."""
    xdg_data_home = os.environ.get("XDG_DATA_HOME")
    if xdg_data_home:
        base = Path(xdg_data_home)
    else:
        base = Path.home() / ".local" / "share"
    return base / APP_NAME


LAST_QUOTE_FILE = user_cache_dir() / "last_quote.json"


@dataclass
class QuoteEntry:
    quote: str
    author: Optional[str]
    translation: Optional[str] = None


FALLBACK_QUOTES = [
    QuoteEntry("Alea iacta est.", "Gaius Iulius Caesar", "Ο κύβος ερρίφθη."),
    QuoteEntry("Carpe diem.", "Quintus Horatius Flaccus", "Άδραξε τη μέρα."),
    QuoteEntry("Fortes fortuna adiuvat.", "Terence", "Η τύχη βοηθά τους τολμηρούς."),
    QuoteEntry("Mens agitat molem.", "Vergilius", "Ο νους κινεί την ύλη."),
    QuoteEntry("Nosce te ipsum.", "Oracle of Delphi", "Γνώθι σαυτόν."),
    QuoteEntry("Per aspera ad astra.", "Seneca", "Μέσα από τις δυσκολίες στα άστρα."),
    QuoteEntry("Tempus fugit.", "Vergilius", "Ο χρόνος φεύγει."),
]


def _fallback_translation_for_quote(quote: str) -> Optional[str]:
    canonical = _normalise(quote)
    for entry in FALLBACK_QUOTES:
        if _normalise(entry.quote).lower() == canonical.lower():
            return entry.translation
    return None


def _ensure_translation(payload: Optional[dict]) -> bool:
    """Add a translation field to the payload when possible.

    Returns True if the payload was modified.
    """
    if not payload or payload.get("translation"):
        return False
    quote = payload.get("quote")
    if not isinstance(quote, str):
        return False
    translation = _fallback_translation_for_quote(quote)
    if translation:
        payload["translation"] = translation
        return True
    return False


class GnomikologikonParser(HTMLParser):
    """Extract quotes from the HTML table used on gnomikologikon.gr."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self._in_quote_cell = False
        self._collect_quote_text = False
        self._collect_author_text = False
        self._collect_translation_text = False
        self._skip_data = False
        self._quote_buffer: List[str] = []
        self._author_buffer: List[str] = []
        self._translation_buffer: List[str] = []
        self.quotes: List[QuoteEntry] = []

    def handle_starttag(self, tag: str, attrs) -> None:
        attrs_dict = dict(attrs)
        if tag == "td" and "quote" in attrs_dict.get("class", "").split():
            self._in_quote_cell = True
            self._collect_quote_text = True
            self._collect_author_text = False
            self._collect_translation_text = False
            self._quote_buffer.clear()
            self._author_buffer.clear()
            self._translation_buffer.clear()
            return

        if tag in {"script", "style"}:
            if self._in_quote_cell:
                self._skip_data = True
            return

        if not self._in_quote_cell:
            return

        if tag == "p":
            css_class = attrs_dict.get("class", "")
            class_list = css_class.split()
            if "auth0" in class_list:
                self._collect_author_text = True
                self._collect_translation_text = False
            else:
                self._collect_author_text = False
                if any(cls.startswith("trans") for cls in class_list) or attrs_dict.get("lang") == "el":
                    self._collect_translation_text = True
                else:
                    # Assume non-author paragraphs inside the quote cell hold translations.
                    self._collect_translation_text = True
            self._collect_quote_text = False
        elif tag == "br":
            if self._collect_quote_text:
                self._quote_buffer.append(" ")
            elif self._collect_author_text:
                self._author_buffer.append(" ")
            elif self._collect_translation_text:
                self._translation_buffer.append(" ")

    def handle_endtag(self, tag: str) -> None:
        if not self._in_quote_cell:
            return

        if tag in {"script", "style"}:
            self._skip_data = False
            return

        if tag == "td":
            self._finalise_entry()
        elif tag == "p" and self._collect_author_text:
            self._collect_author_text = False
        elif tag == "p" and self._collect_translation_text:
            self._collect_translation_text = False

    def handle_data(self, data: str) -> None:
        if not self._in_quote_cell or self._skip_data:
            return
        cleaned = data.strip()
        if not cleaned:
            return

        if self._collect_quote_text:
            self._quote_buffer.append(cleaned)
        elif self._collect_author_text:
            self._author_buffer.append(cleaned)
        elif self._collect_translation_text:
            self._translation_buffer.append(cleaned)

    def _finalise_entry(self) -> None:
        quote_text = _normalise(" ".join(self._quote_buffer))
        author_text = _normalise(" ".join(self._author_buffer))
        translation_text = _normalise(" ".join(self._translation_buffer))
        if translation_text and not _contains_greek_letters(translation_text):
            translation_text = ""
        if quote_text:
            self.quotes.append(
                QuoteEntry(
                    quote=quote_text,
                    author=author_text or None,
                    translation=translation_text or None,
                )
            )

        self._in_quote_cell = False
        self._collect_quote_text = False
        self._collect_author_text = False
        self._collect_translation_text = False
        self._skip_data = False
        self._quote_buffer.clear()
        self._author_buffer.clear()
        self._translation_buffer.clear()


def _normalise(text: str) -> str:
    text = unescape(text)
    return " ".join(text.split()).strip()


def _contains_greek_letters(text: str) -> bool:
    for char in text:
        code_point = ord(char)
        if 0x0370 <= code_point <= 0x03FF or 0x1F00 <= code_point <= 0x1FFF:
            return True
    return False


def fetch_remote_quotes(timeout: float = 15.0) -> List[QuoteEntry]:
    """Download and parse the quotes page."""
    request = urllib.request.Request(DATA_URL, headers={"User-Agent": DEFAULT_USER_AGENT})
    with urllib.request.urlopen(request, timeout=timeout) as response:
        charset = response.headers.get_content_charset() or "utf-8"
        html_doc = response.read().decode(charset, errors="replace")

    parser = GnomikologikonParser()
    parser.feed(html_doc)
    if not parser.quotes:
        raise RuntimeError("No quotes found in remote document.")
    return parser.quotes


def choose_quote(quotes: List[QuoteEntry]) -> QuoteEntry:
    rng = random.SystemRandom()
    return rng.choice(quotes)


def load_cached_quote() -> Optional[dict]:
    if not LAST_QUOTE_FILE.exists():
        return None
    try:
        with LAST_QUOTE_FILE.open("r", encoding="utf-8") as handler:
            return json.load(handler)
    except (OSError, json.JSONDecodeError):
        return None


def store_quote(payload: dict) -> None:
    LAST_QUOTE_FILE.parent.mkdir(parents=True, exist_ok=True)
    with LAST_QUOTE_FILE.open("w", encoding="utf-8") as handler:
        json.dump(payload, handler, ensure_ascii=False, indent=2)


def build_payload(
    entry: QuoteEntry,
    *,
    date_str: str,
    cached: bool,
    source: str = DATA_URL,
    fallback: bool = False,
) -> dict:
    now_iso = datetime.now(timezone.utc).isoformat()
    payload = {
        "quote": entry.quote,
        "author": entry.author,
        "date": date_str,
        "cached": cached,
        "fetched_at": now_iso,
        "source": source,
    }
    if entry.translation:
        payload["translation"] = entry.translation
    if fallback:
        payload["fallback"] = True
    return payload


def select_quote(force_refresh: bool) -> dict:
    today_str = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    cached_payload = load_cached_quote()

    if cached_payload and not force_refresh and cached_payload.get("date") == today_str:
        if _ensure_translation(cached_payload):
            store_quote(cached_payload)
        cached_payload["cached"] = True
        return cached_payload

    try:
        entry = choose_quote(fetch_remote_quotes())
        payload = build_payload(entry, date_str=today_str, cached=False)
        store_quote(payload)
        return payload
    except Exception as exc:  # noqa: BLE001
        if cached_payload:
            if _ensure_translation(cached_payload):
                store_quote(cached_payload)
            cached_payload["cached"] = True
            return cached_payload
        if FALLBACK_QUOTES:
            fallback_entry = choose_quote(FALLBACK_QUOTES)
            payload = build_payload(
                fallback_entry,
                date_str=today_str,
                cached=True,
                source="fallback",
                fallback=True,
            )
            store_quote(payload)
            return payload
        raise RuntimeError(f"Failed to fetch remote quotes and no fallback available: {exc}") from exc


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Fetch a random Latin quote.")
    parser.add_argument(
        "--force",
        action="store_true",
        help="Fetch a new quote even if one is already cached for today.",
    )
    args = parser.parse_args(argv)

    try:
        payload = select_quote(force_refresh=args.force)
    except Exception as error:  # noqa: BLE001
        print(json.dumps({"error": str(error)}), file=sys.stderr)
        return 1

    serialised = json.dumps(
        {
            "quote": payload.get("quote", ""),
            "author": payload.get("author"),
            "date": payload.get("date"),
            "cached": payload.get("cached", False),
            "fallback": payload.get("fallback", False),
            "translation": payload.get("translation"),
        },
        ensure_ascii=False,
    )
    print(serialised)
    return 0


if __name__ == "__main__":
    sys.exit(main())
