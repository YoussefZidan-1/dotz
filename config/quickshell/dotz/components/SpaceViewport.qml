import QtQuick
import qs.theme

// Procedural deep-space diagonal-right-cut viewport inspired by the left window
// of the Sonic Mania Main Menu. Drawn completely in QML (no image files) with
// gentle retro twinkling pixel stars and 4-point sparkle glints.
Item {
    id: root

    property real cut: 110
    property real borderWidth: 4
    property color fill: Theme.night
    property color borderColor: Theme.ink
    property real padding: 20
    default property alias content: contentArea.data

    readonly property real effectiveCut: Math.min(root.cut, root.width * 0.42)

    Connections {
        target: Theme
        function onTransitionTokenChanged() { bgCanvas.requestPaint() }
    }

    // Static deep-space backdrop + faint distant pixel stars drawn once
    Canvas {
        id: bgCanvas
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            const w = width
            const h = height
            ctx.reset()
            if (w <= 10 || h <= 10) return

            const c = root.effectiveCut

            ctx.save()
            ctx.beginPath()
            ctx.moveTo(0, 0)
            ctx.lineTo(w, 0)
            ctx.lineTo(Math.max(0, w - c), h)
            ctx.lineTo(0, h)
            ctx.closePath()
            ctx.fillStyle = root.fill
            ctx.fill()
            ctx.clip()

            // Subtle deep-indigo horizon bands (static retro gradient steps)
            ctx.fillStyle = Theme.spaceTop
            ctx.fillRect(0, h * 0.60, w, h * 0.40)
            ctx.fillStyle = Theme.spaceBottom
            ctx.fillRect(0, h * 0.78, w, h * 0.22)

            // Faint static distant starfield
            let seed = 4219
            function rand() {
                seed = (seed * 16807) % 2147483647
                return (seed - 1) / 2147483646
            }
            const starColors = ["#2438C8", "#4838D8", "#2B88DD", "#7A8CE0", "#C8D4FF"]
            for (let i = 0; i < 88; i++) {
                const sx = Math.floor(rand() * w / 2) * 2
                const sy = Math.floor(rand() * h / 2) * 2
                ctx.fillStyle = starColors[Math.floor(rand() * starColors.length)]
                const big = rand() > 0.86
                ctx.fillRect(sx, sy, big ? 3 : 2, big ? 3 : 2)
            }

            ctx.restore()

            // Thick crisp black border around the diagonal viewport
            const bw = root.borderWidth
            const b = bw / 2
            ctx.beginPath()
            ctx.moveTo(b, b)
            ctx.lineTo(w - b, b)
            ctx.lineTo(Math.max(b, w - c - b), h - b)
            ctx.lineTo(b, h - b)
            ctx.closePath()
            ctx.lineWidth = bw
            ctx.strokeStyle = root.borderColor
            ctx.lineJoin = "miter"
            ctx.stroke()
        }
    }

    // Subtle twinkling retro pixel stars (all kept strictly inside the diagonal cut)
    Repeater {
        model: [
            { fx: 0.08, fy: 0.10, sz: 3, col: "#4BC8FF", dur: 1900, pause: 200, minOp: 0.22 },
            { fx: 0.28, fy: 0.07, sz: 2, col: "#FFFFFF", dur: 2400, pause: 700, minOp: 0.18 },
            { fx: 0.46, fy: 0.12, sz: 3, col: "#A878FF", dur: 1700, pause: 450, minOp: 0.25 },
            { fx: 0.64, fy: 0.08, sz: 2, col: "#58B8FF", dur: 2200, pause: 950, minOp: 0.20 },
            { fx: 0.80, fy: 0.14, sz: 3, col: "#FFFFFF", dur: 2600, pause: 300, minOp: 0.15 },
            { fx: 0.16, fy: 0.30, sz: 2, col: "#8C9CFF", dur: 2100, pause: 1100, minOp: 0.20 },
            { fx: 0.56, fy: 0.28, sz: 3, col: "#4BC8FF", dur: 1850, pause: 600, minOp: 0.25 },
            { fx: 0.72, fy: 0.36, sz: 2, col: "#A878FF", dur: 2300, pause: 150, minOp: 0.20 },
            { fx: 0.10, fy: 0.52, sz: 3, col: "#FFFFFF", dur: 2500, pause: 800, minOp: 0.20 },
            { fx: 0.40, fy: 0.48, sz: 2, col: "#58B8FF", dur: 2000, pause: 500, minOp: 0.22 },
            { fx: 0.62, fy: 0.54, sz: 3, col: "#C8B8FF", dur: 1950, pause: 1200, minOp: 0.25 },
            { fx: 0.22, fy: 0.72, sz: 3, col: "#4BC8FF", dur: 2250, pause: 350, minOp: 0.22 },
            { fx: 0.48, fy: 0.76, sz: 2, col: "#FFFFFF", dur: 1800, pause: 900, minOp: 0.18 },
            { fx: 0.34, fy: 0.90, sz: 3, col: "#A878FF", dur: 2400, pause: 600, minOp: 0.20 },
            { fx: 0.60, fy: 0.88, sz: 2, col: "#58B8FF", dur: 2150, pause: 250, minOp: 0.22 }
        ]

        Rectangle {
            required property var modelData
            // Stay safely left of the diagonal right edge
            readonly property real maxX: Math.max(12, root.width - root.effectiveCut * modelData.fy - 14)
            x: Math.min(maxX, Math.round(root.width * modelData.fx))
            y: Math.round(root.height * modelData.fy)
            width: modelData.sz
            height: modelData.sz
            color: modelData.col
            opacity: modelData.minOp

            SequentialAnimation on opacity {
                loops: Animation.Infinite
                running: root.visible && !Config.reducedMotion
                PauseAnimation { duration: modelData.pause }
                NumberAnimation { to: 1.0; duration: modelData.dur * 0.45; easing.type: Easing.InOutSine }
                NumberAnimation { to: modelData.minOp; duration: modelData.dur * 0.55; easing.type: Easing.InOutSine }
            }
        }
    }

    // Signature Sonic Mania 4-point retro sparkle glints with gentle pulse glow
    Repeater {
        model: [
            { fx: 0.14, fy: 0.20, arm: 9,  col: "#6E55FF", dur: 2200, pause: 100 },
            { fx: 0.72, fy: 0.18, arm: 11, col: "#4BC8FF", dur: 2600, pause: 750 },
            { fx: 0.56, fy: 0.60, arm: 8,  col: "#A878FF", dur: 2000, pause: 1200 },
            { fx: 0.28, fy: 0.84, arm: 10, col: "#58B8FF", dur: 2450, pause: 450 },
            { fx: 0.76, fy: 0.42, arm: 7,  col: "#70D8FF", dur: 1900, pause: 900 }
        ]

        Item {
            id: sparkle
            required property var modelData
            readonly property real maxX: Math.max(20, root.width - root.effectiveCut * modelData.fy - 22)
            x: Math.min(maxX, Math.round(root.width * modelData.fx)) - width / 2
            y: Math.round(root.height * modelData.fy) - height / 2
            width: modelData.arm * 2 + 3
            height: modelData.arm * 2 + 3
            opacity: 0.42
            scale: 0.80

            // Horizontal beam
            Rectangle {
                anchors.centerIn: parent
                width: parent.width
                height: 3
                color: sparkle.modelData.col
            }
            // Vertical beam
            Rectangle {
                anchors.centerIn: parent
                width: 3
                height: parent.height
                color: sparkle.modelData.col
            }
            // Crisp white pixel core
            Rectangle {
                anchors.centerIn: parent
                width: 5
                height: 5
                color: Theme.white
            }

            SequentialAnimation {
                loops: Animation.Infinite
                running: root.visible && !Config.reducedMotion
                PauseAnimation { duration: sparkle.modelData.pause }
                ParallelAnimation {
                    NumberAnimation { target: sparkle; property: "opacity"; to: 1.0; duration: sparkle.modelData.dur * 0.4; easing.type: Easing.InOutSine }
                    NumberAnimation { target: sparkle; property: "scale"; to: 1.18; duration: sparkle.modelData.dur * 0.4; easing.type: Easing.OutCubic }
                }
                ParallelAnimation {
                    NumberAnimation { target: sparkle; property: "opacity"; to: 0.35; duration: sparkle.modelData.dur * 0.6; easing.type: Easing.InOutSine }
                    NumberAnimation { target: sparkle; property: "scale"; to: 0.78; duration: sparkle.modelData.dur * 0.6; easing.type: Easing.InCubic }
                }
            }
        }
    }

    Item {
        id: contentArea
        anchors.fill: parent
        anchors.leftMargin: root.padding
        anchors.rightMargin: root.padding + root.effectiveCut * 0.56
        anchors.topMargin: root.padding
        anchors.bottomMargin: root.padding
    }
}
