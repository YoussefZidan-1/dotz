import QtQuick
import qs.theme

// Authentic Sonic Mania Main Menu canvas frame:
// Pure vivid golden-yellow (#F8D000) background with crisp black border,
// hard black offset shadow, and smoothly rotating GPU-accelerated geometric
// Mania rings (#88A0B8 slate-blue & #F0A800 amber-orange) + subtle corner
// diamond accents. Zero white flashing stripes.
Item {
    id: root

    property color fill: Theme.canvas
    property real padding: 24
    property real borderWidth: 4
    property real shadowSize: 8
    property real shadowSlideX: 0       // extra animated offset so the menu slides faster than its shadow
    property real shadowSlideY: 0
    property real shadowScale: 1.0
    property color shadowColor: Theme.ink
    property bool showShadow: true
    property bool showTopBorder: true
    property bool showRings: true
    property bool animActive: root.visible
    property alias wipe: wipe
    default property alias content: contentArea.data

    readonly property real minDim: Math.min(width, height)

    property real ringPulse: 1.0

    Connections {
        target: Theme
        function onCanvasChanged() {
            if (!root.showRings || !root.animActive) return
            outerRingCanvas.requestPaint()
            lowerRingCanvas.requestPaint()
            innerRingCanvas.requestPaint()
        }
        function onTransitionTokenChanged() {
            if (!root.showRings || !root.animActive || Config.reducedMotion) return
            ringPulseAnim.restart()
        }
    }

    SequentialAnimation {
        id: ringPulseAnim
        NumberAnimation { target: root; property: "ringPulse"; to: 1.09; duration: 190; easing.type: Easing.OutBack; easing.overshoot: 1.8 }
        NumberAnimation { target: root; property: "ringPulse"; to: 1.0; duration: 320; easing.type: Easing.OutCubic }
    }

    // Hard flat offset shadow (hidden when parent draws its own independent trailing layer)
    Rectangle {
        visible: root.showShadow
        x: root.shadowSize + root.shadowSlideX
        y: root.shadowSize + root.shadowSlideY
        width: root.width
        height: root.height
        color: root.shadowColor
        scale: root.shadowScale
        transformOrigin: Item.Center
    }

    // Vivid golden-yellow canvas with animated geometric Mania rings
    Rectangle {
        id: face
        width: root.width
        height: root.height
        color: root.fill
        border.color: Theme.ink
        border.width: root.showTopBorder ? root.borderWidth : 0
        clip: true

        // When showTopBorder is false, draw only Left / Right / Bottom borders
        // so the panel merges seamlessly with the bottom edge of the Top Bar!
        Rectangle {
            visible: !root.showTopBorder
            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
            width: root.borderWidth; color: Theme.ink; z: 50
        }
        Rectangle {
            visible: !root.showTopBorder
            anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
            width: root.borderWidth; color: Theme.ink; z: 50
        }
        Rectangle {
            visible: !root.showTopBorder
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: root.borderWidth; color: Theme.ink; z: 50
        }

        // 1) Rotating outer slate-blue (#88A0B8) ring with orbiting nodes
        Item {
            id: outerRing
            visible: root.showRings && root.animActive
            scale: root.ringPulse
            readonly property real d: Math.max(100, root.minDim * 0.88)
            width: d
            height: d
            x: face.width * 0.50 - width / 2
            y: face.height * 0.52 - height / 2

            Canvas {
                id: outerRingCanvas
                anchors.fill: parent
                onWidthChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    const w = width
                    const h = height
                    ctx.reset()
                    if (w <= 0) return
                    const cx = w / 2
                    const cy = h / 2
                    const r = w * 0.45
                    const lw = Math.max(10, Math.round(w * 0.026))

                    ctx.strokeStyle = Theme.ringSlate
                    ctx.lineWidth = lw
                    ctx.beginPath()
                    ctx.arc(cx, cy, r, 0, Math.PI * 2)
                    ctx.stroke()

                    // Small signature Mania accent gaps / notches on the outer ring
                    ctx.fillStyle = Theme.canvas
                    ctx.save()
                    ctx.translate(cx, cy)
                    for (let i = 0; i < 4; i++) {
                        ctx.rotate(Math.PI / 2)
                        ctx.fillRect(-lw * 0.65, -r - lw, lw * 1.3, lw * 2)
                    }
                    ctx.restore()

                    // Orbiting slate-blue nodes (inspired by top circle in reference menu)
                    const nr = Math.max(12, w * 0.036)
                    ctx.fillStyle = Theme.ringSlate
                    ctx.beginPath()
                    ctx.arc(cx, cy - r, nr, 0, Math.PI * 2)
                    ctx.fill()
                    ctx.beginPath()
                    ctx.arc(cx, cy + r, nr * 0.78, 0, Math.PI * 2)
                    ctx.fill()
                }
            }

            RotationAnimation on rotation {
                from: 0
                to: 360
                duration: 38000
                loops: Animation.Infinite
                running: root.showRings && root.animActive && !Config.reducedMotion
            }
        }

        // 2) Counter-rotating secondary lower slate-blue ring
        Item {
            id: lowerRing
            visible: root.showRings && root.animActive
            readonly property real d: Math.max(80, root.minDim * 0.46)
            width: d
            height: d
            x: face.width * 0.47 - width / 2
            y: face.height * 1.02 - height / 2

            Canvas {
                id: lowerRingCanvas
                anchors.fill: parent
                onWidthChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    const w = width
                    ctx.reset()
                    if (w <= 0) return
                    const cx = w / 2
                    const r = w * 0.42
                    const lw = Math.max(8, Math.round(w * 0.042))
                    ctx.strokeStyle = Theme.ringSlate
                    ctx.lineWidth = lw
                    ctx.beginPath()
                    ctx.arc(cx, cx, r, 0, Math.PI * 2)
                    ctx.stroke()

                    // Two small opposing accent ticks
                    ctx.fillStyle = Theme.ringSlate
                    ctx.beginPath()
                    ctx.arc(cx + r, cx, lw * 0.9, 0, Math.PI * 2)
                    ctx.fill()
                }
            }

            RotationAnimation on rotation {
                from: 360
                to: 0
                duration: 46000
                loops: Animation.Infinite
                running: root.showRings && root.animActive && !Config.reducedMotion
            }
        }

        // 3) Counter-rotating inner warm amber-orange (#F0A800) segmented ring
        Item {
            id: innerRing
            visible: root.showRings && root.animActive
            scale: 2.0 - root.ringPulse
            readonly property real d: Math.max(80, root.minDim * 0.62)
            width: d
            height: d
            x: face.width * 0.50 - width / 2
            y: face.height * 0.52 - height / 2

            Canvas {
                id: innerRingCanvas
                anchors.fill: parent
                onWidthChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    const w = width
                    ctx.reset()
                    if (w <= 0) return
                    const cx = w / 2
                    const r = w * 0.43
                    const lw = Math.max(14, Math.round(w * 0.056))

                    ctx.strokeStyle = Theme.ringAmber
                    ctx.lineWidth = lw
                    // Three crisp sweeping geometric arcs
                    const arcs = [
                        [0.12, 0.92],
                        [1.10, 1.90],
                        [2.08, 2.88]
                    ]
                    for (let i = 0; i < arcs.length; i++) {
                        ctx.beginPath()
                        ctx.arc(cx, cx, r, arcs[i][0] * Math.PI * 0.67, arcs[i][1] * Math.PI * 0.67)
                        ctx.stroke()
                    }
                }
            }

            RotationAnimation on rotation {
                from: 360
                to: 0
                duration: 26000
                loops: Animation.Infinite
                running: root.showRings && root.animActive && !Config.reducedMotion
            }
        }

        // 4) Gently breathing amber-orange (#F0A800) accent disc on the right
        Rectangle {
            visible: root.showRings && root.animActive
            readonly property real d: Math.max(60, root.minDim * 0.30)
            width: d
            height: d
            radius: d / 2
            color: Theme.ringAmber
            x: face.width * 0.67 - width / 2
            y: face.height * 0.52 - height / 2

            SequentialAnimation on scale {
                loops: Animation.Infinite
                running: root.showRings && root.animActive && !Config.reducedMotion
                NumberAnimation { to: 1.07; duration: 2400; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0.95; duration: 2400; easing.type: Easing.InOutSine }
            }
        }

        // 5) Subtle rotating Mania corner diamonds
        Repeater {
            model: root.showRings ? [
                { fx: 0.93, fy: 0.16, sz: 18, col: Theme.ringAmber, dur: 11000, dir: 1 },
                { fx: 0.89, fy: 0.86, sz: 14, col: Theme.ringSlate, dur: 14000, dir: -1 },
                { fx: 0.56, fy: 0.13, sz: 12, col: Theme.ringAmber, dur: 9500,  dir: 1 },
                { fx: 0.62, fy: 0.91, sz: 16, col: Theme.ringSlate, dur: 12500, dir: -1 }
            ] : []

            Rectangle {
                id: gem
                required property var modelData
                x: Math.round(face.width * modelData.fx) - width / 2
                y: Math.round(face.height * modelData.fy) - height / 2
                width: modelData.sz
                height: modelData.sz
                color: modelData.col
                rotation: 45
                opacity: 0.72

                RotationAnimation on rotation {
                    from: gem.modelData.dir > 0 ? 0 : 360
                    to: gem.modelData.dir > 0 ? 360 : 0
                    duration: gem.modelData.dur
                    loops: Animation.Infinite
                    running: root.showRings && root.animActive && !Config.reducedMotion
                }
            }
        }

        CheckerWipe {
            id: wipe
            anchors.fill: parent
            columns: 14
            rows: 8
            visible: running
        }
    }

    // Content area sits cleanly over the yellow canvas; unclipped for 3D cutouts
    Item {
        id: contentArea
        anchors.fill: parent
        anchors.margins: root.padding
    }
}
