import QtQuick
import QtQuick.Shapes
import qs.theme

// Authentic Sonic Mania Main Menu canvas frame:
// Pure GPU vector rings & diamonds (ZERO Canvas dual CPU+GPU bitmap buffers!),
// smooth C++ ColorAnimation on theme switches, hard flat offset shadow, and
// crisp borders. Dramatically lower RAM, VRAM & GPU usage than Canvas rings.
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
    readonly property bool ambientRingsOn: !!Config.get("motion.ambientRings", true) && (!Window.window || Window.window.active)
    property alias wipe: wipe
    default property alias content: contentArea.data

    readonly property real minDim: Math.min(width, height)
    property real ringPulse: 1.0

    Connections {
        target: Theme
        function onTransitionTokenChanged() {
            if (!root.showRings || !root.animActive || Config.reducedMotion) return
            ringPulseAnim.restart()
        }
    }

    SequentialAnimation {
        id: ringPulseAnim
        NumberAnimation { target: root; property: "ringPulse"; to: 1.09; duration: 180; easing.type: Easing.OutBack; easing.overshoot: 1.8 }
        NumberAnimation { target: root; property: "ringPulse"; to: 1.0; duration: 300; easing.type: Easing.OutCubic }
    }

    // Hard flat offset shadow (driven by Chrome Contract shadowMode!)
    Rectangle {
        visible: root.showShadow && Theme.chromeHasHardShadow
        x: root.shadowSize + root.shadowSlideX
        y: root.shadowSize + root.shadowSlideY
        width: root.width
        height: root.height
        color: root.shadowColor
        scale: root.shadowScale
        transformOrigin: Item.Center
    }

    // Main canvas driven by Chrome Contract surfaceStyle (rings / bevel / flat)
    Rectangle {
        id: face
        width: root.width
        height: root.height
        color: root.fill
        border.color: Theme.chromeIsBevel ? Theme.outline : Theme.ink
        border.width: root.showTopBorder ? (Theme.chromeIsBevel ? Theme.chromeFrameBorder : root.borderWidth) : 0
        clip: true

        // Theme-reactive beveled outer frame when bevel chrome is active
        Rectangle { visible: Theme.chromeIsBevel; z: 45; x: 2; y: 2; width: Math.max(0, parent.width - 4); height: 2; color: Theme.chromeBevelLight }
        Rectangle { visible: Theme.chromeIsBevel; z: 45; x: 2; y: 2; width: 2; height: Math.max(0, parent.height - 4); color: Theme.chromeBevelLight }
        Rectangle { visible: Theme.chromeIsBevel; z: 45; x: 2; y: Math.max(2, parent.height - 4); width: Math.max(0, parent.width - 4); height: 2; color: Theme.chromeBevelDark }
        Rectangle { visible: Theme.chromeIsBevel; z: 45; x: Math.max(2, parent.width - 4); y: 2; width: 2; height: Math.max(0, parent.height - 4); color: Theme.chromeBevelDark }

        Behavior on color {
            enabled: !Config.reducedMotion
            ColorAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        // Left / Right / Bottom borders ONLY when merged seamlessly under the Top Bar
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

        // 1) Rotating outer slate-blue ring with 4 notches & 2 orbiting nodes (pure GPU Rectangles!)
        Item {
            id: outerRing
            visible: root.showRings && root.animActive && Theme.chromeShowRings
            scale: root.ringPulse
            readonly property real d: Math.max(100, root.minDim * 0.88)
            readonly property real lw: Math.max(10, Math.round(d * 0.026))
            readonly property real nr: Math.max(12, d * 0.036)
            width: d
            height: d
            x: face.width * 0.50 - width / 2
            y: face.height * 0.52 - height / 2

            Rectangle {
                anchors.centerIn: parent
                width: parent.d * 0.90 + parent.lw
                height: width
                radius: width / 2
                color: "transparent"
                border.color: Theme.ringSlate
                border.width: parent.lw
                Behavior on border.color { enabled: !Config.reducedMotion; ColorAnimation { duration: 220 } }
            }

            // 4 signature accent notches carved cleanly with canvas color
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                width: outerRing.lw * 1.3; height: outerRing.lw * 2.2
                y: outerRing.d * 0.03
                color: face.color
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                width: outerRing.lw * 1.3; height: outerRing.lw * 2.2
                anchors.bottomMargin: outerRing.d * 0.03
                color: face.color
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                width: outerRing.lw * 2.2; height: outerRing.lw * 1.3
                anchors.leftMargin: outerRing.d * 0.03
                color: face.color
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                width: outerRing.lw * 2.2; height: outerRing.lw * 1.3
                anchors.rightMargin: outerRing.d * 0.03
                color: face.color
            }

            // Two orbiting slate-blue nodes
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: outerRing.d * 0.05 - width / 2
                width: outerRing.nr * 2; height: width; radius: width / 2
                color: Theme.ringSlate
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: outerRing.d * 0.95 - width / 2
                width: outerRing.nr * 1.56; height: width; radius: width / 2
                color: Theme.ringSlate
            }

            RotationAnimation on rotation {
                from: 0
                to: 360
                duration: 38000
                loops: Animation.Infinite
                running: root.showRings && root.animActive && root.ambientRingsOn && !Config.reducedMotion
            }
        }

        // 2) Counter-rotating secondary lower slate-blue ring (pure GPU!)
        Item {
            id: lowerRing
            visible: root.showRings && root.animActive && Theme.chromeShowRings
            readonly property real d: Math.max(80, root.minDim * 0.46)
            readonly property real lw: Math.max(8, Math.round(d * 0.042))
            width: d
            height: d
            x: face.width * 0.47 - width / 2
            y: face.height * 1.02 - height / 2

            Rectangle {
                anchors.centerIn: parent
                width: parent.d * 0.84 + parent.lw
                height: width
                radius: width / 2
                color: "transparent"
                border.color: Theme.ringSlate
                border.width: parent.lw
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: lowerRing.d * 0.92 - width / 2
                width: lowerRing.lw * 1.8; height: width; radius: width / 2
                color: Theme.ringSlate
            }

            RotationAnimation on rotation {
                from: 360
                to: 0
                duration: 46000
                loops: Animation.Infinite
                running: root.showRings && root.animActive && root.ambientRingsOn && !Config.reducedMotion
            }
        }

        // 3) Counter-rotating inner amber segmented ring (single pure GPU Shape!)
        Item {
            id: innerRing
            visible: root.showRings && root.animActive && Theme.chromeShowRings
            scale: 2.0 - root.ringPulse
            readonly property real d: Math.max(80, root.minDim * 0.62)
            readonly property real r: d * 0.43
            readonly property real lw: Math.max(14, Math.round(d * 0.056))
            width: d
            height: d
            x: face.width * 0.50 - width / 2
            y: face.height * 0.52 - height / 2

            Shape {
                anchors.fill: parent
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Theme.ringAmber
                    strokeWidth: innerRing.lw
                    capStyle: ShapePath.FlatCap
                    PathAngleArc { centerX: innerRing.d / 2; centerY: innerRing.d / 2; radiusX: innerRing.r; radiusY: innerRing.r; startAngle: 14; sweepAngle: 96 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Theme.ringAmber
                    strokeWidth: innerRing.lw
                    capStyle: ShapePath.FlatCap
                    PathAngleArc { centerX: innerRing.d / 2; centerY: innerRing.d / 2; radiusX: innerRing.r; radiusY: innerRing.r; startAngle: 132; sweepAngle: 96 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Theme.ringAmber
                    strokeWidth: innerRing.lw
                    capStyle: ShapePath.FlatCap
                    PathAngleArc { centerX: innerRing.d / 2; centerY: innerRing.d / 2; radiusX: innerRing.r; radiusY: innerRing.r; startAngle: 250; sweepAngle: 96 }
                }
            }

            RotationAnimation on rotation {
                from: 360
                to: 0
                duration: 26000
                loops: Animation.Infinite
                running: root.showRings && root.animActive && root.ambientRingsOn && !Config.reducedMotion
            }
        }

        // 4) Gently breathing amber-orange accent disc on the right
        Rectangle {
            visible: root.showRings && root.animActive && Theme.chromeShowRings
            readonly property real d: Math.max(60, root.minDim * 0.30)
            width: d
            height: d
            radius: d / 2
            color: Theme.ringAmber
            x: face.width * 0.67 - width / 2
            y: face.height * 0.52 - height / 2

            Behavior on color { enabled: !Config.reducedMotion; ColorAnimation { duration: 220 } }

            SequentialAnimation on scale {
                loops: Animation.Infinite
                running: root.showRings && root.animActive && root.ambientRingsOn && !Config.reducedMotion
                NumberAnimation { to: 1.07; duration: 2400; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0.95; duration: 2400; easing.type: Easing.InOutSine }
            }
        }

        // 5) Subtle rotating Mania corner diamonds
        Repeater {
            model: (root.showRings && Theme.chromeShowRings) ? [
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
                    running: root.showRings && root.animActive && root.ambientRingsOn && !Config.reducedMotion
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

    // Content area sits cleanly over the canvas; unclipped for 3D cutouts
    Item {
        id: contentArea
        anchors.fill: parent
        anchors.margins: root.padding
    }
}
