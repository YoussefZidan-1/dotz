import QtQuick

// Authentic Minecraft Classic GUI Stone Panel (matched to Inventory.webp & IMG_4007.PNG.webp):
//   - Outer 2px #000000 ink outline
//   - Top/left 2px #FFFFFF raised highlight
//   - Bottom/right 2px #555555 bevel shadow
//   - Flat #C6C6C6 stone fill
Rectangle {
    id: root
    property color faceColor: "#C6C6C6"
    property color lightBevel: "#FFFFFF"
    property color darkBevel: "#555555"
    property color outlineColor: "#1E1E1E"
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
