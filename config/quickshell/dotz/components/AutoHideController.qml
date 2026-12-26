import QtQuick

// KDE Plasma-style Auto-Hide State Machine shared by ALL dotz bars & docks.
// Guarantees smooth, deliberate reveal with ZERO unwanted snap-opens:
//   1. Never pops open on workspace switches!
//   2. Requires a deliberate edge dwell (`revealDelayMs`, default 220ms) before revealing.
//   3. Leaving the edge trigger cancels pending reveal immediately.
//   4. After pointer exits the panel (and no bar menu is open), waits `hideDelayMs` (420ms).
//   5. Stays pinned visible whenever `holdOpen` is true (drawer/popup/menu open).
Item {
    id: root

    property bool enabled: false
    property bool holdOpen: false
    property bool edgeHovered: false
    property bool panelHovered: false
    property int revealDelayMs: 220
    property int hideDelayMs: 420
    property int edgeTriggerPx: 4

    property bool _peekVisible: false

    readonly property bool revealed: !root.enabled || root.holdOpen || root._peekVisible

    onEnabledChanged: {
        revealTimer.stop()
        hideTimer.stop()
        if (!enabled) root._peekVisible = false
    }

    onEdgeHoveredChanged: {
        if (!root.enabled) return
        if (root.edgeHovered) {
            hideTimer.stop()
            if (!root._peekVisible) revealTimer.restart()
        } else {
            revealTimer.stop()
            if (!root.panelHovered && !root.holdOpen && root._peekVisible) hideTimer.restart()
        }
    }

    onPanelHoveredChanged: {
        if (!root.enabled) return
        if (root.panelHovered) {
            hideTimer.stop()
        } else if (!root.edgeHovered && !root.holdOpen && root._peekVisible) {
            hideTimer.restart()
        }
    }

    onHoldOpenChanged: {
        if (!root.enabled) return
        if (root.holdOpen) {
            hideTimer.stop()
            revealTimer.stop()
        } else if (!root.panelHovered && !root.edgeHovered && root._peekVisible) {
            hideTimer.restart()
        }
    }

    Timer {
        id: revealTimer
        interval: root.revealDelayMs
        repeat: false
        onTriggered: {
            if (root.enabled && root.edgeHovered) root._peekVisible = true
        }
    }

    Timer {
        id: hideTimer
        interval: root.hideDelayMs
        repeat: false
        onTriggered: {
            if (root.enabled && !root.panelHovered && !root.edgeHovered && !root.holdOpen) {
                root._peekVisible = false
            }
        }
    }
}
