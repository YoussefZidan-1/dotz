import QtQuick
import qs.theme
import qs.services

// Real-time 16-bit Mania arcade audio spectrum analyzer driven by live
// /usr/bin/cava FFT data (via Cava singleton).
// 100% pure GPU Scene Graph batched Rectangles (ZERO Canvas, ZERO texture uploads!):
// resizing from 200px to 4K costs the EXACT same tiny CPU time!
Item {
    id: root

    property int bars: Cava.barCount
    property int segments: 12
    property real gap: 4
    property real segGap: 2

    property var peaks: {
        const p = []
        for (let i = 0; i < 28; i++) p.push(0)
        return p
    }
    property var displayVals: {
        const v = []
        for (let i = 0; i < 28; i++) v.push(0)
        return v
    }

    implicitWidth: 640
    implicitHeight: 132

    readonly property int n: Math.max(1, bars)
    readonly property int segs: Math.max(4, segments)
    readonly property real barW: Math.max(2, (width - gap * (n - 1)) / n)
    readonly property real segH: Math.max(2, (height - segGap * (segs - 1)) / segs)

    Connections {
        target: Cava
        function onFrameCounterChanged() {
            if (!root.visible) return
            const vals = Cava.values
            const nextV = new Array(root.n)
            const nextP = new Array(root.n)
            for (let i = 0; i < root.n; i++) {
                const v = i < vals.length ? (Number(vals[i]) || 0) : 0
                nextV[i] = v
                const prev = i < root.peaks.length ? root.peaks[i] : 0
                nextP[i] = v >= prev ? v : Math.max(0, prev - 0.028)
            }
            root.displayVals = nextV
            root.peaks = nextP
        }
    }

    Repeater {
        model: root.n

        Item {
            id: col
            required property int index
            readonly property real v: index < root.displayVals.length ? root.displayVals[index] : 0
            readonly property real pk: index < root.peaks.length ? root.peaks[index] : 0
            readonly property int litSegs: Math.round(v * root.segs)
            readonly property int peakSeg: Math.min(root.segs - 1, Math.floor(pk * root.segs))

            x: Math.round(index * (root.barW + root.gap))
            y: 0
            width: Math.ceil(root.barW)
            height: root.height

            Repeater {
                model: root.segs
                Rectangle {
                    required property int index
                    readonly property real frac: (index + 1) / root.segs
                    readonly property bool lit: index < col.litSegs
                    x: 0
                    y: Math.round(root.height - (index + 1) * root.segH - index * root.segGap)
                    width: col.width
                    height: Math.ceil(root.segH)
                    color: lit
                        ? (frac > 0.82 ? Theme.red : (frac > 0.56 ? Theme.gold : (frac > 0.30 ? Theme.cyan : Theme.green)))
                        : Theme.cavaIdle
                }
            }

            // Crisp falling white peak cap
            Rectangle {
                visible: col.pk > 0.04
                x: 0
                y: Math.round(root.height - (col.peakSeg + 1) * root.segH - col.peakSeg * root.segGap)
                width: col.width
                height: Math.max(2, Math.round(root.segH * 0.6))
                color: Theme.white
            }
        }
    }
}
