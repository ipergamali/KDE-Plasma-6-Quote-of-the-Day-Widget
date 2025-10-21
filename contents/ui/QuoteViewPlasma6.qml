import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami 2 as Kirigami
import org.kde.plasma.plasma5support as PlasmaSupport
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasmoid 2.0

Item {
    id: root
    width: Kirigami.Units.gridUnit * 20
    height: Kirigami.Units.gridUnit * 14
    implicitWidth: width
    implicitHeight: height

    property string quoteText: ""
    property string authorText: ""
    property string translationText: ""
    property string statusText: ""
    property bool loading: false
    property bool offlineFallback: false

    readonly property string scriptPath: resolveScriptPath()

    function resolveScriptPath() {
        if (plasmoid && typeof plasmoid.file === "function") {
            var url = plasmoid.file("scripts", "fetch_quotes.py");
            if (url && String(url).length > 0) {
                return normalisePath(url);
            }
            url = plasmoid.file("scripts/fetch_quotes.py");
            if (url && String(url).length > 0) {
                return normalisePath(url);
            }
        }
        var resolved = Qt.resolvedUrl("../scripts/fetch_quotes.py");
        if (resolved && String(resolved).length > 0) {
            return normalisePath(resolved);
        }
        console.warn("[QuoteOfTheDay] Unable to resolve helper script path.");
        return "";
    }

    function shellQuote(path) {
        return "'" + String(path).replace(/'/g, "'\\''") + "'";
    }

    function normalisePath(path) {
        if (!path) {
            return "";
        }
        var stringPath = String(path);
        if (stringPath.startsWith("file://")) {
            var trimmed = stringPath.slice(7);
            if (/^[A-Za-z]:/.test(trimmed)) {
                return decodeURIComponent(trimmed);
            }
            return decodeURIComponent(trimmed.startsWith("/") ? trimmed : "/" + trimmed);
        }
        return stringPath;
    }

    function buildCommand(forceRefresh) {
        if (!scriptPath || scriptPath.length === 0) {
            statusText = qsTr("Helper script not found.");
            return "";
        }
        var command = "python3 " + shellQuote(scriptPath);
        if (forceRefresh === true) {
            command += " --force";
        }
        return command;
    }

    function fetchQuote(forceRefresh) {
        var command = buildCommand(forceRefresh);
        if (!command.length) {
            loading = false;
            return;
        }

        loading = true;
        offlineFallback = false;
        statusText = forceRefresh ? qsTr("Refreshing quote…") : qsTr("Loading quote…");
        console.log("[QuoteOfTheDay] Running helper:", command);
        quoteRunner.connectSource(command);
    }

    Timer {
        id: dailyTimer
        interval: 24 * 60 * 60 * 1000
        repeat: true
        onTriggered: fetchQuote(false)
    }

    PlasmaSupport.DataSource {
        id: quoteRunner
        engine: "executable"

        onNewData: function (source, data) {
            quoteRunner.disconnectSource(source);
            loading = false;

            try {
                console.log("[QuoteOfTheDay] Data keys:", Object.keys(data));
            } catch (e) {
                console.log("[QuoteOfTheDay] Data keys unavailable");
            }
            var exitCode = data["exitCode"];
            if (exitCode === undefined) {
                exitCode = data["exit code"];
            }
            if (exitCode === undefined) {
                exitCode = 0;
            }
            var stdout = (data["stdout"] || "").trim();
            var stderr = (data["stderr"] || "").trim();
            console.log("[QuoteOfTheDay] Helper finished with code:", exitCode, "stdout:", stdout, "stderr:", stderr);

            if (exitCode !== 0) {
                if (stderr.length) {
                    try {
                        var errorPayload = JSON.parse(stderr);
                        if (errorPayload && errorPayload.error) {
                            statusText = errorPayload.error;
                        } else {
                            statusText = stderr;
                        }
                    } catch (parseError) {
                        statusText = stderr;
                    }
                } else {
                    statusText = qsTr("Failed to retrieve quote.");
                }
                console.error("[QuoteOfTheDay] Helper failed:", statusText);
                quoteText = "";
                authorText = "";
                translationText = "";
                quoteCard.opacity = 0;
                return;
            }

            if (!stdout.length) {
                statusText = qsTr("No quote returned from helper.");
                quoteText = "";
                authorText = "";
                translationText = "";
                quoteCard.opacity = 0;
                return;
            }

            var payload;
            try {
                payload = JSON.parse(stdout);
            } catch (error) {
                statusText = qsTr("Received malformed data.");
                console.error("[QuoteOfTheDay] Failed to parse helper output:", error);
                quoteText = "";
                authorText = "";
                translationText = "";
                quoteCard.opacity = 0;
                return;
            }

            quoteText = payload.quote || "";
            authorText = payload.author || "";
            translationText = payload.translation || "";
            offlineFallback = !!payload.fallback;

            if (!quoteText.length) {
                statusText = qsTr("Quote data is empty.");
                translationText = "";
                quoteCard.opacity = 0;
                return;
            }

            if (offlineFallback) {
                statusText = qsTr("Showing bundled quote (offline).");
            } else if (payload.cached) {
                statusText = qsTr("Showing saved quote (offline).");
            } else {
                statusText = "";
            }

            quoteCard.opacity = 1;
            dailyTimer.restart();
        }
    }

    Component.onCompleted: {
            quoteCard.opacity = 0;
            fetchQuote(false);
            dailyTimer.start();
        }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.mediumSpacing

        PlasmaComponents.Label {
            text: qsTr("Quote of the Day")
            font.pixelSize: PlasmaCore.Theme.defaultFont.pixelSize * 1.4
            font.bold: true
            horizontalAlignment: Text.AlignHCenter
            Layout.alignment: Qt.AlignHCenter
            wrapMode: Text.NoWrap
        }

        Item {
            id: quoteContainer
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 8

            Rectangle {
                anchors.fill: quoteCard
                anchors.margins: Kirigami.Units.smallSpacing * -0.5
                color: Qt.rgba(0, 0, 0, 0.18)
                radius: Kirigami.Units.largeSpacing
                visible: quoteCard.opacity > 0.0
                opacity: 0.35
                z: -1
            }

            Rectangle {
                id: quoteCard
                anchors.fill: parent
                anchors.margins: Kirigami.Units.smallSpacing
                radius: Kirigami.Units.largeSpacing
                color: PlasmaCore.Theme.backgroundColor
                border.width: 1
                border.color: PlasmaCore.Theme.alternateBackgroundColor
                opacity: 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: 220
                        easing.type: Easing.InOutQuad
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.mediumSpacing

                    Controls.Label {
                        text: quoteText.length ? "\u201c" + quoteText + "\u201d" : ""
                        font.italic: true
                        wrapMode: Text.WordWrap
                        horizontalAlignment: Text.AlignHCenter
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        maximumLineCount: 6
                        elide: Text.ElideRight
                        color: PlasmaCore.Theme.negativeTextColor
                    }

                    Controls.Label {
                        visible: translationText.length > 0
                        text: translationText
                        wrapMode: Text.WordWrap
                        horizontalAlignment: Text.AlignHCenter
                        Layout.fillWidth: true
                        Layout.fillHeight: false
                        color: PlasmaCore.Theme.textColor
                    }

                    Controls.Label {
                        visible: authorText.length > 0
                        text: authorText
                        font.bold: true
                        font.pixelSize: PlasmaCore.Theme.defaultFont.pixelSize * 0.95
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                        color: PlasmaCore.Theme.positiveTextColor
                    }
                }
            }

            Controls.BusyIndicator {
                anchors.centerIn: quoteCard
                running: loading
                visible: running
                implicitWidth: Kirigami.Units.gridUnit * 2
                implicitHeight: Kirigami.Units.gridUnit * 2
            }
        }

        PlasmaComponents.Label {
            visible: statusText.length > 0
            text: statusText
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
            font.italic: true
            color: offlineFallback || loading
                   ? PlasmaCore.Theme.neutralTextColor
                   : PlasmaCore.Theme.negativeTextColor
        }

        PlasmaComponents.Label {
            visible: !loading && !quoteText.length
            text: qsTr("No quote available yet.")
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
        }

        Controls.Button {
            text: qsTr("🔄 Refresh Quote")
            Layout.alignment: Qt.AlignHCenter
            enabled: !loading
            onClicked: fetchQuote(true)
        }
    }
}
