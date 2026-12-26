import QtQuick
import qs.theme

// Authentic Minecraft GUI Stone Panel — theme-reactive for BOTH Light Classic & Dark Deepslate!
Rectangle {
    id: root
    property color faceColor: Theme.canvas
    property color lightBevel: Theme.isDark ? "#4E4E4E" : "#FFFFFF"
    property color darkBevel: Theme.isDark ? "#0F0F0F" : "#555555"
    property color outlineColor: Theme.outline
    property int bevel: 2
    property int pad: 8
    default property alias content: inner.data

    color: root.faceColor
    border.color: root.outlineColor
    border.width: 2

    // Top white highlight
    Rectangle { x: 2; y: 2; width: Math.max(0, parent.width - 4); height: root.bevel; color: root.lightBevel }
    // Left white highlight
    Rectangle { x: 2; y: 2; width: root.bevel; height: Math.max(0, parent.height - 4); color: root.lightBevel }
    // Bottom dark shadow
    Rectangle { x: 2; y: parent.height - 2 - root.bevel; width: Math.max(0, parent.width - 4); height: root.bevel; color: root.darkBevel }
    // Right dark shadow
    Rectangle { x: parent.width - 2 - root.bevel; y: 2; width: root.bevel; height: Math.max(0, parent.height - 4); color: root.darkBevel }

    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: 2 + root.bevel + root.pad
    }
}
