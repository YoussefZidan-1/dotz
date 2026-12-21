import QtQuick
import QtQuick.Shapes
import qs.theme

// Mania block meter: pure Qt Quick Scene Graph (Shape + Text.Outline).
// ZERO Canvas dual CPU+GPU bitmap buffers and ZERO CPU repaints while animating!
Item {
    id: root

    property real value: 0                  // 0..1
    property color color: Theme.gold
    property color trackColor: Theme.track
    property color inkColor: Theme.ink
    property color borderColor: Theme.white
    property int segments: 10
    property real slant: 8
    property real gap: 0.30
    property bool showText: true
    property string centerText: ""
    property real fontSize: 11
    property real displayValue: Math.max(0, Math.min(1, value))

    readonly property real bw: Math.max(1.5, Math.min(2.5, height * 0.12))
    readonly property real s: Math.min(slant, width * 0.28, height * 0.65)
    readonly property real m: bw + 2
    readonly property real ix0: m
    readonly property real ix1: Math.max(ix0, width - m)
    readonly property real iy0: m
    readonly property real iy1: Math.max(iy0, height - m)
    readonly property real si: Math.min(s, (ix1 - ix0) * 0.28, (iy1 - iy0) * 0.65)
    readonly property real span: Math.max(0, ix1 - si - ix0)
    readonly property int segCount: Math.max(1, segments)
    readonly property real segPad: (gap / segCount) * 0.5

    Behavior on displayValue {
        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
    }

    // Right-leaning slanted track (/)
    Shape {
        anchors.fill: parent
        ShapePath {
            fillColor: root.trackColor
            strokeColor: root.borderColor
            strokeWidth: root.bw
            joinStyle: ShapePath.MiterJoin
            startX: root.bw / 2 + root.s
            startY: root.bw / 2
            PathLine { x: Math.max(0, root.width - root.bw / 2); y: root.bw / 2 }
            PathLine { x: Math.max(0, root.width - root.bw / 2 - root.s); y: Math.max(0, root.height - root.bw / 2) }
            PathLine { x: root.bw / 2; y: Math.max(0, root.height - root.bw / 2) }
            PathLine { x: root.bw / 2 + root.s; y: root.bw / 2 }
        }
    }

    // Filled flat segments (GPU-batched scene-graph triangles!)
    Repeater {
        model: root.segCount
        Shape {
            id: seg
            required property int index
            readonly property real f: Math.max(0, Math.min(1, root.displayValue * root.segCount - index))
            readonly property real u0: index / root.segCount + root.segPad
            readonly property real u1: (index + 1) / root.segCount - root.segPad
            readonly property real ue: u0 + (u1 - u0) * f
            readonly property real bx0: root.ix0 + u0 * root.span
            readonly property real bx1: root.ix0 + ue * root.span
            anchors.fill: parent
            visible: f > 0 && root.span > 0 && root.iy1 > root.iy0 && bx1 > bx0

            ShapePath {
                fillColor: root.color
                strokeWidth: 0
                startX: seg.bx0 + root.si
                startY: root.iy0
                PathLine { x: seg.bx1 + root.si; y: root.iy0 }
                PathLine { x: seg.bx1; y: root.iy1 }
                PathLine { x: seg.bx0; y: root.iy1 }
                PathLine { x: seg.bx0 + root.si; y: root.iy0 }
            }
        }
    }

    // Crisp native-outlined value label (1 scene-graph node!)
    Text {
        visible: root.showText
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 1
        text: root.centerText.length > 0 ? root.centerText : Math.round(root.displayValue * 100) + "%"
        font.family: Theme.monoFamily
        font.pixelSize: root.fontSize
        color: Theme.white
        style: Text.Outline
        styleColor: root.inkColor
        textFormat: Text.PlainText
    }
}
