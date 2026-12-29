import QtQuick
import qs.theme

// Authentic Minecraft Java Edition stepped-corner beveled stone GUI panel!
// Zero Canvas FBOs, zero hardcoded hexes — 100% reactive to ANY Color Theme!
Item {
    id: root
    property color faceColor: Theme.surface
    property color lightBevel: Theme.bevelLight
    property color darkBevel: Theme.bevelDark
    property color outlineColor: Theme.borderStrong
    property int bevel: 2
    property int pad: 8
    default property alias content: inner.data

    // Stepped 2px outer black border (missing 2x2 outer corner pixels just like Java Edition!)
    Rectangle { x: 2; y: 0; width: Math.max(0, root.width - 4); height: root.height; color: root.outlineColor }
    Rectangle { x: 0; y: 2; width: root.width; height: Math.max(0, root.height - 4); color: root.outlineColor }

    // Main stone face
    Rectangle {
        x: 2; y: 2
        width: Math.max(0, root.width - 4)
        height: Math.max(0, root.height - 4)
        color: root.faceColor
    }

    // Crisp top-left highlight bevel
    Rectangle { x: 2; y: 2; width: Math.max(0, root.width - 4 - root.bevel); height: root.bevel; color: root.lightBevel }
    Rectangle { x: 2; y: 2; width: root.bevel; height: Math.max(0, root.height - 4 - root.bevel); color: root.lightBevel }

    // Crisp bottom-right shadow bevel
    Rectangle { x: 2 + root.bevel; y: root.height - 2 - root.bevel; width: Math.max(0, root.width - 4 - root.bevel); height: root.bevel; color: root.darkBevel }
    Rectangle { x: root.width - 2 - root.bevel; y: 2 + root.bevel; width: root.bevel; height: Math.max(0, root.height - 4 - root.bevel); color: root.darkBevel }

    // Signature Java stepped neutral corner pixels (top-right & bottom-left)
    Rectangle { x: root.width - 2 - root.bevel; y: 2; width: root.bevel; height: root.bevel; color: root.faceColor }
    Rectangle { x: 2; y: root.height - 2 - root.bevel; width: root.bevel; height: root.bevel; color: root.faceColor }

    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: 2 + root.bevel + root.pad
    }
}
