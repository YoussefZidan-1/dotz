import QtQuick
import qs.theme

// Expressive Sonic Mania morphing PLAY <-> PAUSE button!
// Smoothly interpolates two 4-vertex polygons so the solid ▶ triangle splits
// apart into two ❚❚ pause bars (and merges right back into ▶) with OutBack
// spring overshoot, crisp black outline, and crimson hover under-bar.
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

    // Continuous morph parameter: 0 = PLAY triangle, 1 = PAUSE twin bars
    property real morph: playing ? 1.0 : 0.0
    Behavior on morph {
        NumberAnimation {
            duration: 240
            easing.type: Easing.OutBack
            easing.overshoot: 1.45
        }
    }

    onMorphChanged: iconCanvas.requestPaint()
    onHoveredChanged: iconCanvas.requestPaint()
    onEnabledChanged: iconCanvas.requestPaint()

    implicitWidth: barWidth + shadowSize
    implicitHeight: barHeight + 14
    opacity: enabled ? 1.0 : 0.45

    // Main black slanted bar anchored bottom so morphing shape pops above!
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

    // Morphing geometric shape floating slightly above the bar edge!
    Canvas {
        id: iconCanvas
        width: root.iconSize + 10
        height: root.iconSize + 10
        anchors.horizontalCenter: bar.horizontalCenter
        anchors.horizontalCenterOffset: -bar.lift
        y: root.hovered ? (bar.y - height * 0.34) : (bar.y - height * 0.16)
        scale: root.held ? 0.90 : (root.hovered ? 1.14 : 1.0)
        transformOrigin: Item.Bottom

        Behavior on y { SpringAnimation { spring: 6.2; damping: 0.34 } }
        Behavior on scale { SpringAnimation { spring: 6.0; damping: 0.32 } }

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const w = width
            const h = height
            const s = Math.min(w, h) - 10
            const ox = (w - s) / 2
            const oy = (h - s) / 2
            const t = Math.max(0, Math.min(1.18, root.morph))
            // Clamp polygon lerp strictly to 0..1 while allowing subtle scale bounce on overshoot
            const u = Math.max(0, Math.min(1, t))
            const bounce = t > 1 ? (1 + (t - 1) * 0.35) : 1.0

            function lerp(a, b, f) { return a + (b - a) * f }

            ctx.save()
            ctx.translate(w / 2, h / 2)
            ctx.scale(bounce, bounce)
            ctx.translate(-w / 2, -h / 2)

            // Play triangle (split vertically at center into left half + right half)
            const triL = ox + s * 0.12
            const triM = ox + s * 0.56
            const triR = ox + s * 0.94
            const triT = oy + s * 0.06
            const triB = oy + s * 0.94
            const cy = oy + s * 0.50
            const triMT = lerp(triT, cy, (triM - triL) / (triR - triL))
            const triMB = lerp(triB, cy, (triM - triL) / (triR - triL))

            // Pause twin vertical bars
            const barW = s * 0.27
            const pL0 = ox + s * 0.14
            const pL1 = pL0 + barW
            const pR1 = ox + s * 0.86
            const pR0 = pR1 - barW
            const pT = oy + s * 0.10
            const pB = oy + s * 0.90

            // Left polygon: left half of ▶  <-->  left ❚ bar
            const L = [
                [lerp(triL, pL0, u), lerp(triT, pT, u)],
                [lerp(triM, pL1, u), lerp(triMT, pT, u)],
                [lerp(triM, pL1, u), lerp(triMB, pB, u)],
                [lerp(triL, pL0, u), lerp(triB, pB, u)]
            ]

            // Right polygon: right tip of ▶  <-->  right ❚ bar
            const R = [
                [lerp(triM, pR0, u), lerp(triMT, pT, u)],
                [lerp(triR, pR1, u), lerp(cy, pT, u)],
                [lerp(triR, pR1, u), lerp(cy, pB, u)],
                [lerp(triM, pR0, u), lerp(triMB, pB, u)]
            ]

            function drawPoly(pts) {
                ctx.beginPath()
                ctx.moveTo(pts[0][0], pts[0][1])
                ctx.lineTo(pts[1][0], pts[1][1])
                ctx.lineTo(pts[2][0], pts[2][1])
                ctx.lineTo(pts[3][0], pts[3][1])
                ctx.closePath()
            }

            // Hard crisp black offset shadow
            ctx.save()
            ctx.translate(2.5, 3)
            ctx.fillStyle = Theme.ink
            drawPoly(L); ctx.fill()
            drawPoly(R); ctx.fill()
            ctx.restore()

            // Crisp thick black outline + gold/white flat Mania fill
            const fillTop = root.hovered ? Theme.gold : (root.playing ? Theme.gold : Theme.white)
            const fillBot = root.hovered ? Theme.goldDeep : (root.playing ? Theme.goldDeep : Theme.muted)
            const grad = ctx.createLinearGradient(0, oy, 0, oy + s)
            grad.addColorStop(0, fillTop)
            grad.addColorStop(0.55, fillTop)
            grad.addColorStop(0.56, fillBot)
            grad.addColorStop(1, fillBot)

            ctx.lineJoin = "miter"
            ctx.lineWidth = 5
            ctx.strokeStyle = Theme.ink
            drawPoly(L); ctx.stroke()
            drawPoly(R); ctx.stroke()

            ctx.fillStyle = grad
            drawPoly(L); ctx.fill()
            drawPoly(R); ctx.fill()

            ctx.restore()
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
