import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.core.kit

// Expressive Sonic Mania morphing PLAY <-> PAUSE button!
// Pure GPU Scene Graph (Shape + LinearGradient): zero Canvas FBOs!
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
        enabled: !Config.reducedMotion
        NumberAnimation {
            duration: 240
            easing.type: Easing.OutBack
            easing.overshoot: 1.45
        }
    }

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

    // Pure GPU morphing geometric shape floating slightly above the bar edge!
    Shape {
        id: iconShape
        width: root.iconSize + 10
        height: root.iconSize + 10
        anchors.horizontalCenter: bar.horizontalCenter
        anchors.horizontalCenterOffset: -bar.lift
        y: root.hovered ? (bar.y - height * 0.34) : (bar.y - height * 0.16)
        readonly property real t: Math.max(0, Math.min(1.18, root.morph))
        readonly property real u: Math.max(0, Math.min(1, t))
        readonly property real bounce: t > 1 ? (1 + (t - 1) * 0.35) : 1.0
        scale: (root.held ? 0.90 : (root.hovered ? 1.14 : 1.0)) * bounce
        transformOrigin: Item.Bottom

        Behavior on y { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.2; damping: 0.34 } }
        Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.32 } }

        readonly property real s: Math.max(4, Math.min(width, height) - 10)
        readonly property real ox: (width - s) / 2
        readonly property real oy: (height - s) / 2

        // Play triangle split vertically into left half + right tip
        readonly property real triL: ox + s * 0.12
        readonly property real triM: ox + s * 0.56
        readonly property real triR: ox + s * 0.94
        readonly property real triT: oy + s * 0.06
        readonly property real triB: oy + s * 0.94
        readonly property real cy: oy + s * 0.50
        readonly property real triFrac: (triM - triL) / (triR - triL)
        readonly property real triMT: triT + (cy - triT) * triFrac
        readonly property real triMB: triB + (cy - triB) * triFrac

        // Pause twin vertical bars
        readonly property real pBarW: s * 0.27
        readonly property real pL0: ox + s * 0.14
        readonly property real pL1: pL0 + pBarW
        readonly property real pR1: ox + s * 0.86
        readonly property real pR0: pR1 - pBarW
        readonly property real pT: oy + s * 0.10
        readonly property real pB: oy + s * 0.90

        // Interpolated vertices for Left polygon (L) and Right polygon (R)
        // Small 0.4px overlap at center seam when u -> 0 prevents fractional HiDPI cracks;
        // 0.35px vertical spread at the ▶ tip avoids zero-length degenerate miter normals.
        readonly property real seamOverlap: (1.0 - u) * 0.4
        readonly property real tipHalfH: (1.0 - u) * 0.35
        readonly property real lx0: triL + (pL0 - triL) * u
        readonly property real ly0: triT + (pT - triT) * u
        readonly property real lx1: triM + (pL1 - triM) * u + seamOverlap
        readonly property real ly1: triMT + (pT - triMT) * u
        readonly property real ly2: triMB + (pB - triMB) * u
        readonly property real ly3: triB + (pB - triB) * u

        readonly property real rx0: triM + (pR0 - triM) * u - seamOverlap
        readonly property real ry0: triMT + (pT - triMT) * u
        readonly property real rx1: triR + (pR1 - triR) * u
        readonly property real ry1: (cy - tipHalfH) + (pT - (cy - tipHalfH)) * u
        readonly property real ry2: (cy + tipHalfH) + (pB - (cy + tipHalfH)) * u
        readonly property real ry3: triMB + (pB - triMB) * u

        readonly property color fillTop: (root.hovered || root.playing) ? Theme.gold : Theme.white
        readonly property color fillBot: (root.hovered || root.playing) ? Theme.goldDeep : Theme.muted

        // 1) Hard crisp black offset shadows (back)
        ShapePath {
            fillColor: Theme.ink
            strokeColor: Theme.ink
            strokeWidth: 4
            joinStyle: ShapePath.MiterJoin
            startX: iconShape.lx0 + 2.5; startY: iconShape.ly0 + 3
            PathLine { x: iconShape.lx1 + 2.5; y: iconShape.ly1 + 3 }
            PathLine { x: iconShape.lx1 + 2.5; y: iconShape.ly2 + 3 }
            PathLine { x: iconShape.lx0 + 2.5; y: iconShape.ly3 + 3 }
            PathLine { x: iconShape.lx0 + 2.5; y: iconShape.ly0 + 3 }
        }
        ShapePath {
            fillColor: Theme.ink
            strokeColor: Theme.ink
            strokeWidth: 4
            joinStyle: ShapePath.MiterJoin
            startX: iconShape.rx0 + 2.5; startY: iconShape.ry0 + 3
            PathLine { x: iconShape.rx1 + 2.5; y: iconShape.ry1 + 3 }
            PathLine { x: iconShape.rx1 + 2.5; y: iconShape.ry2 + 3 }
            PathLine { x: iconShape.rx0 + 2.5; y: iconShape.ry3 + 3 }
            PathLine { x: iconShape.rx0 + 2.5; y: iconShape.ry0 + 3 }
        }

        // 2) Thick black outer outlines drawn BEHIND the fills (matches Canvas stroke-then-fill!)
        ShapePath {
            fillColor: Theme.ink
            strokeColor: Theme.ink
            strokeWidth: 5
            joinStyle: ShapePath.MiterJoin
            startX: iconShape.lx0; startY: iconShape.ly0
            PathLine { x: iconShape.lx1; y: iconShape.ly1 }
            PathLine { x: iconShape.lx1; y: iconShape.ly2 }
            PathLine { x: iconShape.lx0; y: iconShape.ly3 }
            PathLine { x: iconShape.lx0; y: iconShape.ly0 }
        }
        ShapePath {
            fillColor: Theme.ink
            strokeColor: Theme.ink
            strokeWidth: 5
            joinStyle: ShapePath.MiterJoin
            startX: iconShape.rx0; startY: iconShape.ry0
            PathLine { x: iconShape.rx1; y: iconShape.ry1 }
            PathLine { x: iconShape.rx1; y: iconShape.ry2 }
            PathLine { x: iconShape.rx0; y: iconShape.ry3 }
            PathLine { x: iconShape.rx0; y: iconShape.ry0 }
        }

        // 3) Crisp two-tone gradient fills drawn ON TOP (zero center seam, full vivid area!)
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; y1: iconShape.oy
                x2: 0; y2: iconShape.oy + iconShape.s
                GradientStop { position: 0.00; color: iconShape.fillTop }
                GradientStop { position: 0.55; color: iconShape.fillTop }
                GradientStop { position: 0.56; color: iconShape.fillBot }
                GradientStop { position: 1.00; color: iconShape.fillBot }
            }
            startX: iconShape.lx0; startY: iconShape.ly0
            PathLine { x: iconShape.lx1; y: iconShape.ly1 }
            PathLine { x: iconShape.lx1; y: iconShape.ly2 }
            PathLine { x: iconShape.lx0; y: iconShape.ly3 }
            PathLine { x: iconShape.lx0; y: iconShape.ly0 }
        }
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; y1: iconShape.oy
                x2: 0; y2: iconShape.oy + iconShape.s
                GradientStop { position: 0.00; color: iconShape.fillTop }
                GradientStop { position: 0.55; color: iconShape.fillTop }
                GradientStop { position: 0.56; color: iconShape.fillBot }
                GradientStop { position: 1.00; color: iconShape.fillBot }
            }
            startX: iconShape.rx0; startY: iconShape.ry0
            PathLine { x: iconShape.rx1; y: iconShape.ry1 }
            PathLine { x: iconShape.rx1; y: iconShape.ry2 }
            PathLine { x: iconShape.rx0; y: iconShape.ry3 }
            PathLine { x: iconShape.rx0; y: iconShape.ry0 }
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
