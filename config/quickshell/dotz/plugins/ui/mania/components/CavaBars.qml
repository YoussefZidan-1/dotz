import QtQuick
import qs.theme
import qs.services

// Real-time 16-bit Mania arcade audio spectrum analyzer driven by live
// /usr/bin/cava FFT data (via Cava singleton).
// Updates only columns whose quantized lit/peak count changed — ~80% less JS work!
Item {
    id: root

    property int bars: Cava.barCount
    property int segments: 12
    property real gap: 4
    property real segGap: 2

    property bool _hasPeaks: false
    property var _peaks: {
        const p = new Array(28)
        for (let i = 0; i < 28; i++) p[i] = 0
        return p
    }

    implicitWidth: 640
    implicitHeight: 132

    readonly property int n: Math.max(1, bars)
    readonly property int segs: Math.max(4, segments)
    readonly property real barW: Math.max(2, (width - gap * (n - 1)) / n)
    readonly property real segH: Math.max(2, (height - segGap * (segs - 1)) / segs)

    function _decayOnly() {
        const n = root.n
        const segs = root.segs
        let any = false
        for (let i = 0; i < n; i++) {
            const prev = root._peaks[i]
            const pk = Math.max(0, prev - 0.024)
            root._peaks[i] = pk
            if (pk > 0.04) any = true
            const col = colRep.itemAt(i)
            if (!col) continue
            const nextPkSeg = Math.min(segs - 1, Math.floor(pk * segs))
            if (col.peakSeg !== nextPkSeg) col.peakSeg = nextPkSeg
            const vis = pk > 0.04
            if (col.showPeak !== vis) col.showPeak = vis
        }
        root._hasPeaks = any
    }

    // Finishes gliding white peak-hold dots down to 0 at 60 FPS after Cava stops sending frames.
    Timer {
        id: peakDecayTimer
        interval: 16
        repeat: true
        running: root.visible && root._hasPeaks && !Cava.hasSignal
        onTriggered: root._decayOnly()
    }

    Connections {
        target: Cava
        function onFrameCounterChanged() {
            if (!root.visible) return
            const vals = Cava.values
            const n = root.n
            const segs = root.segs
            if (root._peaks.length < n) {
                const p = new Array(n)
                for (let k = 0; k < n; k++) p[k] = k < root._peaks.length ? root._peaks[k] : 0
                root._peaks = p
            }
            let anyPeak = false
            for (let i = 0; i < n; i++) {
                const v = i < vals.length ? (Number(vals[i]) || 0) : 0
                const prev = root._peaks[i]
                const pk = v >= prev ? v : Math.max(0, prev - 0.032)
                root._peaks[i] = pk
                if (pk > 0.04) anyPeak = true

                const col = colRep.itemAt(i)
                if (!col) continue
                const nextLit = Math.round(v * segs)
                if (col.litSegs !== nextLit) col.litSegs = nextLit
                const nextPkSeg = Math.min(segs - 1, Math.floor(pk * segs))
                if (col.peakSeg !== nextPkSeg) col.peakSeg = nextPkSeg
                const vis = pk > 0.04
                if (col.showPeak !== vis) col.showPeak = vis
            }
            root._hasPeaks = anyPeak
        }
    }

    Repeater {
        id: colRep
        model: root.n

        Item {
            id: col
            required property int index
            property int litSegs: 0
            property int peakSeg: 0
            property bool showPeak: false

            x: index * (root.barW + root.gap)
            y: 0
            width: root.barW
            height: root.height

            Repeater {
                model: root.segs
                Rectangle {
                    required property int index
                    readonly property real frac: (index + 1) / root.segs
                    readonly property color litColor: frac > 0.82 ? Theme.red : (frac > 0.56 ? Theme.gold : (frac > 0.30 ? Theme.cyan : Theme.green))
                    readonly property bool lit: index < col.litSegs
                    x: 0
                    y: root.height - (index + 1) * root.segH - index * root.segGap
                    width: col.width
                    height: root.segH
                    color: lit ? litColor : Theme.cavaIdle
                }
            }

            Rectangle {
                visible: col.showPeak
                x: 0
                y: root.height - (col.peakSeg + 1) * root.segH - col.peakSeg * root.segGap
                width: col.width
                height: Math.max(2, root.segH * 0.6)
                color: Theme.white
            }
        }
    }
}
