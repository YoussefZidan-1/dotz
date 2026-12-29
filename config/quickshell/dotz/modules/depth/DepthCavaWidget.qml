import QtQuick
import QtQuick.Shapes
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

// Renders all 6 customizable Layer 2 CAVA Audio Visualizer widgets using
// 100% PURE GPU SCENE GRAPH primitives + imperative per-column updates.
// Zero per-frame array/string churn and zero CurveRenderer CPU tessellation!
Item {
    id: root

    required property var widget
    property real uiScale: 1.0
    property bool previewMode: false

    readonly property string wType: widget ? String(widget.type || "cava_bars") : "cava_bars"
    readonly property int barCount: Math.max(4, Math.min(48, Math.round(widget && widget.barCount !== undefined ? Number(widget.barCount) : 24)))
    readonly property int maxSegsForBars: Math.max(4, Math.min(32, Math.floor(768 / Math.max(1, barCount))))
    readonly property int segments: Math.max(3, Math.min(maxSegsForBars, Math.round(widget && widget.segments !== undefined ? Number(widget.segments) : 12)))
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

    readonly property real lowCut: Math.max(0, Math.min(0.48, widget && widget.cavaLowCut !== undefined ? Number(widget.cavaLowCut) : 0.0))
    readonly property real highCut: Math.max(0.52, Math.min(1.0, widget && widget.cavaHighCut !== undefined ? Number(widget.cavaHighCut) : 1.0))
    readonly property real smoothFactor: Math.max(0, Math.min(0.94, widget && widget.cavaSmooth !== undefined ? Number(widget.cavaSmooth) : 0.35))
    readonly property real gravityStep: Math.max(0.004, Math.min(0.20, widget && widget.cavaGravity !== undefined ? Number(widget.cavaGravity) : 0.032))
    readonly property real noiseGate: Math.max(0, Math.min(0.35, widget && widget.cavaNoiseGate !== undefined ? Number(widget.cavaNoiseGate) : 0.0))
    readonly property bool reverseBars: !!(widget && widget.cavaReverse)
    readonly property bool mirrorX: !!(widget && widget.cavaMirrorX)
    readonly property bool monstercat: !!(widget && widget.cavaMonstercat)
    readonly property int targetFps: Math.max(10, Math.min(120, widget && widget.cavaFramerate !== undefined ? Math.round(Number(widget.cavaFramerate)) : 60))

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

    property var _rawWork: []
    property var _monoWork: []
    property var _smoothBuf: []
    property var _peaksBuf: []
    property double lastPaintMs: 0
    property bool _settledZero: true

    readonly property var previewVals: previewMode ? computePreviewValues() : []

    function ensureBuffers(n) {
        if (_rawWork.length !== n) {
            _rawWork = new Array(n).fill(0)
            _monoWork = new Array(n).fill(0)
            const ns = new Array(n)
            const np = new Array(n)
            for (let i = 0; i < n; i++) {
                ns[i] = i < _smoothBuf.length ? _smoothBuf[i] : 0
                np[i] = i < _peaksBuf.length ? _peaksBuf[i] : 0
            }
            _smoothBuf = ns
            _peaksBuf = np
        }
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

    readonly property var _rainbowCache: {
        const n = Math.max(1, root.barCount)
        const arr = new Array(n)
        for (let i = 0; i < n; i++) {
            arr[i] = Qt.hsla(((i / n) * 0.83) % 1.0, 0.92, 0.58, 1.0)
        }
        return arr
    }

    function barColor(fracY, i, n) {
        if (root.colorMode === "rainbow") {
            const c = root._rainbowCache
            return (i >= 0 && i < c.length) ? c[i] : c[0]
        }
        if (root.colorMode === "solid") return root.col1
        if (root.colorMode === "dual") return fracY > 0.52 ? root.col2 : root.col1
        if (fracY > 0.80) return Theme.red
        if (fracY > 0.54) return Theme.gold
        if (fracY > 0.28) return Theme.cyan
        return Theme.green
    }

    function activeVals() {
        if (root.previewMode) return root.previewVals
        root.ensureBuffers(root.barCount)
        return root._smoothBuf
    }

    function activePeaks() {
        if (root.previewMode) return root.previewVals
        root.ensureBuffers(root.barCount)
        return root._peaksBuf
    }

    function syncRenderers() {
        const vals = root.activeVals()
        const pks = root.activePeaks()
        const n = root.barCount

        if (radLoader.item) {
            const rep = radLoader.item.radRep
            for (let i = 0; i < n; i++) {
                const sp = rep.itemAt(i)
                if (!sp) continue
                const v = i < vals.length ? vals[i] : 0
                const pk = i < pks.length ? pks[i] : 0
                if (Math.abs(sp.v - v) > 0.002) sp.v = v
                if (Math.abs(sp.pk - pk) > 0.002) sp.pk = pk
            }
        } else if (waveLoader.item) {
            waveLoader.item.updateWave(vals)
        } else if (horLoader.item) {
            const rep = horLoader.item.horRep
            for (let i = 0; i < n; i++) {
                const r = rep.itemAt(i)
                if (!r) continue
                const v = i < vals.length ? vals[i] : 0
                if (Math.abs(r.v - v) > 0.002) r.v = v
            }
        } else if (barsLoader.item) {
            const bx = barsLoader.item
            const rep = bx.colRep
            const segs = bx.segs
            for (let i = 0; i < n; i++) {
                const col = rep.itemAt(i)
                if (!col) continue
                const v = i < vals.length ? vals[i] : 0
                const pk = i < pks.length ? pks[i] : 0
                const nextLit = Math.round(v * segs)
                if (col.litSegs !== nextLit) col.litSegs = nextLit
                const nextPkSeg = Math.min(segs - 1, Math.floor(pk * segs))
                if (col.peakSeg !== nextPkSeg) col.peakSeg = nextPkSeg
                const spk = pk > 0.05
                if (col.showPk !== spk) col.showPk = spk
            }
        }
    }

    function processFrame() {
        const src = Cava.rawValues || []
        const sLen = src.length
        const n = root.barCount
        root.ensureBuffers(n)
        const raw = root._rawWork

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

        if (root.monstercat && n > 2) {
            const m = root._monoWork
            for (let i = 0; i < n; i++) m[i] = raw[i]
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

        const smoothArr = root._smoothBuf
        const peaksArr = root._peaksBuf
        const s = root.smoothFactor
        const g = root.gravityStep
        let peakMax = 0
        for (let k = 0; k < n; k++) {
            const prevS = smoothArr[k]
            const tgt = raw[k]
            let cur = tgt >= prevS
                ? (prevS * (s * 0.45) + tgt * (1 - s * 0.45))
                : Math.max(tgt, prevS - Math.max(g * 0.55, (prevS - tgt) * (1 - s)))
            cur = Math.max(0, Math.min(1.0, cur))
            smoothArr[k] = cur

            const prevP = peaksArr[k]
            const pk = cur >= prevP ? cur : Math.max(0, prevP - g)
            peaksArr[k] = pk
            if (cur > peakMax) peakMax = cur
            if (pk > peakMax) peakMax = pk
        }
        root._settledZero = (peakMax < 0.004)
        root.syncRenderers()
    }

    onPreviewModeChanged: Qt.callLater(root.syncRenderers)
    onBarCountChanged: Qt.callLater(root.syncRenderers)
    onSegmentsChanged: Qt.callLater(root.syncRenderers)
    onMirrorYChanged: Qt.callLater(root.syncRenderers)
    onReverseBarsChanged: if (previewMode) Qt.callLater(root.syncRenderers)
    onMirrorXChanged: if (previewMode) Qt.callLater(root.syncRenderers)

    Timer {
        id: settleTimer
        interval: Math.max(16, Math.round(1000 / Math.max(10, root.targetFps)))
        repeat: true
        running: !Cava.hasSignal && !root._settledZero && root.visible && !root.previewMode
        onTriggered: root.processFrame()
    }

    Connections {
        target: Cava
        function onFrameCounterChanged() {
            if (!root.visible || root.previewMode) return
            if (!Cava.hasSignal && root._settledZero) return
            if (root.targetFps < Cava.engineFramerate) {
                const now = Date.now()
                const minInterval = 1000 / Math.max(10, root.targetFps)
                if (now - root.lastPaintMs < minInterval * 0.92) return
                root.lastPaintMs = now
            }
            root.processFrame()
        }
    }

    // ---- 1) SONIC RING EQ (360° RADIAL) ----
    Loader {
        id: radLoader
        anchors.fill: parent
        active: root.wType === "cava_radial"
        onLoaded: Qt.callLater(root.syncRenderers)
        sourceComponent: Item {
            id: radBox
            anchors.fill: parent
            property alias radRep: radRep
            readonly property real minSide: Math.min(width, height)
            readonly property real baseR: Math.min(minSide * 0.36, root.innerR * (minSide / Math.max(1, 260 * root.uiScale)))
            readonly property real maxLen: Math.max(6, minSide * 0.48 - baseR)
            readonly property real barW: Math.max(2, (2 * Math.PI * baseR / root.barCount) - root.barGap * 0.65)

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
                id: radRep
                model: root.barCount
                Item {
                    id: spoke
                    required property int index
                    property real v: root.previewMode && index < root.previewVals.length ? root.previewVals[index] : 0
                    property real pk: v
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

    // ---- 2) CYBER WAVE (smooth midpoint-interpolated GPU PathPolyline — zero CurveRenderer!) ----
    Loader {
        id: waveLoader
        anchors.fill: parent
        active: root.wType === "cava_wave"
        onLoaded: Qt.callLater(root.syncRenderers)
        sourceComponent: Item {
            id: waveBox
            anchors.fill: parent
            readonly property real baseLine: root.mirrorY ? height / 2 : height - 4
            readonly property real ampScale: root.mirrorY ? (height * 0.46) : (height * 0.88)

            property var _ptsTopA: []
            property var _ptsTopB: []
            property var _ptsBotA: []
            property var _ptsBotB: []
            property bool _flipBuf: false

            function buildWavePoints(vals, sign, buf) {
                const n = vals.length
                if (n < 2) { buf.length = 0; return buf }
                const w = Math.max(1, waveBox.width)
                const step = w / (n - 1)
                const bl = waveBox.baseLine
                const amp = waveBox.ampScale
                const needed = 2 + (n - 1) * 2 + 3
                buf.length = needed
                let k = 0
                buf[k++] = Qt.point(0, bl)
                let prevX = 0
                let prevY = bl - sign * amp * vals[0]
                buf[k++] = Qt.point(0, prevY)
                for (let i = 1; i < n; i++) {
                    const px = i * step
                    const py = bl - sign * amp * vals[i]
                    const mx = (prevX + px) * 0.5
                    const my = (prevY + py) * 0.5
                    const last = buf[k - 1]
                    buf[k++] = Qt.point(0.25 * last.x + 0.5 * prevX + 0.25 * mx, 0.25 * last.y + 0.5 * prevY + 0.25 * my)
                    buf[k++] = Qt.point(mx, my)
                    prevX = px
                    prevY = py
                }
                const lastY = bl - sign * amp * vals[n - 1]
                buf[k++] = Qt.point(w, lastY)
                buf[k++] = Qt.point(w, bl)
                buf[k++] = Qt.point(0, bl)
                return buf
            }

            function updateWave(vals) {
                waveBox._flipBuf = !waveBox._flipBuf
                const tBuf = waveBox._flipBuf ? waveBox._ptsTopA : waveBox._ptsTopB
                topPoly.path = buildWavePoints(vals, 1, tBuf)
                if (root.mirrorY) {
                    const bBuf = waveBox._flipBuf ? waveBox._ptsBotA : waveBox._ptsBotB
                    botPoly.path = buildWavePoints(vals, -1, bBuf)
                }
            }

            onWidthChanged: updateWave(root.activeVals())
            onHeightChanged: updateWave(root.activeVals())
            Component.onCompleted: updateWave(root.activeVals())

            Shape {
                anchors.fill: parent
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.colorMode === "solid" ? Theme.white : (root.colorMode === "rainbow" ? Theme.cyan : root.col2)
                    strokeWidth: Math.max(2, root.outW > 0 ? root.outW : 3 * root.uiScale)
                    joinStyle: ShapePath.RoundJoin
                    fillGradient: root.waveFill ? topGrad : null
                    PathPolyline { id: topPoly; path: [] }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.mirrorY ? (root.colorMode === "solid" ? Theme.white : (root.colorMode === "rainbow" ? Theme.cyan : root.col1)) : "transparent"
                    strokeWidth: root.mirrorY ? Math.max(2, root.outW > 0 ? root.outW : 3 * root.uiScale) : 0
                    joinStyle: ShapePath.RoundJoin
                    fillGradient: (root.mirrorY && root.waveFill) ? botGrad : null
                    PathPolyline { id: botPoly; path: [] }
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

    // ---- 3) HORIZON PULSE LINE ----
    Loader {
        id: horLoader
        anchors.fill: parent
        active: root.wType === "cava_horizon"
        onLoaded: Qt.callLater(root.syncRenderers)
        sourceComponent: Item {
            id: horBox
            anchors.fill: parent
            property alias horRep: horRep
            readonly property real barW: Math.max(2, (width - root.barGap * (root.barCount - 1)) / root.barCount)

            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right
                y: Math.round(horBox.height / 2 - 1)
                height: 2
                color: Qt.rgba(1, 1, 1, 0.28)
            }

            Repeater {
                id: horRep
                model: root.barCount
                Rectangle {
                    required property int index
                    property real v: root.previewMode && index < root.previewVals.length ? root.previewVals[index] : 0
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

    // ---- 4) BARS / MIRROR / MATRIX BLOCKS ----
    Loader {
        id: barsLoader
        anchors.fill: parent
        active: root.wType !== "cava_radial" && root.wType !== "cava_wave" && root.wType !== "cava_horizon"
        onLoaded: Qt.callLater(root.syncRenderers)
        sourceComponent: Item {
            id: barsBox
            anchors.fill: parent
            property alias colRep: barColRep
            readonly property int n: root.barCount
            readonly property real barW: Math.max(2, (width - root.barGap * (n - 1)) / n)
            readonly property int segs: root.mirrorY ? Math.max(3, Math.floor(root.segments / 2)) : root.segments
            readonly property real availH: root.mirrorY ? (height / 2 - 2) : height
            readonly property real segH: Math.max(1.5, (availH - root.segGap * (segs - 1)) / segs)
            readonly property bool isBlocks: root.wType === "cava_blocks"

            Repeater {
                id: barColRep
                model: barsBox.n
                Item {
                    id: col
                    required property int index
                    property int litSegs: root.previewMode && index < root.previewVals.length ? Math.round(root.previewVals[index] * barsBox.segs) : 0
                    property int peakSeg: Math.min(barsBox.segs - 1, Math.max(0, litSegs - 1))
                    property bool showPk: root.previewMode && litSegs > 0

                    x: index * (barsBox.barW + root.barGap)
                    y: 0
                    width: barsBox.barW
                    height: barsBox.height

                    Repeater {
                        model: barsBox.segs
                        Rectangle {
                            required property int index
                            readonly property real frac: (index + 1) / barsBox.segs
                            readonly property bool isLit: index < col.litSegs
                            readonly property color segCol: root.barColor(frac, col.index, barsBox.n)
                            visible: isLit || (barsBox.isBlocks && !root.previewMode)
                            x: 0
                            y: root.mirrorY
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

                    Repeater {
                        model: root.mirrorY ? barsBox.segs : 0
                        Rectangle {
                            required property int index
                            readonly property real frac: (index + 1) / barsBox.segs
                            readonly property bool isLit: index < col.litSegs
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

                    Rectangle {
                        visible: col.litSegs === 0 && !root.previewMode
                        x: 0
                        y: root.mirrorY ? (barsBox.height / 2 - 1) : (barsBox.height - 3)
                        width: col.width
                        height: 2
                        color: Qt.rgba(1, 1, 1, 0.22)
                    }

                    Rectangle {
                        visible: root.showPeaks && col.showPk
                        x: 0
                        y: root.mirrorY
                            ? (barsBox.height / 2 - (col.peakSeg + 1) * barsBox.segH - col.peakSeg * root.segGap)
                            : (barsBox.height - (col.peakSeg + 1) * barsBox.segH - col.peakSeg * root.segGap)
                        width: col.width
                        height: Math.max(2, barsBox.segH * 0.55)
                        color: Theme.white
                    }

                    Rectangle {
                        visible: root.mirrorY && root.showPeaks && col.showPk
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
