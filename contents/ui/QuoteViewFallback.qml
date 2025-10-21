import QtQuick

Item {
    id: fallback
    property string errorMessage: ""
    implicitWidth: 360
    implicitHeight: 200

    Rectangle {
        anchors.fill: parent
        color: "#32161616"
        radius: 16
    }

    Column {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        Text {
            text: qsTr("Quote of the Day")
            font.pixelSize: 20
            font.bold: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: "#ffffff"
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Text {
            text: qsTr("Unable to load the Plasma view.")
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            color: "#ffffff"
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Text {
            visible: errorMessage.length > 0
            text: qsTr("Loader error: %1").arg(errorMessage)
            color: "#ffcccc"
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Text {
            text: qsTr("Install the required Plasma components and re-add the widget.")
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            color: "#ffffff"
            anchors.horizontalCenter: parent.horizontalCenter
        }
    }
}
