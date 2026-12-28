import QtQuick
import qs.theme

// Neutral core Kit Panel — zero skin art, 100% semantic ColorTheme tokens.
Rectangle {
    id: root

    property real padding: 16
    property bool showShadow: false
    property bool showDecor: false
    property bool animActive: root.visible
    default property alias content: inner.data

    color: Theme.surface
    radius: Math.max(8, Theme.radius)
    border.color: Theme.border
    border.width: 1

    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: root.padding
    }
}
