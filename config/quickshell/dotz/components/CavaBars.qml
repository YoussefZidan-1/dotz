import QtQuick
import qs.theme
import qs.services

// Real-time 16-bit Mania arcade audio spectrum analyzer driven by live
// /usr/bin/cava FFT data (via Cava singleton). Flat segmented pixel bars
// colored green -> cyan -> gold -> red with falling white peak caps.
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

    implicitWidth: 640
    implicitHeight: 132

    // Decay peak caps smoothly with classic arcade gravity
    Connections {
        target: Cava
        function onFrameCounterChanged() {
            if (!root.visible) return
            const vals = Cava.values
            const next = root.peaks.slice(0, root.bars)
            while (next.length < root.bars) next.push(0)
            for (let i = 0; i < root.bars; i++) {
                const v = i < vals.length ? vals[i] : 0
                if (v >= next[i]) next[i] = v
                else next[i] = Math.max(0, next[i] - 0.028)
            }
            root.peaks = next
            canvas.requestPaint()
        }
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            const w = width
            const h = height
            ctx.reset()
            if (w <= 0 || h <= 0) return

            const n = Math.max(1, root.bars)
            const segs = Math.max(4, root.segments)
            const barW = Math.max(4, (w - root.gap * (n - 1)) / n)
            const segH = Math.max(3, (h - root.segGap * (segs - 1)) / segs)
            const vals = Cava.values
            const pks = root.peaks

            for (let i = 0; i < n; i++) {
                const bx = Math.round(i * (barW + root.gap))
                const v = i < vals.length ? vals[i] : 0
                const litSegs = Math.round(v * segs)

                // Faint unlit grid slots for authentic arcade LED console look
                for (let s = 0; s < segs; s++) {
                    const by = Math.round(h - (s + 1) * segH - s * root.segGap)
                    if (s < litSegs) {
                        const frac = (s + 1) / segs
                        if (frac > 0.82) ctx.fillStyle = Theme.red
                        else if (frac > 0.56) ctx.fillStyle = Theme.gold
                        else if (frac > 0.30) ctx.fillStyle = Theme.cyan
                        else ctx.fillStyle = Theme.green
                    } else {
                        ctx.fillStyle = Theme.cavaIdle
                    }
                    ctx.fillRect(bx, by, Math.ceil(barW), Math.ceil(segH))
                }

                // Falling crisp white peak cap
                const pk = i < pks.length ? pks[i] : 0
                if (pk > 0.04) {
                    const ps = Math.min(segs - 1, Math.floor(pk * segs))
                    const py = Math.round(h - (ps + 1) * segH - ps * root.segGap)
                    ctx.fillStyle = Theme.white
                    ctx.fillRect(bx, py, Math.ceil(barW), Math.max(2, Math.round(segH * 0.6)))
                }
            }
        }
    }
}
