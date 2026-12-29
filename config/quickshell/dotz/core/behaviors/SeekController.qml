import QtQuick

// Skin-neutral headless scrub/seek pointer controller for media timelines & progress bars.
// Emits normalized 0..1 ratios without coupling to any visual skin.
MouseArea {
    id: root
    property bool enabledSeek: true
    property real value: 0.0
    property bool scrubbing: false
    signal seekPreview(real ratio)
    signal seekCommit(real ratio)

    enabled: root.enabledSeek
    cursorShape: root.enabledSeek ? Qt.PointingHandCursor : Qt.ArrowCursor
    preventStealing: true

    function _ratioAt(mx) {
        if (root.width <= 0) return 0
        return Math.max(0, Math.min(1, mx / root.width))
    }

    onPressed: (m) => {
        const r = root._ratioAt(m.x)
        root.scrubbing = true
        root.value = r
        root.seekPreview(r)
    }
    onPositionChanged: (m) => {
        if (!root.pressed) return
        const r = root._ratioAt(m.x)
        root.value = r
        root.seekPreview(r)
    }
    onReleased: (m) => {
        const r = root._ratioAt(m.x)
        root.scrubbing = false
        root.value = r
        root.seekCommit(r)
    }
    onCanceled: root.scrubbing = false
}
