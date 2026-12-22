import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

// Renders all 6 customizable Layer 2 CAVA Audio Visualizer widgets with
// INDEPENDENT per-widget DSP (smoothing, gravity, noise gate, low/high freq
// cutoffs, reverse, horizontal mirror, monstercat envelope, target FPS throttle!)
// fed by the single shared 48-bin `Cava.rawValues` stream.
Item {
    id: root

    required property var widget
    property real uiScale: 1.0
    property bool previewMode: false

    readonly property string wType: widget ? String(widget.type || "cava_bars") : "cava_bars"
    readonly property int barCount: Math.max(4, Math.min(96, Math.round(widget && widget.barCount !== undefined ? Number(widget.barCount) : 24)))
    readonly property int segments: Math.max(3, Math.min(32, Math.round(widget && widget.segments !== undefined ? Number(widget.segments) : 12)))
    readonly property real barGap: Math.max(0, (widget && widget.barGap !== undefined ? Number(widget.barGap) : 4) * uiScale)
    readonly property real segGap: Math.max(0, (widget && widget.segGap !== undefined ? Number(widget.segGap) : 2) * uiScale)
    readonly property real sens: Math.max(0.1, widget && widget.sensitivity !== undefined ? Number(widget.sensitivity) : 1.0)
    readonly property string colorMode: widget && widget.cavaColorMode ? String(widget.cavaColorMode) : "mania"
    readonly property color col1: widget && widget.color ? widget.color : Theme.gold
    readonly property color col2: widget && widget.secondaryColor ? widget.secondaryColor : Theme.cyan
    readonly property color outCol: widget && widget.outlineColor ? widget.outlineColor : Theme.ink
    readonly property real outW: widget && widget.outlineWidth !== undefined ? Number(widget.outlineWidth) * uiScale : 0
    readonly property bool showPeaks: widget ? (widget.showPeaks !== false) : true
    readonly property bool mirrorY: !!(widget && (widget.mirrorY || wType === "cava_mirror" || wType === "cava_horizon"))
    readonly property bool roundedBars: !!(widget && widget.roundedBars)
    readonly property bool glowBars: !!(widget && widget.glowBars)
    readonly property bool waveFill: widget ? (widget.waveFill !== false) : true
    readonly property bool radialArt: !!(widget && widget.radialArt)
    readonly property real innerR: Math.max(8, (widget && widget.innerRadius !== undefined ? Number(widget.innerRadius) : 64) * uiScale)

    // Independent per-widget CAVA DSP parameters
    readonly property real lowCut: Math.max(0, Math.min(0.48, widget && widget.cavaLowCut !== undefined ? Number(widget.cavaLowCut) : 0.0))
    readonly property real highCut: Math.max(0.52, Math.min(1.0, widget && widget.cavaHighCut !== undefined ? Number(widget.cavaHighCut) : 1.0))
    readonly property real smoothFactor: Math.max(0, Math.min(0.94, widget && widget.cavaSmooth !== undefined ? Number(widget.cavaSmooth) : 0.35))
    readonly property real gravityStep: Math.max(0.004, Math.min(0.20, widget && widget.cavaGravity !== undefined ? Number(widget.cavaGravity) : 0.032))
    readonly property real noiseGate: Math.max(0, Math.min(0.35, widget && widget.cavaNoiseGate !== undefined ? Number(widget.cavaNoiseGate) : 0.0))
    readonly property bool reverseBars: !!(widget && widget.cavaReverse)
    readonly property bool mirrorX: !!(widget && widget.cavaMirrorX)
    readonly property bool monstercat: !!(widget && widget.cavaMonstercat)
    readonly property int targetFps: Math.max(10, Math.min(120, widget && widget.cavaFramerate !== undefined ? Math.round(Number(widget.cavaFramerate)) : 60))

    // Unlimited direct crisp canvas resolution (customWidth/customHeight overrides vizWidth/vizHeight!)
    readonly property real padSubtract: (!previewMode && widget && widget.bgEnabled) ? ((Number(widget.bgPadding) || 18) * 2 + (Number(widget.bgSlant) || 0)) : 0
    readonly property real padVSubtract: (!previewMode && widget && widget.bgEnabled) ? Math.max(12, (Number(widget.bgPadding) || 18) * 1.2) : 0
    readonly property real baseW: widget && widget.vizWidth !== undefined ? Number(widget.vizWidth) : (wType === "cava_radial" ? 260 : 560)
    readonly property real baseH: widget && widget.vizHeight !== undefined ? Number(widget.vizHeight) : (wType === "cava_radial" ? 260 : 132)
    readonly property real rawW: (!previewMode && widget && Number(widget.customWidth) > 0) ? Math.max(16, Number(widget.customWidth) - padSubtract) : (baseW * uiScale)
    readonly property real rawH: (!previewMode && widget && Number(widget.customHeight) > 0) ? Math.max(16, Number(widget.customHeight) - padVSubtract) : (baseH * uiScale)

    implicitWidth: Math.round(rawW)
    implicitHeight: Math.round(rawH)
    width: implicitWidth
    height: implicitHeight

    property var smoothVals: []
    property var peaks: []
    property double lastPaintMs: 0
    property bool _settledZero: false

    function computePreviewValues() {
        const n = root.barCount
        const out = new Array(n)
        for (let i = 0; i < n; i++) {
            const idx = root.reverseBars ? (n - 1 - i) : i
            const t = root.mirrorX ? Math.abs((idx / Math.max(1, n - 1)) * 2 - 1) : (idx / Math.max(1, n - 1))
            const v = 0.28 + 0.56 * Math.abs(Math.sin(t * Math.PI * 2.2 + 0.6)) * (0.55 + 0.45 * Math.sin(t * Math.PI))
            out[i] = Math.max(0.08, Math.min(1.0, v))
        }
        return out
    }

    function processFrame() {
        const src = Cava.rawValues || []
        const sLen = src.length
        const n = root.barCount
        const raw = new Array(n)

        const startBin = Math.floor(root.lowCut * Math.max(0, sLen - 1))
        const endBin = Math.max(startBin + 1, Math.ceil(root.highCut * Math.max(0, sLen - 1)))
        const span = Math.max(1, endBin - startBin)

        for (let i = 0; i < n; i++) {
            if (sLen === 0) {
                raw[i] = 0
                continue
            }
            let t = i / Math.max(1, n - 1)
            if (root.mirrorX) t = Math.abs(t * 2 - 1)
            if (root.reverseBars) t = 1 - t
            const pos = startBin + t * span
            const lo = Math.max(0, Math.min(sLen - 1, Math.floor(pos)))
            const hi = Math.max(0, Math.min(sLen - 1, lo + 1))
            const f = pos - lo
            let v = ((Number(src[lo]) || 0) * (1 - f) + (Number(src[hi]) || 0) * f) * root.sens
            if (v < root.noiseGate) v = 0
            raw[i] = Math.max(0, Math.min(1.0, v))
        }

        // Optional Monstercat-style neighbor envelope smoothing
        if (root.monstercat && n > 2) {
            const m = raw.slice()
            for (let a = 0; a < n; a++) {
                let best = m[a]
                for (let b = Math.max(0, a - 4); b <= Math.min(n - 1, a + 4); b++) {
                    const dist = Math.abs(a - b)
                    if (dist === 0) continue
                    const decay = m[b] / Math.pow(1.42, dist)
                    if (decay > best) best = decay
                }
                raw[a] = best
            }
        }

        // Per-widget temporal smoothing & gravity falloff
        const nextSmooth = new Array(n)
        const nextPeaks = new Array(n)
        const s = root.smoothFactor
        const g = root.gravityStep
        let peakMax = 0
        for (let k = 0; k < n; k++) {
            const prevS = k < root.smoothVals.length ? root.smoothVals[k] : 0
            const tgt = raw[k]
            // Rise fast, fall with widget's own smoothing + gravity!
            let cur = tgt >= prevS ? (prevS * (s * 0.45) + tgt * (1 - s * 0.45)) : Math.max(tgt, prevS - Math.max(g * 0.55, (prevS - tgt) * (1 - s)))
            cur = Math.max(0, Math.min(1.0, cur))
            nextSmooth[k] = cur

            const prevP = k < root.peaks.length ? root.peaks[k] : 0
            const pk = cur >= prevP ? cur : Math.max(0, prevP - g)
            nextPeaks[k] = pk
            if (cur > peakMax) peakMax = cur
            if (pk > peakMax) peakMax = pk
        }
        root.smoothVals = nextSmooth
        root.peaks = nextPeaks
        root._settledZero = (peakMax < 0.004)
    }

    function barColor(fracY, i, n) {
        if (root.colorMode === "rainbow") {
            const hue = ((i / Math.max(1, n)) * 300) % 360
            return "hsl(" + Math.round(hue) + ",92%,58%)"
        }
        if (root.colorMode === "solid") return String(root.col1)
        if (root.colorMode === "dual") return fracY > 0.52 ? String(root.col2) : String(root.col1)
        if (fracY > 0.80) return String(Theme.red)
        if (fracY > 0.54) return String(Theme.gold)
        if (fracY > 0.28) return String(Theme.cyan)
        return String(Theme.green)
    }

    function roundRect(ctx, x, y, w, h, r) {
        const rr = Math.min(r, w / 2, h / 2)
        if (rr <= 0.5) { ctx.fillRect(x, y, w, h); return }
        ctx.beginPath()
        ctx.moveTo(x + rr, y)
        ctx.lineTo(x + w - rr, y)
        ctx.quadraticCurveTo(x + w, y, x + w, y + rr)
        ctx.lineTo(x + w, y + h - rr)
        ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h)
        ctx.lineTo(x + rr, y + h)
        ctx.quadraticCurveTo(x, y + h, x, y + h - rr)
        ctx.lineTo(x, y + rr)
        ctx.quadraticCurveTo(x, y, x + rr, y)
        ctx.closePath()
        ctx.fill()
    }

    Timer {
        id: settleTimer
        interval: 34
        repeat: true
        running: !Cava.hasSignal && !root._settledZero && root.visible && !root.previewMode
        onTriggered: {
            root.processFrame()
            vizCanvas.requestPaint()
        }
    }

    Connections {
        target: Cava
        function onFrameCounterChanged() {
            if (!root.visible || root.previewMode) return
            if (!Cava.hasSignal && root._settledZero) return
            const now = Date.now()
            const minInterval = 1000 / Math.max(10, root.targetFps)
            if (now - root.lastPaintMs < minInterval * 0.85) return
            root.lastPaintMs = now
            root.processFrame()
            vizCanvas.requestPaint()
        }
    }

    onWTypeChanged: vizCanvas.requestPaint()
    onBarCountChanged: vizCanvas.requestPaint()
    onSegmentsChanged: vizCanvas.requestPaint()
    onBarGapChanged: vizCanvas.requestPaint()
    onSegGapChanged: vizCanvas.requestPaint()
    onColorModeChanged: vizCanvas.requestPaint()
    onCol1Changed: vizCanvas.requestPaint()
    onCol2Changed: vizCanvas.requestPaint()
    onShowPeaksChanged: vizCanvas.requestPaint()
    onMirrorYChanged: vizCanvas.requestPaint()
    onMirrorXChanged: vizCanvas.requestPaint()
    onReverseBarsChanged: vizCanvas.requestPaint()
    onRoundedBarsChanged: vizCanvas.requestPaint()
    onGlowBarsChanged: vizCanvas.requestPaint()
    onWaveFillChanged: vizCanvas.requestPaint()
    onInnerRChanged: vizCanvas.requestPaint()
    onSensChanged: vizCanvas.requestPaint()
    onWidthChanged: vizCanvas.requestPaint()
    onHeightChanged: vizCanvas.requestPaint()

    Canvas {
        id: vizCanvas
        anchors.fill: parent
        Component.onCompleted: requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            const w = width
            const h = height
            ctx.reset()
            if (w <= 2 || h <= 2) return

            const vals = root.previewMode ? root.computePreviewValues() : (root.smoothVals.length === root.barCount ? root.smoothVals : new Array(root.barCount).fill(0))
            const n = vals.length
            const pks = root.previewMode ? vals : root.peaks

            if (root.glowBars) {
                ctx.shadowBlur = Math.max(4, 12 * root.uiScale)
                ctx.shadowColor = String(root.col1)
            } else {
                ctx.shadowBlur = 0
            }

            // ---- 1) SONIC RING EQ (360° RADIAL) ----
            if (root.wType === "cava_radial") {
                const cx = w / 2, cy = h / 2
                const minSide = Math.min(w, h)
                const baseR = Math.min(minSide * 0.36, root.innerR * (minSide / Math.max(1, 260 * root.uiScale)))
                const maxLen = Math.max(6, minSide * 0.48 - baseR)
                const barW = Math.max(2, (2 * Math.PI * baseR / n) - root.barGap * 0.65)

                ctx.beginPath()
                ctx.arc(cx, cy, baseR, 0, Math.PI * 2)
                ctx.lineWidth = Math.max(1.5, 2.2 * root.uiScale)
                ctx.strokeStyle = root.col1
                ctx.stroke()

                for (let i = 0; i < n; i++) {
                    const ang = (i / n) * Math.PI * 2 - Math.PI / 2
                    const v = vals[i]
                    const len = Math.max(2, v * maxLen)
                    ctx.beginPath()
                    ctx.moveTo(cx + Math.cos(ang) * (baseR + 3), cy + Math.sin(ang) * (baseR + 3))
                    ctx.lineTo(cx + Math.cos(ang) * (baseR + 3 + len), cy + Math.sin(ang) * (baseR + 3 + len))
                    ctx.lineWidth = barW
                    ctx.lineCap = root.roundedBars ? "round" : "butt"
                    ctx.strokeStyle = root.barColor(v, i, n)
                    ctx.stroke()

                    if (root.showPeaks && i < pks.length && pks[i] > 0.08) {
                        const pr = baseR + 6 + pks[i] * maxLen
                        ctx.beginPath()
                        ctx.arc(cx + Math.cos(ang) * pr, cy + Math.sin(ang) * pr, Math.max(1.5, barW * 0.42), 0, Math.PI * 2)
                        ctx.fillStyle = "#FFFFFF"
                        ctx.fill()
                    }
                }
                return
            }

            // ---- 2) CYBER WAVE (SMOOTH AREA RIBBON) ----
            if (root.wType === "cava_wave") {
                const step = w / Math.max(1, n - 1)
                const baseLine = root.mirrorY ? h / 2 : h - 4
                const grad = ctx.createLinearGradient(0, 0, w, 0)
                if (root.colorMode === "rainbow") {
                    grad.addColorStop(0.0, "#00A838")
                    grad.addColorStop(0.33, "#28D8FF")
                    grad.addColorStop(0.66, "#F8E000")
                    grad.addColorStop(1.0, "#D81800")
                } else {
                    grad.addColorStop(0.0, String(root.col1))
                    grad.addColorStop(1.0, root.colorMode === "solid" ? String(root.col1) : String(root.col2))
                }

                function buildCurve(sign) {
                    ctx.beginPath()
                    ctx.moveTo(0, baseLine)
                    for (let i = 0; i < n; i++) {
                        const amp = (root.mirrorY ? (h * 0.46) : (h * 0.88)) * vals[i]
                        const px = i * step
                        const py = baseLine - sign * amp
                        if (i === 0) ctx.lineTo(px, py)
                        else {
                            const prevAmp = (root.mirrorY ? (h * 0.46) : (h * 0.88)) * vals[i - 1]
                            const mx = ((i - 1) * step + px) / 2
                            const my = ((baseLine - sign * prevAmp) + py) / 2
                            ctx.quadraticCurveTo((i - 1) * step, baseLine - sign * prevAmp, mx, my)
                        }
                    }
                    ctx.lineTo(w, baseLine - sign * (root.mirrorY ? h * 0.46 : h * 0.88) * vals[n - 1])
                    ctx.lineTo(w, baseLine)
                    ctx.closePath()
                }

                buildCurve(1)
                if (root.waveFill) {
                    ctx.globalAlpha = 0.62
                    ctx.fillStyle = grad
                    ctx.fill()
                    ctx.globalAlpha = 1.0
                }
                ctx.lineWidth = Math.max(2, root.outW > 0 ? root.outW : 3 * root.uiScale)
                ctx.strokeStyle = root.colorMode === "solid" ? "#FFFFFF" : grad
                ctx.stroke()

                if (root.mirrorY) {
                    buildCurve(-1)
                    if (root.waveFill) {
                        ctx.globalAlpha = 0.40
                        ctx.fillStyle = grad
                        ctx.fill()
                        ctx.globalAlpha = 1.0
                    }
                    ctx.stroke()
                }
                return
            }

            // ---- 3) HORIZON PULSE LINE ----
            if (root.wType === "cava_horizon") {
                const barW = Math.max(2, (w - root.barGap * (n - 1)) / n)
                const mid = h / 2
                ctx.fillStyle = "rgba(255,255,255,0.28)"
                ctx.fillRect(0, mid - 1, w, 2)
                for (let i = 0; i < n; i++) {
                    const bx = i * (barW + root.barGap)
                    const halfH = Math.max(2, vals[i] * (h * 0.46))
                    ctx.fillStyle = root.barColor(vals[i], i, n)
                    root.roundRect(ctx, bx, mid - halfH, barW, halfH * 2, root.roundedBars ? barW / 2 : 0)
                }
                return
            }

            // ---- 4) BARS / MIRROR / MATRIX BLOCKS ----
            const barW = Math.max(2, (w - root.barGap * (n - 1)) / n)
            const segs = root.mirrorY ? Math.max(3, Math.floor(root.segments / 2)) : root.segments
            const availH = root.mirrorY ? (h / 2 - 2) : h
            const segH = Math.max(1.5, (availH - root.segGap * (segs - 1)) / segs)
            const isBlocks = root.wType === "cava_blocks"

            for (let i = 0; i < n; i++) {
                const bx = Math.round(i * (barW + root.barGap))
                const v = vals[i]
                const lit = Math.round(v * segs)

                for (let s = 0; s < segs; s++) {
                    const frac = (s + 1) / segs
                    if (s >= lit) {
                        if (isBlocks && !root.previewMode) {
                            ctx.fillStyle = "rgba(0,0,0,0.22)"
                            const byIdle = root.mirrorY ? Math.round(h / 2 - (s + 1) * segH - s * root.segGap) : Math.round(h - (s + 1) * segH - s * root.segGap)
                            ctx.fillRect(bx, byIdle, Math.ceil(barW), Math.ceil(segH))
                        }
                        continue
                    }

                    ctx.fillStyle = root.barColor(frac, i, n)
                    if (root.mirrorY) {
                        const topY = Math.round(h / 2 - (s + 1) * segH - s * root.segGap)
                        const botY = Math.round(h / 2 + s * (segH + root.segGap))
                        const r = root.roundedBars ? Math.min(barW, segH) * 0.45 : 0
                        root.roundRect(ctx, bx, topY, Math.ceil(barW), Math.ceil(segH), r)
                        root.roundRect(ctx, bx, botY, Math.ceil(barW), Math.ceil(segH), r)
                    } else {
                        const by = Math.round(h - (s + 1) * segH - s * root.segGap)
                        const r = root.roundedBars ? Math.min(barW, segH) * 0.45 : 0
                        root.roundRect(ctx, bx, by, Math.ceil(barW), Math.ceil(segH), r)
                        if (isBlocks && root.outW > 0) {
                            ctx.strokeStyle = root.outCol
                            ctx.lineWidth = Math.max(1, root.outW)
                            ctx.strokeRect(bx + 0.5, by + 0.5, Math.ceil(barW) - 1, Math.ceil(segH) - 1)
                        }
                    }
                }

                if (lit === 0 && !root.previewMode) {
                    ctx.fillStyle = "rgba(255,255,255,0.22)"
                    if (root.mirrorY) ctx.fillRect(bx, Math.round(h / 2 - 1), Math.ceil(barW), 2)
                    else ctx.fillRect(bx, Math.round(h - 3), Math.ceil(barW), 2)
                }

                if (root.showPeaks && i < pks.length && pks[i] > 0.05) {
                    const ps = Math.min(segs - 1, Math.floor(pks[i] * segs))
                    ctx.fillStyle = "#FFFFFF"
                    const capH = Math.max(2, Math.round(segH * 0.55))
                    if (root.mirrorY) {
                        const topPy = Math.round(h / 2 - (ps + 1) * segH - ps * root.segGap)
                        const botPy = Math.round(h / 2 + ps * (segH + root.segGap) + segH - capH)
                        ctx.fillRect(bx, topPy, Math.ceil(barW), capH)
                        ctx.fillRect(bx, botPy, Math.ceil(barW), capH)
                    } else {
                        const py = Math.round(h - (ps + 1) * segH - ps * root.segGap)
                        ctx.fillRect(bx, py, Math.ceil(barW), capH)
                    }
                }
            }
        }
    }

    // Optional live album art circle nestled inside the Sonic Ring EQ core!
    ClippingRectangle {
        visible: root.wType === "cava_radial" && root.radialArt
        anchors.centerIn: parent
        readonly property real d: Math.max(24, Math.min(root.width, root.height) * 0.44)
        width: Math.round(d)
        height: Math.round(d)
        radius: Math.round(d / 2)
        color: Theme.ink
        border.color: root.col1
        border.width: 2

        Image {
            anchors.fill: parent
            source: (!root.previewMode && Media.artUrl) ? Media.artUrl : ""
            sourceSize.width: Math.max(64, Math.min(256, Math.round(parent.width * 2)))
            sourceSize.height: Math.max(64, Math.min(256, Math.round(parent.height * 2)))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            visible: status === Image.Ready
        }
        PixelIcon {
            anchors.centerIn: parent
            visible: root.previewMode || !Media.artUrl
            kind: "note"
            size: Math.round(parent.width * 0.56)
            color: root.col1
            accentColor: root.col2
        }
    }
}
