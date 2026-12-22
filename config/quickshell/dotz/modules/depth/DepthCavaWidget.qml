import QtQuick
import QtQuick.Shapes
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

// Renders all 6 customizable Layer 2 CAVA Audio Visualizer widgets using
// 100% PURE GPU SCENE GRAPH primitives (batched Rectangles + smooth CurveRenderer Shape).
// ZERO software Canvas! ZERO RGBA texture uploads!
// Full 60 FPS when audio is playing, 0% repaints in silence, and cost scales
// ONLY with barCount — resizing from 200px to 4K takes the exact same tiny CPU time!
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

    // Unlimited direct crisp vector size (customWidth/customHeight overrides vizWidth/vizHeight!)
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
    property bool _settledZero: true

    readonly property var displayVals: previewMode ? computePreviewValues() : (smoothVals.length === barCount ? smoothVals : zeroArray(barCount))
    readonly property var displayPeaks: previewMode ? displayVals : (peaks.length === barCount ? peaks : zeroArray(barCount))

    function zeroArray(n) {
        const a = new Array(n)
        for (let i = 0; i < n; i++) a[i] = 0
        return a
    }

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

    function barColor(fracY, i, n) {
        if (root.colorMode === "rainbow") {
            return Qt.hsla(((i / Math.max(1, n)) * 0.83) % 1.0, 0.92, 0.58, 1.0)
        }
        if (root.colorMode === "solid") return root.col1
        if (root.colorMode === "dual") return fracY > 0.52 ? root.col2 : root.col1
        if (fracY > 0.80) return Theme.red
        if (fracY > 0.54) return Theme.gold
        if (fracY > 0.28) return Theme.cyan
        return Theme.green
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
            if (sLen === 0) { raw[i] = 0; continue }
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

        // Optional Monstercat neighbor envelope smoothing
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

        const nextSmooth = new Array(n)
        const nextPeaks = new Array(n)
        const s = root.smoothFactor
        const g = root.gravityStep
        let peakMax = 0
        for (let k = 0; k < n; k++) {
            const prevS = k < root.smoothVals.length ? root.smoothVals[k] : 0
            const tgt = raw[k]
            let cur = tgt >= prevS
                ? (prevS * (s * 0.45) + tgt * (1 - s * 0.45))
                : Math.max(tgt, prevS - Math.max(g * 0.55, (prevS - tgt) * (1 - s)))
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

    // Smooth 60 FPS gravity settle after audio stops -> self-pauses at 0% CPU!
    Timer {
        id: settleTimer
        interval: 16
        repeat: true
        running: !Cava.hasSignal && !root._settledZero && root.visible && !root.previewMode
        onTriggered: root.processFrame()
    }

    Connections {
        target: Cava
        function onFrameCounterChanged() {
            if (!root.visible || root.previewMode) return
            if (!Cava.hasSignal && root._settledZero) return
            // Only throttle when user explicitly picked a lower widget FPS than CAVA engine FPS
            if (root.targetFps < Cava.engineFramerate) {
                const now = Date.now()
                const minInterval = 1000 / Math.max(10, root.targetFps)
                if (now - root.lastPaintMs < minInterval * 0.92) return
                root.lastPaintMs = now
            }
            root.processFrame()
        }
    }

    // ---- 1) SONIC RING EQ (360° RADIAL — pure GPU rotated Rectangles!) ----
    Loader {
        anchors.fill: parent
        active: root.wType === "cava_radial"
        sourceComponent: Item {
            id: radBox
            anchors.fill: parent
            readonly property real minSide: Math.min(width, height)
            readonly property real baseR: Math.min(minSide * 0.36, root.innerR * (minSide / Math.max(1, 260 * root.uiScale)))
            readonly property real maxLen: Math.max(6, minSide * 0.48 - baseR)
            readonly property real barW: Math.max(2, (2 * Math.PI * baseR / root.barCount) - root.barGap * 0.65)

            // Ring outline (centered on baseR to match original Canvas stroke)
            Rectangle {
                anchors.centerIn: parent
                readonly property real lw: Math.max(1.5, 2.2 * root.uiScale)
                width: Math.round(radBox.baseR * 2 + lw)
                height: width
                radius: width / 2
                color: "transparent"
                border.color: root.col1
                border.width: lw
            }

            Repeater {
                model: root.barCount
                Item {
                    id: spoke
                    required property int index
                    readonly property real v: index < root.displayVals.length ? root.displayVals[index] : 0
                    readonly property real pk: index < root.displayPeaks.length ? root.displayPeaks[index] : 0
                    readonly property real angDeg: (index / root.barCount) * 360 - 90
                    x: radBox.width / 2
                    y: radBox.height / 2
                    width: 0; height: 0
                    rotation: angDeg

                    Rectangle {
                        x: radBox.baseR + 3
                        y: -radBox.barW / 2
                        width: Math.max(2, spoke.v * radBox.maxLen)
                        height: radBox.barW
                        radius: root.roundedBars ? height / 2 : 0
                        color: root.barColor(spoke.v, spoke.index, root.barCount)
                    }

                    Rectangle {
                        visible: root.showPeaks && spoke.pk > 0.08
                        readonly property real d: Math.max(3, radBox.barW * 0.84)
                        x: radBox.baseR + 6 + spoke.pk * radBox.maxLen - d / 2
                        y: -d / 2
                        width: d; height: d; radius: d / 2
                        color: Theme.white
                    }
                }
            }
        }
    }

    // ---- 2) CYBER WAVE (smooth curved GPU CurveRenderer + LinearGradient!) ----
    Loader {
        anchors.fill: parent
        active: root.wType === "cava_wave"
        sourceComponent: Item {
            id: waveBox
            anchors.fill: parent
            readonly property real baseLine: root.mirrorY ? height / 2 : height - 4
            readonly property real ampScale: root.mirrorY ? (height * 0.46) : (height * 0.88)

            function buildWaveSvg(sign) {
                const vals = root.displayVals
                const n = vals.length
                if (n < 2) return ""
                const w = Math.max(1, waveBox.width)
                const step = w / (n - 1)
                const bl = waveBox.baseLine
                const amp = waveBox.ampScale
                let d = "M 0 " + bl.toFixed(1)
                for (let i = 0; i < n; i++) {
                    const px = i * step
                    const py = bl - sign * amp * vals[i]
                    if (i === 0) {
                        d += " L " + px.toFixed(1) + " " + py.toFixed(1)
                    } else {
                        const ppx = (i - 1) * step
                        const ppy = bl - sign * amp * vals[i - 1]
                        const mx = (ppx + px) * 0.5
                        const my = (ppy + py) * 0.5
                        d += " Q " + ppx.toFixed(1) + " " + ppy.toFixed(1) + " " + mx.toFixed(1) + " " + my.toFixed(1)
                    }
                }
                const lastY = bl - sign * amp * vals[n - 1]
                d += " L " + w.toFixed(1) + " " + lastY.toFixed(1) + " L " + w.toFixed(1) + " " + bl.toFixed(1) + " Z"
                return d
            }

            readonly property string topSvg: buildWaveSvg(1)
            readonly property string botSvg: root.mirrorY ? buildWaveSvg(-1) : ""

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.colorMode === "solid" ? Theme.white : (root.colorMode === "rainbow" ? Theme.cyan : root.col2)
                    strokeWidth: Math.max(2, root.outW > 0 ? root.outW : 3 * root.uiScale)
                    joinStyle: ShapePath.RoundJoin
                    fillGradient: root.waveFill ? topGrad : null
                    PathSvg { path: waveBox.topSvg }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.mirrorY ? (root.colorMode === "solid" ? Theme.white : (root.colorMode === "rainbow" ? Theme.cyan : root.col1)) : "transparent"
                    strokeWidth: root.mirrorY ? Math.max(2, root.outW > 0 ? root.outW : 3 * root.uiScale) : 0
                    joinStyle: ShapePath.RoundJoin
                    fillGradient: (root.mirrorY && root.waveFill) ? botGrad : null
                    PathSvg { path: waveBox.botSvg }
                }
            }

            LinearGradient {
                id: topGrad
                x1: 0; y1: 0; x2: waveBox.width; y2: 0
                GradientStop { position: 0.0; color: Qt.alpha(root.colorMode === "rainbow" ? Theme.green : root.col1, 0.62) }
                GradientStop { position: 0.33; color: Qt.alpha(root.colorMode === "rainbow" ? Theme.cyan : root.col1, 0.62) }
                GradientStop { position: 0.66; color: Qt.alpha(root.colorMode === "rainbow" ? Theme.gold : (root.colorMode === "solid" ? root.col1 : root.col2), 0.62) }
                GradientStop { position: 1.0; color: Qt.alpha(root.colorMode === "rainbow" ? Theme.red : (root.colorMode === "solid" ? root.col1 : root.col2), 0.62) }
            }
            LinearGradient {
                id: botGrad
                x1: 0; y1: 0; x2: waveBox.width; y2: 0
                GradientStop { position: 0.0; color: Qt.alpha(root.colorMode === "rainbow" ? Theme.green : root.col1, 0.40) }
                GradientStop { position: 0.33; color: Qt.alpha(root.colorMode === "rainbow" ? Theme.cyan : root.col1, 0.40) }
                GradientStop { position: 0.66; color: Qt.alpha(root.colorMode === "rainbow" ? Theme.gold : (root.colorMode === "solid" ? root.col1 : root.col2), 0.40) }
                GradientStop { position: 1.0; color: Qt.alpha(root.colorMode === "rainbow" ? Theme.red : (root.colorMode === "solid" ? root.col1 : root.col2), 0.40) }
            }
        }
    }

    // ---- 3) HORIZON PULSE LINE (1 GPU Rectangle per bar!) ----
    Loader {
        anchors.fill: parent
        active: root.wType === "cava_horizon"
        sourceComponent: Item {
            id: horBox
            anchors.fill: parent
            readonly property real barW: Math.max(2, (width - root.barGap * (root.barCount - 1)) / root.barCount)

            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right
                y: Math.round(horBox.height / 2 - 1)
                height: 2
                color: Qt.rgba(1, 1, 1, 0.28)
            }

            Repeater {
                model: root.barCount
                Rectangle {
                    required property int index
                    readonly property real v: index < root.displayVals.length ? root.displayVals[index] : 0
                    readonly property real halfH: Math.max(2, v * (horBox.height * 0.46))
                    readonly property color barCol: root.barColor(v, index, root.barCount)
                    x: index * (horBox.barW + root.barGap)
                    y: horBox.height / 2 - halfH
                    width: horBox.barW
                    height: halfH * 2
                    radius: root.roundedBars ? width / 2 : 0
                    color: barCol
                    border.color: root.glowBars ? Qt.alpha(barCol, 0.55) : "transparent"
                    border.width: root.glowBars ? 2 : 0
                }
            }
        }
    }

    // ---- 4) BARS / MIRROR / MATRIX BLOCKS (batched pure GPU Rectangles — 1 draw call!) ----
    Loader {
        anchors.fill: parent
        active: root.wType !== "cava_radial" && root.wType !== "cava_wave" && root.wType !== "cava_horizon"
        sourceComponent: Item {
            id: barsBox
            anchors.fill: parent
            readonly property int n: root.barCount
            readonly property real barW: Math.max(2, (width - root.barGap * (n - 1)) / n)
            readonly property int segs: root.mirrorY ? Math.max(3, Math.floor(root.segments / 2)) : root.segments
            readonly property real availH: root.mirrorY ? (height / 2 - 2) : height
            readonly property real segH: Math.max(1.5, (availH - root.segGap * (segs - 1)) / segs)
            readonly property bool isBlocks: root.wType === "cava_blocks"

            Repeater {
                model: barsBox.n
                Item {
                    id: col
                    required property int index
                    readonly property real v: index < root.displayVals.length ? root.displayVals[index] : 0
                    readonly property real pk: index < root.displayPeaks.length ? root.displayPeaks[index] : 0
                    readonly property int lit: Math.round(v * barsBox.segs)
                    readonly property int peakSeg: Math.min(barsBox.segs - 1, Math.floor(pk * barsBox.segs))

                    x: index * (barsBox.barW + root.barGap)
                    y: 0
                    width: barsBox.barW
                    height: barsBox.height

                    // Upper / standard LED segments (exact uniform spacing, zero rounding overlap!)
                    Repeater {
                        model: barsBox.segs
                        Rectangle {
                            required property int index
                            readonly property real frac: (index + 1) / barsBox.segs
                            readonly property bool isLit: index < col.lit
                            readonly property color segCol: root.barColor(frac, col.index, barsBox.n)
                            visible: isLit || (barsBox.isBlocks && !root.previewMode)
                            x: 0
                            y: barsBox.mirrorY
                                ? (barsBox.height / 2 - (index + 1) * barsBox.segH - index * root.segGap)
                                : (barsBox.height - (index + 1) * barsBox.segH - index * root.segGap)
                            width: col.width
                            height: barsBox.segH
                            radius: root.roundedBars ? Math.min(width, height) * 0.45 : 0
                            color: isLit ? segCol : Qt.rgba(0, 0, 0, 0.22)
                            border.color: (isLit && barsBox.isBlocks && root.outW > 0) ? root.outCol : ((isLit && root.glowBars) ? Qt.alpha(segCol, 0.5) : "transparent")
                            border.width: (isLit && barsBox.isBlocks && root.outW > 0) ? Math.max(1, root.outW) : ((isLit && root.glowBars) ? 1.5 : 0)
                        }
                    }

                    // Mirrored lower LED segments (only instantiated when mirrorY is true!)
                    Repeater {
                        model: barsBox.mirrorY ? barsBox.segs : 0
                        Rectangle {
                            required property int index
                            readonly property real frac: (index + 1) / barsBox.segs
                            readonly property bool isLit: index < col.lit
                            readonly property color segCol: root.barColor(frac, col.index, barsBox.n)
                            visible: isLit || (barsBox.isBlocks && !root.previewMode)
                            x: 0
                            y: barsBox.height / 2 + index * (barsBox.segH + root.segGap)
                            width: col.width
                            height: barsBox.segH
                            radius: root.roundedBars ? Math.min(width, height) * 0.45 : 0
                            color: isLit ? segCol : Qt.rgba(0, 0, 0, 0.22)
                            border.color: (isLit && barsBox.isBlocks && root.outW > 0) ? root.outCol : ((isLit && root.glowBars) ? Qt.alpha(segCol, 0.5) : "transparent")
                            border.width: (isLit && barsBox.isBlocks && root.outW > 0) ? Math.max(1, root.outW) : ((isLit && root.glowBars) ? 1.5 : 0)
                        }
                    }

                    // Quiet baseline dot when column is at 0
                    Rectangle {
                        visible: col.lit === 0 && !root.previewMode
                        x: 0
                        y: barsBox.mirrorY ? (barsBox.height / 2 - 1) : (barsBox.height - 3)
                        width: col.width
                        height: 2
                        color: Qt.rgba(1, 1, 1, 0.22)
                    }

                    // Crisp white peak cap (upper)
                    Rectangle {
                        visible: root.showPeaks && col.pk > 0.05
                        x: 0
                        y: barsBox.mirrorY
                            ? (barsBox.height / 2 - (col.peakSeg + 1) * barsBox.segH - col.peakSeg * root.segGap)
                            : (barsBox.height - (col.peakSeg + 1) * barsBox.segH - col.peakSeg * root.segGap)
                        width: col.width
                        height: Math.max(2, barsBox.segH * 0.55)
                        color: Theme.white
                    }

                    // Crisp white peak cap (lower mirror)
                    Rectangle {
                        visible: barsBox.mirrorY && root.showPeaks && col.pk > 0.05
                        readonly property real capH: Math.max(2, barsBox.segH * 0.55)
                        x: 0
                        y: barsBox.height / 2 + col.peakSeg * (barsBox.segH + root.segGap) + barsBox.segH - capH
                        width: col.width
                        height: capH
                        color: Theme.white
                    }
                }
            }
        }
    }

    // Optional center album art disc inside Sonic Ring EQ (true circular clip + capped sourceSize!)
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
        contentInsideBorder: true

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
