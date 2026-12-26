import QtQuick
import QtQuick.Shapes
import qs.theme

// Reusable Sonic Mania / PlayStation arcade password glyph (○ × □ △)
// with optional outline mode (front glyph) vs flat fill mode (trailing shadow).
Item {
    id: root
    required property int kind     // 0=circle, 1=cross, 2=square, 3=triangle
    required property real sz
    required property color fill
    property bool outlined: true

    width: sz
    height: sz

    // ○ CIRCLE
    Rectangle {
        visible: root.kind === 0
        anchors.centerIn: parent
        width: root.sz * 0.86
        height: width
        radius: width / 2
        color: "transparent"
        border.color: root.fill
        border.width: Math.max(4, Math.round(root.sz * 0.21))
    }
    Rectangle {
        visible: root.outlined && root.kind === 0
        anchors.centerIn: parent
        width: root.sz * 0.92
        height: width
        radius: width / 2
        color: "transparent"
        border.color: Theme.ink
        border.width: 2
    }

    // × CROSS
    Shape {
        visible: root.kind === 1
        anchors.fill: parent
        ShapePath {
            fillColor: root.fill
            strokeColor: root.outlined ? Theme.ink : "transparent"
            strokeWidth: root.outlined ? 2 : 0
            joinStyle: ShapePath.MiterJoin
            startX: root.sz * 0.24; startY: root.sz * 0.08
            PathLine { x: root.sz * 0.50; y: root.sz * 0.34 }
            PathLine { x: root.sz * 0.76; y: root.sz * 0.08 }
            PathLine { x: root.sz * 0.92; y: root.sz * 0.24 }
            PathLine { x: root.sz * 0.66; y: root.sz * 0.50 }
            PathLine { x: root.sz * 0.92; y: root.sz * 0.76 }
            PathLine { x: root.sz * 0.76; y: root.sz * 0.92 }
            PathLine { x: root.sz * 0.50; y: root.sz * 0.66 }
            PathLine { x: root.sz * 0.24; y: root.sz * 0.92 }
            PathLine { x: root.sz * 0.08; y: root.sz * 0.76 }
            PathLine { x: root.sz * 0.34; y: root.sz * 0.50 }
            PathLine { x: root.sz * 0.08; y: root.sz * 0.24 }
            PathLine { x: root.sz * 0.24; y: root.sz * 0.08 }
        }
    }

    // □ SQUARE
    Rectangle {
        visible: root.kind === 2
        anchors.centerIn: parent
        width: root.sz * 0.78
        height: width
        color: "transparent"
        border.color: root.fill
        border.width: Math.max(4, Math.round(root.sz * 0.20))
    }
    Rectangle {
        visible: root.outlined && root.kind === 2
        anchors.centerIn: parent
        width: root.sz * 0.86
        height: width
        color: "transparent"
        border.color: Theme.ink
        border.width: 2
    }

    // △ TRIANGLE
    Shape {
        visible: root.kind === 3
        anchors.fill: parent
        ShapePath {
            fillColor: root.fill
            strokeColor: root.outlined ? Theme.ink : "transparent"
            strokeWidth: root.outlined ? 2 : 0
            joinStyle: ShapePath.MiterJoin
            startX: root.sz * 0.50; startY: root.sz * 0.08
            PathLine { x: root.sz * 0.92; y: root.sz * 0.86 }
            PathLine { x: root.sz * 0.08; y: root.sz * 0.86 }
            PathLine { x: root.sz * 0.50; y: root.sz * 0.08 }
        }
        ShapePath {
            fillColor: root.outlined ? Theme.ink : "transparent"
            strokeWidth: 0
            startX: root.sz * 0.50; startY: root.sz * 0.42
            PathLine { x: root.sz * 0.67; y: root.sz * 0.72 }
            PathLine { x: root.sz * 0.33; y: root.sz * 0.72 }
            PathLine { x: root.sz * 0.50; y: root.sz * 0.42 }
        }
    }
}
