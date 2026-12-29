import QtQuick
import qs.theme
import qs.services

// Live segmented Minecraft-block Cava spectrum visualizer!
// Pure GPU Rectangles (zero Canvas, zero hardcoded hexes, zero per-frame allocs).
// Updates only columns whose quantized lit segment count changed (~80% less JS work).
// Bottom blocks: Emerald (Theme.success) -> Mid: Gold (Theme.secondary) -> Top: Redstone (Theme.danger).
Item {
    id: root

    property int barCount: 24
    property int segments: 8
    property int gap: 3
    property int segGap: 2
    property bool animActive: true

    implicitHeight: 56

    function syncBars() {
        if (!root.animActive || !root.visible) return
        const vals = Cava.values
        const vLen = vals ? vals.length : 0
        const hasSig = Cava.hasSignal
        const idleFloor = Media.playing ? 1 : 0
        const n = Math.max(1, root.barCount)
        for (let i = 0; i < n; i++) {
            const col = colRep.itemAt(i)
            if (!col) continue
            let nextLit = idleFloor
            if (hasSig && vLen > 0) {
                const srcIdx = Math.min(vLen - 1, Math.floor((i * vLen) / n))
                const v = Number(vals[srcIdx])
                const clamped = isFinite(v) ? Math.max(0, Math.min(1, v)) : 0
                nextLit = Math.round(clamped * root.segments)
            }
            if (col.litCount !== nextLit) col.litCount = nextLit
        }
    }

    Connections {
        target: Cava
        function onFrameCounterChanged() { root.syncBars() }
        function onHasSignalChanged() { root.syncBars() }
    }
    Connections {
        target: Media
        function onPlayingChanged() { root.syncBars() }
    }
    onVisibleChanged: if (visible) root.syncBars()
    onAnimActiveChanged: if (animActive) root.syncBars()
    Component.onCompleted: root.syncBars()

    Rectangle {
        anchors.fill: parent
        color: Theme.bgAlt
        border.color: Theme.borderStrong
        border.width: 2

        Rectangle { x: 2; y: 2; width: parent.width - 4; height: 2; color: Theme.chromeInsetDark }
        Rectangle { x: 2; y: 2; width: 2; height: parent.height - 4; color: Theme.chromeInsetDark }
        Rectangle { x: 2; y: parent.height - 4; width: parent.width - 4; height: 2; color: Theme.chromeInsetLight }
        Rectangle { x: parent.width - 4; y: 2; width: 2; height: parent.height - 4; color: Theme.chromeInsetLight }

        Item {
            id: plot
            anchors.fill: parent
            anchors.margins: 6

            readonly property real colW: Math.max(2, (width - Math.max(0, root.barCount - 1) * root.gap) / Math.max(1, root.barCount))
            readonly property real segH: Math.max(2, (height - Math.max(0, root.segments - 1) * root.segGap) / Math.max(1, root.segments))

            Row {
                anchors.fill: parent
                spacing: root.gap

                Repeater {
                    id: colRep
                    model: root.barCount
                    Item {
                        id: colItem
                        required property int index
                        property int litCount: 0

                        width: plot.colW
                        height: plot.height

                        Column {
                            anchors.fill: parent
                            spacing: root.segGap

                            Repeater {
                                model: root.segments
                                Rectangle {
                                    required property int index
                                    // Top segment = segments-1, bottom segment = 0
                                    readonly property int level: root.segments - 1 - index
                                    readonly property bool lit: level < colItem.litCount
                                    readonly property color litColor: level >= root.segments - 1 ? Theme.danger
                                        : (level >= root.segments - 3 ? Theme.secondary : Theme.success)

                                    width: colItem.width
                                    height: plot.segH
                                    color: lit ? litColor : Qt.alpha(Theme.track, 0.45)

                                    Rectangle {
                                        visible: parent.lit
                                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                        height: 1
                                        color: Qt.lighter(parent.color, 1.35)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
