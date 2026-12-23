import QtQuick
import QtQuick.Shapes
import qs.theme

// Procedural deep-space diagonal-right-cut viewport rendered 100% with GPU
// Shape primitives (zero full-viewport Canvas RAM/VRAM buffer!).
Item {
    id: root

    property real cut: 110
    property real borderWidth: 4
    property color fill: Theme.night
    property color borderColor: Theme.ink
    property real padding: 20
    default property alias content: contentArea.data

    readonly property real effectiveCut: Math.min(root.cut, root.width * 0.42)

    Shape {
        id: bgShape
        anchors.fill: parent
        visible: width > 10 && height > 10

        readonly property real w: width
        readonly property real h: height
        readonly property real c: root.effectiveCut
        readonly property real bw: root.borderWidth
        readonly property real b: bw * 0.5

        readonly property var starSvgs: {
            if (w <= 10 || h <= 10) return ["", "", "", "", ""]
            const buckets = ["", "", "", "", ""]
            let seed = 4219
            function rand() {
                seed = (seed * 16807) % 2147483647
                return (seed - 1) / 2147483646
            }
            for (let i = 0; i < 88; i++) {
                const sx = Math.floor(rand() * w / 2) * 2
                const sy = Math.floor(rand() * h / 2) * 2
                const ci = Math.floor(rand() * 5)
                const sz = rand() > 0.86 ? 3 : 2
                const edgeX = w - c * ((sy + sz) / h)
                if (sx + sz <= edgeX) {
                    buckets[ci] += "M " + sx + " " + sy + " h " + sz + " v " + sz + " h -" + sz + " Z "
                }
            }
            return buckets
        }

        // Deep-space diagonal fill
        ShapePath {
            fillColor: root.fill; strokeWidth: 0
            startX: 0; startY: 0
            PathLine { x: bgShape.w; y: 0 }
            PathLine { x: Math.max(0, bgShape.w - bgShape.c); y: bgShape.h }
            PathLine { x: 0; y: bgShape.h }
            PathLine { x: 0; y: 0 }
        }

        // Horizon band 1 (clipped cleanly to diagonal)
        ShapePath {
            fillColor: Theme.spaceTop; strokeWidth: 0
            startX: 0; startY: bgShape.h * 0.60
            PathLine { x: Math.max(0, bgShape.w - bgShape.c * 0.60); y: bgShape.h * 0.60 }
            PathLine { x: Math.max(0, bgShape.w - bgShape.c); y: bgShape.h }
            PathLine { x: 0; y: bgShape.h }
            PathLine { x: 0; y: bgShape.h * 0.60 }
        }

        // Horizon band 2
        ShapePath {
            fillColor: Theme.spaceBottom; strokeWidth: 0
            startX: 0; startY: bgShape.h * 0.78
            PathLine { x: Math.max(0, bgShape.w - bgShape.c * 0.78); y: bgShape.h * 0.78 }
            PathLine { x: Math.max(0, bgShape.w - bgShape.c); y: bgShape.h }
            PathLine { x: 0; y: bgShape.h }
            PathLine { x: 0; y: bgShape.h * 0.78 }
        }

        // 88 static retro pixel stars batched by color
        ShapePath { fillColor: "#2438C8"; strokeWidth: 0; PathSvg { path: bgShape.starSvgs[0] } }
        ShapePath { fillColor: "#4838D8"; strokeWidth: 0; PathSvg { path: bgShape.starSvgs[1] } }
        ShapePath { fillColor: "#2B88DD"; strokeWidth: 0; PathSvg { path: bgShape.starSvgs[2] } }
        ShapePath { fillColor: "#7A8CE0"; strokeWidth: 0; PathSvg { path: bgShape.starSvgs[3] } }
        ShapePath { fillColor: "#C8D4FF"; strokeWidth: 0; PathSvg { path: bgShape.starSvgs[4] } }

        // Thick crisp border
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.borderColor
            strokeWidth: bgShape.bw
            joinStyle: ShapePath.MiterJoin
            startX: bgShape.b; startY: bgShape.b
            PathLine { x: bgShape.w - bgShape.b; y: bgShape.b }
            PathLine { x: Math.max(bgShape.b, bgShape.w - bgShape.c - bgShape.b); y: bgShape.h - bgShape.b }
            PathLine { x: bgShape.b; y: bgShape.h - bgShape.b }
            PathLine { x: bgShape.b; y: bgShape.b }
        }
    }

    // Subtle twinkling retro pixel stars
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

    // Signature Sonic Mania 4-point retro sparkle glints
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

            Rectangle { anchors.centerIn: parent; width: parent.width; height: 3; color: sparkle.modelData.col }
            Rectangle { anchors.centerIn: parent; width: 3; height: parent.height; color: sparkle.modelData.col }
            Rectangle { anchors.centerIn: parent; width: 5; height: 5; color: Theme.white }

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
