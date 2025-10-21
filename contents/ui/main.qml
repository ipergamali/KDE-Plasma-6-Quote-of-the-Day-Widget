import QtQuick
import org.kde.plasma.plasmoid 2.0

PlasmoidItem {
    id: root
    readonly property url plasmaSource: Qt.resolvedUrl("QuoteViewPlasma6.qml")
    readonly property url fallbackSource: Qt.resolvedUrl("QuoteViewFallback.qml")

    implicitWidth: viewLoader.item ? viewLoader.item.implicitWidth : 360
    implicitHeight: viewLoader.item ? viewLoader.item.implicitHeight : 200
    width: implicitWidth
    height: implicitHeight

    Loader {
        id: viewLoader
        anchors.fill: parent
        active: true

        property bool usingFallback: false

        function currentErrorString() {
            const component = sourceComponent;
            if (component && component.status === Component.Error) {
                return component.errorString();
            }
            return qsTr("Unknown loader error.");
        }

        onStatusChanged: {
            if (status === Loader.Error && !usingFallback) {
                const message = currentErrorString();
                console.warn("[QuoteOfTheDay] Plasma runtime missing:", message);
                usingFallback = true;
                setSource(fallbackSource, { errorMessage: message });
            }
        }
    }

    Component.onCompleted: {
        viewLoader.usingFallback = false;
        viewLoader.setSource(plasmaSource);
    }
}
