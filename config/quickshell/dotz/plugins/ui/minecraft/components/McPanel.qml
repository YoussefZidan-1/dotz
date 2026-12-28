import QtQuick
import qs.theme

// Beveled GUI Stone Panel — 100% reactive to ANY Color Theme!
Rectangle {
    id: root
    property color faceColor: Theme.surface
    property color lightBevel: Theme.bevelLight
    property color darkBevel: Theme.bevelDark
    property color outlineColor: Theme.borderStrong
    property int bevel: 2
    property int pad: 8
    default property alias content: inner.data

    color: root.faceColor
    border.color: root.outlineColor
    border.width: 2

    Rectangle { x: 2; y: 2; width: Math.max(0, parent.width - 4); height: root.bevel; color: root.lightBevel }
    Rectangle { x: 2; y: 2; width: root.bevel; height: Math.max(0, parent.height - 4); color: root.lightBevel }
    Rectangle { x: 2; y: parent.height - 2 - root.bevel; width: Math.max(0, parent.width - 4); height: root.bevel; color: root.darkBevel }
    Rectangle { x: parent.width - 2 - root.bevel; y: 2; width: root.bevel; height: Math.max(0, parent.height - 4); color: root.darkBevel }

    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: 2 + root.bevel + root.pad
    }
}
