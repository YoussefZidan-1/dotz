import QtQuick
import QtQuick.Shapes
import qs.theme

// Authentic Sonic Mania auto-expanding scrollbar!
//   - At rest: slim 5px crisp slanted cyan strip tucked at the right edge
//     (minimal, clean, takes almost no space).
//   - On hover, scroll, or drag: springs boldly out to 14px wide with sharp
//     right-leaning Mania parallelogram geometry (/), thick black border,
//     two-tone gold/amber fill, crimson offset under-bar, and grip ticks!
//   - Auto-hides cleanly whenever content fits without scrolling.
Item {
    id: sb

    required property Flickable flick
    property real restingWidth: 5
    property real expandedWidth: 14
    property color idleColor: Theme.cyan
    property color activeColor: Theme.gold
    property color activeDeep: Theme.goldDeep
    property real edgeMargin: 2

    readonly property bool scrollable: !!flick && flick.contentHeight > flick.height + 1
    readonly property bool hovered: dragArea.containsMouse || sbHover.hovered
    readonly property bool dragging: dragArea.pressed
    readonly property bool expanded: hovered || dragging || scrollActive

    readonly property real visRatio: scrollable ? Math.max(0.10, Math.min(1.0, flick.height / Math.max(1, flick.contentHeight))) : 1.0
    readonly property real maxScroll: scrollable ? Math.max(1, flick.contentHeight - flick.height) : 1
    readonly property real scrollFrac: scrollable ? Math.max(0, Math.min(1, flick.contentY / maxScroll)) : 0
    readonly property real thumbH: Math.max(30, Math.round((height - 8) * visRatio))
    readonly property real thumbTravel: Math.max(0, height - 8 - thumbH)
    readonly property real thumbY: 4 + Math.round(thumbTravel * scrollFrac)

    property bool scrollActive: false
    property real dragStartMouseY: 0
    property real dragStartContentY: 0

    // Generous 20px invisible hover/grab hit strip so catching the slim bar feels effortless!
    width: 20
    anchors.top: flick ? flick.top : undefined
    anchors.bottom: flick ? flick.bottom : undefined
    anchors.right: flick ? flick.right : undefined
    anchors.rightMargin: sb.edgeMargin
    visible: sb.scrollable
    z: 45

    HoverHandler { id: sbHover }

    Timer {
        id: hideDelay
        interval: 850
        onTriggered: sb.scrollActive = false
    }

    Connections {
        target: sb.flick
        function onContentYChanged() {
            if (!sb.scrollable) return
            sb.scrollActive = true
            hideDelay.restart()
        }
    }

    // Juicy spring expansion on slanted skins; clean crisp flat/beveled thumb otherwise!
    readonly property bool isSlanted: Theme.chromeIsSlanted
    property real barW: sb.expanded ? (sb.isSlanted ? sb.expandedWidth : 10) : sb.restingWidth
    property real slantAmt: sb.isSlanted ? (sb.expanded ? 5.5 : 2.0) : 0
    property real shadowAmt: (sb.isSlanted && sb.expanded) ? 3.0 : 0.0
    Behavior on barW { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.8; damping: 0.40; mass: 0.6 } }
    Behavior on slantAmt { enabled: !Config.reducedMotion; NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
    Behavior on shadowAmt { enabled: !Config.reducedMotion; NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

    // Track rail
    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 2
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: sb.barW
        color: sb.expanded ? Qt.alpha(Theme.ink, 0.72) : Qt.alpha(Theme.ink, 0.24)
        border.color: sb.expanded ? (sb.isSlanted ? Theme.blue : Theme.borderStrong) : "transparent"
        border.width: sb.expanded ? 1.5 : 0
        opacity: sb.expanded ? 1.0 : 0.65
        Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 140 } }
    }

    // Crisp rectangular/beveled thumb for non-slanted skins (Minecraft, Dotz OS, etc.)
    Rectangle {
        visible: !sb.isSlanted
        anchors.right: parent.right
        anchors.rightMargin: 2
        y: sb.thumbY
        width: sb.barW
        height: sb.thumbH
        radius: Theme.radius > 0 ? Math.floor(sb.barW / 2) : 0
        color: sb.dragging ? Theme.accent : (sb.expanded ? Theme.surfaceHover : Theme.bevelLight)
        border.color: Theme.borderStrong
        border.width: Theme.chromeIsBevel ? 1.5 : 1
        opacity: sb.expanded ? 1.0 : 0.72
        Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 140 } }
    }

    // Authentic Sonic Mania slanted parallelogram thumb (/) with crimson under-bar!
    Item {
        id: thumb
        visible: sb.isSlanted
        anchors.right: parent.right
        anchors.rightMargin: 2
        y: sb.thumbY
        width: sb.barW
        height: sb.thumbH
        opacity: sb.expanded ? 1.0 : 0.58
        Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 140 } }

        // Hard crimson offset shadow peeking out when hovered/expanded
        Shape {
            visible: sb.shadowAmt > 0.2
            x: sb.shadowAmt
            y: sb.shadowAmt
            width: thumb.width
            height: thumb.height
            ShapePath {
                fillColor: sb.dragging ? Theme.ink : Theme.crimson
                strokeWidth: 0
                startX: 0
                startY: sb.slantAmt
                PathLine { x: thumb.width; y: 0 }
                PathLine { x: thumb.width; y: Math.max(sb.slantAmt, thumb.height - sb.slantAmt) }
                PathLine { x: 0; y: thumb.height }
                PathLine { x: 0; y: sb.slantAmt }
            }
        }

        // Main sharp slanted face (two-tone gold/amber when expanded, crisp cyan when resting!)
        Shape {
            anchors.fill: parent
            ShapePath {
                fillColor: sb.dragging ? Theme.red : (sb.expanded ? sb.activeColor : sb.idleColor)
                strokeColor: Theme.ink
                strokeWidth: sb.expanded ? 2 : 1
                joinStyle: ShapePath.MiterJoin
                startX: 0
                startY: sb.slantAmt
                PathLine { x: thumb.width; y: 0 }
                PathLine { x: thumb.width; y: Math.max(sb.slantAmt, thumb.height - sb.slantAmt) }
                PathLine { x: 0; y: thumb.height }
                PathLine { x: 0; y: sb.slantAmt }
            }
        }

        // Lower-half Mania bevel tint (visible when expanded!)
        Shape {
            visible: sb.expanded && thumb.height > 18
            anchors.fill: parent
            ShapePath {
                fillColor: sb.dragging ? Theme.crimson : sb.activeDeep
                strokeWidth: 0
                startX: 1.5
                startY: thumb.height * 0.54
                PathLine { x: thumb.width - 1.5; y: thumb.height * 0.54 - sb.slantAmt * 0.65 }
                PathLine { x: thumb.width - 1.5; y: Math.max(sb.slantAmt, thumb.height - sb.slantAmt - 1) }
                PathLine { x: 1.5; y: thumb.height - 1.5 }
                PathLine { x: 1.5; y: thumb.height * 0.54 }
            }
        }

        // Subtle crisp grip ticks when expanded so dragging feels unmistakable
        Column {
            visible: sb.expanded && thumb.height >= 34
            anchors.centerIn: parent
            spacing: 3
            Rectangle { width: Math.max(4, thumb.width - 6); height: 1.5; color: Theme.ink }
            Rectangle { width: Math.max(4, thumb.width - 6); height: 1.5; color: Theme.ink }
            Rectangle { width: Math.max(4, thumb.width - 6); height: 1.5; color: Theme.ink }
        }
    }

    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        onPressed: (m) => {
            if (!sb.flick || !sb.scrollable) return
            if (m.y >= sb.thumbY && m.y <= sb.thumbY + sb.thumbH) {
                sb.dragStartMouseY = m.y
                sb.dragStartContentY = sb.flick.contentY
            } else {
                const f = Math.max(0, Math.min(1, (m.y - sb.thumbH / 2) / Math.max(1, sb.thumbTravel)))
                sb.flick.contentY = f * sb.maxScroll
                sb.dragStartMouseY = m.y
                sb.dragStartContentY = sb.flick.contentY
            }
        }
        onPositionChanged: (m) => {
            if (!pressed || !sb.flick || !sb.scrollable) return
            const dy = m.y - sb.dragStartMouseY
            const nextY = sb.dragStartContentY + (dy / Math.max(1, sb.thumbTravel)) * sb.maxScroll
            sb.flick.contentY = Math.max(0, Math.min(sb.maxScroll, nextY))
        }
    }
}
