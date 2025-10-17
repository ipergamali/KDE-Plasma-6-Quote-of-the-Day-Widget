import QtQuick 6.5
import QtQuick.Controls 6.5 as Controls
import QtQuick.Layouts 6.5
import QtQuick.Effects 6.5
import org.kde.plasma.core 2.0 as PlasmaCore
import org.kde.plasma.plasma5support 2.0 as PlasmaSupport
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasmoid 2.0

Item {
    id: root
    width: PlasmaCore.Units.gridUnit * 20
    height: PlasmaCore.Units.gridUnit * 14

    property string quoteText: ""
    property string authorText: ""
    property string statusText: ""
    property bool loading: false

    readonly property string scriptPath: plasmoid.file("scripts", "fetch_quotes.py")

    function shellQuote(path) {
        return "'" + path.replace(/'/g, "'\\''") + "'";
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
        statusText = forceRefresh ? qsTr("Refreshing quote…") : qsTr("Loading quote…");
        quoteRunner.connectSource(command);
    }

    function applyQuote(data) {
        quoteChangeAnimation.incoming = data;
        if (quoteCard.opacity >= 0.99) {
            quoteChangeAnimation.restart();
        } else {
            quoteText = data.quote;
            authorText = data.author || "";
            quoteCard.opacity = 1;
        }
    }

    Timer {
        id: dailyTimer
        interval: 24 * 60 * 60 * 1000
        repeat: true
        onTriggered: fetchQuote(false)
    }

    SequentialAnimation {
        id: quoteChangeAnimation
        property var incoming: null

        NumberAnimation {
            target: quoteCard
            property: "opacity"
            to: 0
            duration: 160
            easing.type: Easing.InOutQuad
        }

        ScriptAction {
            script: {
                if (quoteChangeAnimation.incoming) {
                    quoteText = quoteChangeAnimation.incoming.quote;
                    authorText = quoteChangeAnimation.incoming.author || "";
                }
            }
        }

        NumberAnimation {
            target: quoteCard
            property: "opacity"
            to: 1
            duration: 260
            easing.type: Easing.InOutQuad
        }
    }

    PlasmaSupport.DataSource {
        id: quoteRunner
        engine: "executable"

        onNewData: function (source, data) {
            quoteRunner.disconnectSource(source);
            loading = false;

            var exitCode = data["exitCode"];
            var stdout = (data["stdout"] || "").trim();
            var stderr = (data["stderr"] || "").trim();

            if (exitCode !== 0) {
                statusText = stderr.length ? stderr : qsTr("Failed to retrieve quote.");
                return;
            }

            if (!stdout.length) {
                statusText = qsTr("No quote returned from helper.");
                return;
            }

            var payload;
            try {
                payload = JSON.parse(stdout);
            } catch (error) {
                statusText = qsTr("Received malformed data.");
                return;
            }

            if (!payload.quote) {
                statusText = qsTr("Quote data is empty.");
                return;
            }

            statusText = payload.cached ? qsTr("Showing saved quote (offline).") : "";
            applyQuote(payload);
            dailyTimer.restart();
        }
    }

    Component.onCompleted: {
        console.log("[QuoteOfTheDay] Helper script:", scriptPath);
        quoteCard.opacity = 0;
        fetchQuote(false);
        dailyTimer.start();
    }

    Item {
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: PlasmaCore.Units.largeSpacing
            spacing: PlasmaCore.Units.mediumSpacing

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
                Layout.preferredHeight: PlasmaCore.Units.gridUnit * 8

                Rectangle {
                    anchors.fill: quoteCard
                    anchors.margins: PlasmaCore.Units.smallSpacing * -0.5
                    color: Qt.rgba(0, 0, 0, 0.16)
                    radius: PlasmaCore.Units.largeSpacing * 1.1
                    visible: quoteCard.opacity > 0.0
                    opacity: 0.35
                    z: -1
                }

                Rectangle {
                    id: quoteCard
                    anchors.fill: parent
                    anchors.margins: PlasmaCore.Units.smallSpacing
                    color: PlasmaCore.Theme.backgroundColor
                    radius: PlasmaCore.Units.largeSpacing
                    border.width: 1
                    border.color: PlasmaCore.Theme.alternateBackgroundColor
                    opacity: 0

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: PlasmaCore.Units.largeSpacing
                        spacing: PlasmaCore.Units.mediumSpacing

                        Controls.Label {
                            id: quoteLabel
                            text: quoteText.length ? "\u201c" + quoteText + "\u201d" : ""
                            font.italic: true
                            wrapMode: Text.WordWrap
                            horizontalAlignment: Text.AlignHCenter
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.alignment: Qt.AlignHCenter
                            maximumLineCount: 6
                            elide: Text.ElideRight
                        }

                        Controls.Label {
                            id: authorLabel
                            visible: authorText.length > 0
                            text: authorText
                            font.bold: true
                            horizontalAlignment: Text.AlignHCenter
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                        }
                    }
                }

                Controls.BusyIndicator {
                    anchors.centerIn: quoteCard
                    running: loading
                    visible: running
                    implicitWidth: PlasmaCore.Units.gridUnit * 2
                    implicitHeight: PlasmaCore.Units.gridUnit * 2
                }
            }

            PlasmaComponents.Label {
                visible: statusText.length > 0
                text: statusText
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                Layout.fillWidth: true
                font.italic: true
                color: loading ?
                           PlasmaCore.Theme.neutralTextColor :
                           (statusText === qsTr("Showing saved quote (offline).") ?
                                PlasmaCore.Theme.neutralTextColor :
                                PlasmaCore.Theme.negativeTextColor)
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
}
