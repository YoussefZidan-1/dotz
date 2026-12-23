import QtQuick
import QtQuick.Shapes
import qs.theme

// Expressive Sonic Mania morphing PLAY <-> PAUSE button!
// Pure GPU vector Shape (zero Canvas FBOs or CPU rasterization).
Item {
    id: root

    property bool playing: false
    property bool enabled: true
    property real barWidth: 88
    property real barHeight: 40
    property real slant: 12
    property real iconSize: 28
    property real shadowSize: 5

    signal clicked()

    readonly property bool hovered: mouse.containsMouse && enabled
    readonly property bool held: mouse.pressed && enabled

    property real morph: playing ? 1.0 : 0.0
    Behavior on morph {
        NumberAnimation {
            duration: 240
            easing.type: Easing.OutBack
            easing.overshoot: 1.45
        }
    }

    implicitWidth: barWidth + shadowSize
    implicitHeight: barHeight + 14
    opacity: enabled ? 1.0 : 0.45

    Slant {
        id: bar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: root.shadowSize
        anchors.bottom: parent.bottom
        height: root.barHeight
        slant: root.slant
        fill: Theme.ink
        borderColor: root.hovered ? Theme.gold : Theme.ink
        borderWidth: root.hovered ? 2 : 0
        shadowVisible: true
        shadowColor: root.hovered ? Theme.crimson : (root.playing ? Theme.green : Theme.blue)
        shadowX: root.shadowSize
        shadowY: root.shadowSize
        lift: root.held ? -2 : (root.hovered ? 3 : 0)
    }

    Item {
        id: iconBox
        width: root.iconSize + 10
        height: root.iconSize + 10
        anchors.horizontalCenter: bar.horizontalCenter
        anchors.horizontalCenterOffset: -bar.lift
        y: root.hovered ? (bar.y - height * 0.34) : (bar.y - height * 0.16)
        scale: root.held ? 0.90 : (root.hovered ? 1.14 : 1.0)
        transformOrigin: Item.Bottom

        Behavior on y { SpringAnimation { spring: 6.2; damping: 0.34 } }
        Behavior on scale { SpringAnimation { spring: 6.0; damping: 0.32 } }

        Item {
            id: iconInner
            anchors.fill: parent
            readonly property real s: Math.min(width, height) - 10
            readonly property real ox: (width - s) / 2
            readonly property real oy: (height - s) / 2
            readonly property real t: Math.max(0, Math.min(1.18, root.morph))
            readonly property real u: Math.max(0, Math.min(1, t))
            readonly property real bounce: t > 1 ? (1 + (t - 1) * 0.35) : 1.0

            readonly property real triL: ox + s * 0.12
            readonly property real triM: ox + s * 0.56
            readonly property real triR: ox + s * 0.94
            readonly property real triT: oy + s * 0.06
            readonly property real triB: oy + s * 0.94
            readonly property real cy: oy + s * 0.50
            readonly property real triMT: triT + (cy - triT) * ((triM - triL) / (triR - triL))
            readonly property real triMB: triB + (cy - triB) * ((triM - triL) / (triR - triL))

            readonly property real pBarW: s * 0.27
            readonly property real pL0: ox + s * 0.14
            readonly property real pL1: pL0 + pBarW
            readonly property real pR1: ox + s * 0.86
            readonly property real pR0: pR1 - pBarW
            readonly property real pT: oy + s * 0.10
            readonly property real pB: oy + s * 0.90

            function lerp(a, b, f) { return a + (b - a) * f }

            readonly property real l0x: lerp(triL, pL0, u)
            readonly property real l0y: lerp(triT, pT, u)
            readonly property real l1x: lerp(triM, pL1, u)
            readonly property real l1y: lerp(triMT, pT, u)
            readonly property real l2x: lerp(triM, pL1, u)
            readonly property real l2y: lerp(triMB, pB, u)
            readonly property real l3x: lerp(triL, pL0, u)
            readonly property real l3y: lerp(triB, pB, u)

            readonly property real r0x: lerp(triM, pR0, u)
            readonly property real r0y: lerp(triMT, pT, u)
            readonly property real r1x: lerp(triR, pR1, u)
            readonly property real r1y: lerp(cy, pT, u)
            readonly property real r2x: lerp(triR, pR1, u)
            readonly property real r2y: lerp(cy, pB, u)
            readonly property real r3x: lerp(triM, pR0, u)
            readonly property real r3y: lerp(triMB, pB, u)

            readonly property color fillTop: root.hovered ? Theme.gold : (root.playing ? Theme.gold : Theme.white)
            readonly property color fillBot: root.hovered ? Theme.goldDeep : (root.playing ? Theme.goldDeep : Theme.muted)

            scale: bounce
            transformOrigin: Item.Center

            // Hard crisp black offset shadow
            Shape {
                x: 2.5
                y: 3
                width: iconInner.width
                height: iconInner.height
                ShapePath {
                    fillColor: Theme.ink
                    strokeWidth: 0
                    startX: iconInner.l0x; startY: iconInner.l0y
                    PathLine { x: iconInner.l1x; y: iconInner.l1y }
                    PathLine { x: iconInner.l2x; y: iconInner.l2y }
                    PathLine { x: iconInner.l3x; y: iconInner.l3y }
                    PathLine { x: iconInner.l0x; y: iconInner.l0y }
                }
                ShapePath {
                    fillColor: Theme.ink
                    strokeWidth: 0
                    startX: iconInner.r0x; startY: iconInner.r0y
                    PathLine { x: iconInner.r1x; y: iconInner.r1y }
                    PathLine { x: iconInner.r2x; y: iconInner.r2y }
                    PathLine { x: iconInner.r3x; y: iconInner.r3y }
                    PathLine { x: iconInner.r0x; y: iconInner.r0y }
                }
            }

            LinearGradient {
                id: faceGrad
                x1: 0; y1: iconInner.oy; x2: 0; y2: iconInner.oy + iconInner.s
                GradientStop { position: 0.0; color: iconInner.fillTop }
                GradientStop { position: 0.55; color: iconInner.fillTop }
                GradientStop { position: 0.56; color: iconInner.fillBot }
                GradientStop { position: 1.0; color: iconInner.fillBot }
            }

            // Crisp outlined front polygons with two-tone Mania gradient
            Shape {
                anchors.fill: parent
                ShapePath {
                    strokeColor: Theme.ink
                    strokeWidth: 5
                    joinStyle: ShapePath.MiterJoin
                    fillGradient: faceGrad
                    startX: iconInner.l0x; startY: iconInner.l0y
                    PathLine { x: iconInner.l1x; y: iconInner.l1y }
                    PathLine { x: iconInner.l2x; y: iconInner.l2y }
                    PathLine { x: iconInner.l3x; y: iconInner.l3y }
                    PathLine { x: iconInner.l0x; y: iconInner.l0y }
                }
                ShapePath {
                    strokeColor: Theme.ink
                    strokeWidth: 5
                    joinStyle: ShapePath.MiterJoin
                    fillGradient: faceGrad
                    startX: iconInner.r0x; startY: iconInner.r0y
                    PathLine { x: iconInner.r1x; y: iconInner.r1y }
                    PathLine { x: iconInner.r2x; y: iconInner.r2y }
                    PathLine { x: iconInner.r3x; y: iconInner.r3y }
                    PathLine { x: iconInner.r0x; y: iconInner.r0y }
                }
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
