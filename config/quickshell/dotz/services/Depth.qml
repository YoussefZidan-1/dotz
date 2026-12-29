pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.theme
import "../utils/depthPresets.js" as Presets
import "../utils/widgetRegistry.js" as WidgetRegistry

// 3-layer Multi-Widget Depth Wallpaper state & persistence service.
//   Layer 1 (z: 0)  -> Background wallpaper image
//   Layer 2 (z: 10) -> Multiple independent draggable/customizable widgets
//   Layer 3 (z: 20) -> Transparent foreground subject cutout PNG
//
// Persists `widgets[]`, `customPresets[]`, and wallpaper settings in
// ~/.local/share/dotz/depth.json and auto-extracts wallpaper accent colors.
Singleton {
    id: root

    property bool loaded: false
    property bool enabled: false
    property string wallpaperPath: ""
    property string fgPath: ""
    property bool generating: false
    property string lastError: ""
    property string model: Config.depthModel
    property string _pendingFgPath: ""
    property bool cavaEngineLoaded: false
    property bool _queuedCutout: false
    property bool _queuedCutoutForce: false
    property bool _queuedPalette: false
    readonly property string defaultWallpaper: Qt.resolvedUrl("../wallpapers/Sonic2.png").toString().replace(/^file:\/\//, "")

    // Multi-widget array & user-saved custom widget presets
    property var widgets: []
    property int widgetsVersion: 0
    property var customPresets: []
    property int presetsVersion: 0
    // Extracted dominant/accent hex colors, multiple optimal dynamic spots & smart style suggestions
    property var palette: ["#FFFFFF", "#F8E000", "#28D8FF", "#D81800", "#00A838", "#0028D8"]
    property var bestSpot: ({ x: 0.50, y: 0.22, scale: 1.0, overlap: 0, label: "TOP" })
    property var spots: []
    property int spotCycleIdx: 0
    property string analysisText: ""
    property var suggestions: []
    property int suggestionsVersion: 0

    // Edit Mode / UI panel state
    property bool editMode: false
    property string editScreenName: ""
    property bool widgetMenuOpen: false
    property string selectedWidgetId: ""
    property bool inspectorOpen: false
    property var _editBackup: null
    property var originalAspects: ({})   // widgetId -> true original W/H ratio!

    // Undo / Redo history stack for Edit Mode (Ctrl+Z / Ctrl+Shift+Z / Ctrl+Y)
    property var _undoStack: []
    property var _redoStack: []
    property int historyVersion: 0
    property bool _applyingHistory: false
    property string _pendingUndoSnap: ""
    readonly property bool canUndo: { const _hv = root.historyVersion; return root._undoStack.length > 0 }
    readonly property bool canRedo: { const _hv = root.historyVersion; return root._redoStack.length > 0 }

    Timer {
        id: undoCoalesceTimer
        interval: 260
        onTriggered: {
            if (root._pendingUndoSnap.length > 0) {
                root._commitUndoSnapshot(root._pendingUndoSnap)
                root._pendingUndoSnap = ""
            }
        }
    }

    function _snapshotWidgets() {
        return JSON.stringify(root.widgets || [])
    }

    function _commitUndoSnapshot(snap) {
        if (!snap || root._applyingHistory) return
        const cur = root._snapshotWidgets()
        if (snap === cur) return
        const st = root._undoStack.slice()
        if (st.length > 0 && st[st.length - 1] === snap) return
        st.push(snap)
        if (st.length > 50) st.shift()
        root._undoStack = st
        root._redoStack = []
        root.historyVersion++
    }

    function recordUndo(coalesce) {
        if (root._applyingHistory || !root.editMode) return
        if (coalesce) {
            if (!undoCoalesceTimer.running) root._pendingUndoSnap = root._snapshotWidgets()
            undoCoalesceTimer.restart()
        } else {
            const snap = root._snapshotWidgets()
            if (undoCoalesceTimer.running) {
                undoCoalesceTimer.stop()
                if (root._pendingUndoSnap.length > 0) {
                    root._commitUndoSnapshot(root._pendingUndoSnap)
                    root._pendingUndoSnap = ""
                }
            }
            root._commitUndoSnapshot(snap)
        }
    }

    function flushPendingUndo() {
        if (undoCoalesceTimer.running) {
            undoCoalesceTimer.stop()
            if (root._pendingUndoSnap.length > 0) {
                root._commitUndoSnapshot(root._pendingUndoSnap)
                root._pendingUndoSnap = ""
            }
        }
    }

    function undo() {
        if (!root.editMode) return
        root.flushPendingUndo()
        if (root._undoStack.length === 0) return
        const cur = root._snapshotWidgets()
        const u = root._undoStack.slice()
        const prev = u.pop()
        const r = root._redoStack.slice()
        r.push(cur)
        root._undoStack = u
        root._redoStack = r
        root._applyingHistory = true
        try {
            const arr = JSON.parse(prev)
            if (Array.isArray(arr)) {
                root.widgets = arr
                root.widgetsVersion++
                if (arr.length > 0 && !root.widgetById(root.selectedWidgetId)) {
                    root.selectedWidgetId = arr[0].id
                }
            }
        } catch (e) {}
        root._applyingHistory = false
        root.historyVersion++
    }

    function redo() {
        if (!root.editMode) return
        root.flushPendingUndo()
        if (root._redoStack.length === 0) return
        const cur = root._snapshotWidgets()
        const r = root._redoStack.slice()
        const next = r.pop()
        const u = root._undoStack.slice()
        u.push(cur)
        root._undoStack = u
        root._redoStack = r
        root._applyingHistory = true
        try {
            const arr = JSON.parse(next)
            if (Array.isArray(arr)) {
                root.widgets = arr
                root.widgetsVersion++
                if (arr.length > 0 && !root.widgetById(root.selectedWidgetId)) {
                    root.selectedWidgetId = arr[0].id
                }
            }
        } catch (e) {}
        root._applyingHistory = false
        root.historyVersion++
    }

    // Legacy mirror properties (kept in sync with primary widget for IPC/Settings)
    readonly property var primaryWidget: {
        const _v = root.widgetsVersion
        const arr = root.widgets
        if (arr && arr.length > 0) return arr[0]
        return Presets.defaultWidget({})
    }
    readonly property bool showClock: primaryWidget.enabled
    readonly property bool showDate: primaryWidget.showDate
    readonly property string clockStyle: primaryWidget.type
    readonly property real clockX: primaryWidget.x
    readonly property real clockY: primaryWidget.y
    readonly property real clockScale: primaryWidget.scale
    readonly property real clockOpacity: primaryWidget.opacity
    readonly property bool needsCava: {
        const _v = root.widgetsVersion
        if (!root.enabled) return false
        const arr = root.widgets || []
        for (let i = 0; i < arr.length; i++) {
            if (Presets.widgetNeedsCava(arr[i])) return true
        }
        return false
    }

    readonly property string storeDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/dotz"
    readonly property string storePath: storeDir + "/depth.json"
    readonly property string genScript: Qt.resolvedUrl("../scripts/gen-depth-mask.py").toString().replace(/^file:\/\//, "")
    readonly property string palBin: Qt.resolvedUrl("../scripts/extract-palette/dotz-palette").toString().replace(/^file:\/\//, "")
    readonly property string palScript: Qt.resolvedUrl("../scripts/extract-palette.py").toString().replace(/^file:\/\//, "")
    property bool _palFallback: false

    FileView {
        id: storeFile
        path: root.storePath
        blockLoading: true
        printErrors: false
        onLoaded: root.loadFromDisk()
        onLoadFailed: {
            root.loaded = true
            root.cavaEngineLoaded = true
            root.widgets = [Presets.defaultWidget(Presets.BUILTIN_PRESETS[0])]
            root.widgetsVersion++
            Quickshell.execDetached(["mkdir", "-p", root.storeDir])
        }
    }

    onEnabledChanged: {
        if (!enabled) {
            root._undoStack = []
            root._redoStack = []
            root._editBackup = null
            root.spots = []
            root.suggestions = []
            root.analysisText = ""
            root.palette = []
        } else if (root.wallpaperPath.length > 0 && root.palette.length === 0) {
            root.extractPalette()
        }
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.storeDir])
        if (!root.loaded) root.loadFromDisk()
        if (root.enabled && root.wallpaperPath.length > 0) root.extractPalette()
    }

    Connections {
        target: Cava
        enabled: root.enabled
        function onEngineFramerateChanged() { if (root.cavaEngineLoaded && !root.editMode) root.persist() }
        function onEngineSensitivityChanged() { if (root.cavaEngineLoaded && !root.editMode) root.persist() }
        function onEngineIntegralChanged() { if (root.cavaEngineLoaded && !root.editMode) root.persist() }
        function onEngineGravityChanged() { if (root.cavaEngineLoaded && !root.editMode) root.persist() }
        function onEngineNoiseReductionChanged() { if (root.cavaEngineLoaded && !root.editMode) root.persist() }
        function onEngineSourceChanged() { if (root.cavaEngineLoaded && !root.editMode) root.persist() }
        function onEngineChannelsChanged() { if (root.cavaEngineLoaded && !root.editMode) root.persist() }
        function onEngineAutosensChanged() { if (root.cavaEngineLoaded && !root.editMode) root.persist() }
    }

    function loadFromDisk() {
        if (root.loaded) return
        root.loaded = true
        const raw = storeFile.text()
        if (!raw || raw.trim().length === 0) {
            root.cavaEngineLoaded = true
            root.widgets = [Presets.defaultWidget(Presets.BUILTIN_PRESETS[0])]
            root.widgetsVersion++
            return
        }
        try {
            const d = JSON.parse(raw)
            if (d.enabled !== undefined) root.enabled = !!d.enabled
            if (d.wallpaperPath) root.wallpaperPath = String(d.wallpaperPath)
            if (d.fgPath) root.fgPath = String(d.fgPath)
            if (d.model) root.model = String(d.model)

            if (Array.isArray(d.widgets) && d.widgets.length > 0) {
                root.widgets = d.widgets.map(w => Presets.cloneWidget(w, {}))
            } else {
                // Smooth migration from legacy single-clock depth.json
                root.widgets = [Presets.defaultWidget({
                    id: "w_primary",
                    name: "Clock Full",
                    type: (d.clockStyle === "time" || d.clockStyle === "hour") ? d.clockStyle : "full",
                    enabled: d.showClock !== undefined ? !!d.showClock : true,
                    showDate: d.showDate !== undefined ? !!d.showDate : true,
                    x: typeof d.clockX === "number" ? d.clockX : 0.50,
                    y: typeof d.clockY === "number" ? d.clockY : 0.23,
                    scale: typeof d.clockScale === "number" ? d.clockScale : 1.0,
                    opacity: typeof d.clockOpacity === "number" ? d.clockOpacity : 0.96
                })]
            }
            root.widgetsVersion++

            if (Array.isArray(d.customPresets)) {
                root.customPresets = d.customPresets.map(p => Presets.cloneWidget(p, {}))
                root.presetsVersion++
            }
            if (Array.isArray(d.palette) && d.palette.length > 0) {
                root.palette = d.palette
            }
            if (d.cavaEngine && typeof d.cavaEngine === "object") {
                const ce = d.cavaEngine
                if (ce.framerate !== undefined) Cava.engineFramerate = Math.max(15, Math.min(120, Math.round(Number(ce.framerate))))
                if (ce.sensitivity !== undefined) Cava.engineSensitivity = Math.max(10, Math.min(500, Math.round(Number(ce.sensitivity))))
                if (ce.integral !== undefined) Cava.engineIntegral = Math.max(0, Math.min(99, Math.round(Number(ce.integral))))
                if (ce.gravity !== undefined) Cava.engineGravity = Math.max(20, Math.min(400, Math.round(Number(ce.gravity))))
                if (ce.noiseReduction !== undefined) Cava.engineNoiseReduction = Math.max(0, Math.min(100, Math.round(Number(ce.noiseReduction))))
                if (ce.source !== undefined) Cava.engineSource = String(ce.source || "auto").trim() || "auto"
                if (ce.channels !== undefined) Cava.engineChannels = ce.channels === "mono" ? "mono" : "stereo"
                if (ce.autosens !== undefined) Cava.engineAutosens = !!ce.autosens
            }
            root.cavaEngineLoaded = true
        } catch (e) {
            console.warn("dotz: could not parse depth.json:", e)
            root.cavaEngineLoaded = true
            root.widgets = [Presets.defaultWidget(Presets.BUILTIN_PRESETS[0])]
            root.widgetsVersion++
        }
    }

    property bool _persistDirty: false

    Timer {
        id: persistTimer
        interval: 250
        onTriggered: root._flushPersist()
    }

    Component.onDestruction: {
        if (root._persistDirty) root._flushPersist()
    }

    function persist() {
        root._persistDirty = true
        persistTimer.restart()
    }

    function _flushPersist() {
        root._persistDirty = false
        persistTimer.stop()
        const payload = JSON.stringify({
            enabled: root.enabled,
            wallpaperPath: root.wallpaperPath,
            fgPath: root.fgPath,
            model: root.model,
            palette: root.palette,
            widgets: root.widgets.map(w => WidgetRegistry.diffFromDefaults(w)),
            customPresets: root.customPresets.map(p => WidgetRegistry.diffFromDefaults(p)),
            cavaEngine: {
                framerate: Cava.engineFramerate,
                sensitivity: Cava.engineSensitivity,
                integral: Cava.engineIntegral,
                gravity: Cava.engineGravity,
                noiseReduction: Cava.engineNoiseReduction,
                source: Cava.engineSource,
                channels: Cava.engineChannels,
                autosens: Cava.engineAutosens
            }
        })
        try {
            storeFile.setText(payload)
        } catch (e) {
            console.warn("dotz: failed saving depth.json:", e)
        }
    }

    // ---- Wallpaper accent palette, optimal placement & smart suggestions (< 0.1s) ----
    Process {
        id: palProc
        onExited: (code) => {
            if (code === 127 && !root._palFallback) {
                root._palFallback = true
                root.extractPalette()
                return
            }
            if (root._queuedPalette) {
                root._queuedPalette = false
                Qt.callLater(() => root.extractPalette())
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const parsed = JSON.parse(raw)
                    if (Array.isArray(parsed)) {
                        if (parsed.length > 0) root.palette = parsed
                    } else if (parsed && typeof parsed === "object") {
                        if (Array.isArray(parsed.palette) && parsed.palette.length > 0) root.palette = parsed.palette
                        if (parsed.bestSpot) root.bestSpot = parsed.bestSpot
                        if (Array.isArray(parsed.spots) && parsed.spots.length > 0) {
                            root.spots = parsed.spots
                            root.spotCycleIdx = 0
                        }
                        if (parsed.analysis) root.analysisText = String(parsed.analysis)
                        if (Array.isArray(parsed.suggestions)) {
                            root.suggestions = parsed.suggestions
                            root.suggestionsVersion++
                        }
                    }
                    root.persist()
                } catch (e) {}
            }
        }
    }

    function extractPalette() {
        if (!root.wallpaperPath) return
        if (!root.enabled && !root.editMode && !ShellState.wallpaperPickerOpen) return
        if (palProc.running) { root._queuedPalette = true; return }
        const cmd = root._palFallback
            ? ["python3", root.palScript, root.wallpaperPath]
            : [root.palBin, root.wallpaperPath]
        if (root.fgPath && root.fgPath.length > 0) cmd.push(root.fgPath)
        palProc.command = cmd
        palProc.running = true
    }

    function applySuggestion(sug) {
        const w = root.selectedWidget()
        if (!w || !sug) return
        const patch = ({})
        const keys = Object.keys(sug)
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i]
            if (k !== "id" && k !== "name" && k !== "desc") patch[k] = sug[k]
        }
        root.updateWidget(w.id, patch)
        Notifs.notifySystem("DEPTH", "APPLIED " + (sug.name || "PRESET"), "Placed & styled for this wallpaper.", 1)
    }

    function autoPlaceSelected() {
        const w = root.selectedWidget()
        if (!w) return
        const pool = (Array.isArray(root.spots) && root.spots.length > 0) ? root.spots : [root.bestSpot]
        const sp = pool[root.spotCycleIdx % pool.length] || { x: 0.50, y: 0.22, scale: 1.0, label: "TOP" }
        root.spotCycleIdx = (root.spotCycleIdx + 1) % Math.max(1, pool.length)
        root.updateWidget(w.id, {
            x: Presets.clamp(sp.x, 0.10, 0.90),
            y: Presets.clamp(sp.y, 0.08, 0.88),
            scale: Presets.clamp(sp.scale || 1.0, 0.45, 2.2)
        })
        Notifs.notifySystem("DEPTH", "AUTO PLACED: " + (sp.label || "BEST"), "Click AUTO again to try the next smart spot.", 1)
    }

    // ---- Wallpaper auto-detect & foreground cutout generation ----
    Process {
        id: detectProc
        command: [
            "sh", "-c",
            "p=''; " +
            "if command -v awww >/dev/null 2>&1; then p=$(awww query 2>/dev/null | sed -n 's/.*image: //p' | head -n1); fi; " +
            "if [ -z \"$p\" ] && command -v swww >/dev/null 2>&1; then p=$(swww query 2>/dev/null | sed -n 's/.*image: //p' | head -n1); fi; " +
            "if [ -z \"$p\" ] && [ -f \"$1\" ]; then p=\"$1\"; fi; " +
            "if [ -z \"$p\" ] && command -v hyprctl >/dev/null 2>&1; then p=$(hyprctl hyprpaper listloaded 2>/dev/null | head -n1); fi; " +
            "printf '%s' \"$p\"",
            "sh",
            root.defaultWallpaper
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = (this.text || "").trim()
                if (found.length > 0) root.setWallpaper(found, true)
                else Notifs.notifySystem("DEPTH", "NO WALLPAPER FOUND", "Run: ipc call dotz setDepthWallpaper /path/to/img", 1)
            }
        }
    }

    Process {
        id: genProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.generating = false
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const res = JSON.parse(raw.split("\n").pop())
                    if (res.ok && res.fgPath) {
                        root.fgPath = String(res.fgPath)
                        root.lastError = ""
                        root.persist()
                        root.extractPalette()
                        if (res.source === "rembg" || res.source === "auto-edge") {
                            Notifs.notifySystem("DEPTH", "CUTOUT READY", "Generated via " + (res.model || res.source) + ".", 1)
                        } else if (res.source === "sidecar") {
                            Notifs.notifySystem("DEPTH", "SIDECAR LOADED", "Using custom foreground cutout PNG.", 1)
                        }
                    } else {
                        root.fgPath = ""
                        root.lastError = String(res.hint || res.error || "Cutout failed")
                        root.persist()
                        Notifs.notifySystem("DEPTH", res.error === "rembg_missing" ? "REMBG NOT INSTALLED" : "CUTOUT FAILED", root.lastError, 2)
                    }
                } catch (e) {
                    root.lastError = String(e)
                }
            }
        }
        onExited: (code) => {
            root.generating = false
            if (root._queuedCutout) {
                const force = root._queuedCutoutForce
                root._queuedCutout = false
                root._queuedCutoutForce = false
                Qt.callLater(() => root.generateForeground(force))
            }
        }
    }

    function generateForeground(force) {
        if (!root.wallpaperPath) return
        if (genProc.running) {
            root._queuedCutout = true
            root._queuedCutoutForce = !!force
            return
        }
        const sc = Quickshell.screens[0]
        const dpr = (sc && sc.devicePixelRatio > 0) ? sc.devicePixelRatio : 1
        const mw = sc ? Math.max(1280, Math.round(sc.width * dpr)) : 1920
        const mh = sc ? Math.max(720, Math.round(sc.height * dpr)) : 1080
        root.generating = true
        root.lastError = ""
        Notifs.notifySystem("DEPTH", "GENERATING CUTOUT", "Processing foreground layer (" + root.model + ")...", 1)
        const cmd = ["python3", root.genScript, root.wallpaperPath, "--model", root.model, "--max-w", String(mw), "--max-h", String(mh)]
        if (force) cmd.push("--force")
        genProc.command = cmd
        genProc.running = true
    }

    // ---- Widget CRUD (supports multiple active widgets simultaneously!) ----
    function widgetById(id) {
        for (let i = 0; i < root.widgets.length; i++) {
            if (root.widgets[i].id === id) return root.widgets[i]
        }
        return null
    }

    function selectedWidget() {
        return root.widgetById(root.selectedWidgetId) || (root.widgets.length > 0 ? root.widgets[0] : null)
    }

    function updateWidget(id, patch) {
        const next = root.widgets.slice()
        for (let i = 0; i < next.length; i++) {
            if (next[i].id === id) {
                root.recordUndo(true)
                next[i] = Presets.cloneWidget(next[i], patch)
                root.widgets = next
                root.widgetsVersion++
                if (!root.editMode) root.persist()
                return next[i]
            }
        }
        return null
    }

    function addWidgetFromPreset(preset) {
        root.recordUndo(false)
        const pool = (Array.isArray(root.spots) && root.spots.length > 0) ? root.spots : [root.bestSpot]
        const activeCount = root.widgets.filter(it => it.enabled).length
        const smartSpot = pool[activeCount % pool.length] || { x: 0.50, y: 0.22, scale: 1.0 }
        const w = Presets.cloneWidget(preset, {
            id: "w_" + Date.now() + "_" + Math.floor(Math.random() * 10000),
            enabled: true,
            x: Presets.clamp(smartSpot.x, 0.10, 0.90),
            y: Presets.clamp(smartSpot.y, 0.08, 0.88)
        })
        const next = root.widgets.slice()
        next.push(w)
        root.widgets = next
        root.widgetsVersion++
        root.selectedWidgetId = w.id
        if (!root.editMode) root.persist()
        return w
    }

    function toggleWidgetEnabled(id) {
        const w = root.widgetById(id)
        if (!w) return
        root.recordUndo(false)
        root.updateWidget(id, { enabled: !w.enabled })
    }

    function recordOriginalAspect(id, aspect) {
        if (!id || !(aspect > 0.05)) return
        root.originalAspects[id] = aspect
    }

    function originalAspectFor(w) {
        if (!w) return 2.0
        const t = String(w.type || "")
        if (WidgetRegistry.hasCapability(t, "directResize")) {
            const defSz = WidgetRegistry.defaultSizeFor(t)
            const bw = Number(w.vizWidth) > 0 ? Number(w.vizWidth) : defSz.width
            const bh = Number(w.vizHeight) > 0 ? Number(w.vizHeight) : defSz.height
            return Math.max(0.05, bw / Math.max(1, bh))
        }
        const saved = Number(root.originalAspects[w.id])
        if (saved > 0.05) return saved
        return 2.0
    }

    // Lock or unlock proportions: turning lock ON immediately snaps the widget
    // back to its TRUE ORIGINAL natural aspect ratio (keeping current width)!
    function setWidgetLockAspect(id, lock, fallbackW) {
        const w = root.widgetById(id)
        if (!w) return
        if (lock) {
            const orig = root.originalAspectFor(w)
            const curW = Number(w.customWidth) > 0 ? Number(w.customWidth) : (Number(fallbackW) > 0 ? Number(fallbackW) : 0)
            if (curW > 0) {
                root.updateWidget(id, {
                    lockAspect: true,
                    customWidth: Math.round(curW),
                    customHeight: Math.max(24, Math.round(curW / orig))
                })
                return
            }
        }
        root.updateWidget(id, { lockAspect: !!lock })
    }

    function removeWidget(id) {
        root.recordUndo(false)
        const next = root.widgets.filter(w => w.id !== id)
        root.widgets = next
        root.widgetsVersion++
        if (root.selectedWidgetId === id) {
            root.selectedWidgetId = next.length > 0 ? next[0].id : ""
            if (!root.selectedWidgetId) root.inspectorOpen = false
        }
        if (!root.editMode) root.persist()
    }

    function saveWidgetAsPreset(id, newName) {
        const w = root.widgetById(id)
        if (!w) return null
        const label = String(newName || w.name || "Custom Clock").trim() || "Custom Clock"
        const preset = Presets.cloneWidget(w, {
            id: "cp_" + Date.now() + "_" + Math.floor(Math.random() * 10000),
            name: label
        })
        const nextP = root.customPresets.slice()
        nextP.push(preset)
        root.customPresets = nextP
        root.presetsVersion++
        root.persist()
        Notifs.notifySystem("DEPTH", "WIDGET SAVED", "Saved preset '" + label + "'.", 1)
        return preset
    }

    function deleteCustomPreset(id) {
        root.customPresets = root.customPresets.filter(p => p.id !== id)
        root.presetsVersion++
        root.persist()
    }

    function openInspector(id) {
        if (id) root.selectedWidgetId = id
        else if (!root.selectedWidgetId && root.widgets.length > 0) root.selectedWidgetId = root.widgets[0].id
        if (!root.selectedWidgetId) return
        root.widgetMenuOpen = false
        root.inspectorOpen = true
    }

    function closeInspector() {
        root.inspectorOpen = false
    }

    // ---- Edit Mode lifecycle ----
    function enterEditMode() {
        if (root.editMode) return
        root._editBackup = JSON.stringify({
            widgets: root.widgets,
            customPresets: root.customPresets,
            originalAspects: root.originalAspects,
            cavaEngine: {
                framerate: Cava.engineFramerate,
                sensitivity: Cava.engineSensitivity,
                integral: Cava.engineIntegral,
                gravity: Cava.engineGravity,
                noiseReduction: Cava.engineNoiseReduction,
                source: Cava.engineSource,
                channels: Cava.engineChannels,
                autosens: Cava.engineAutosens
            }
        })
        if (!root.selectedWidgetId && root.widgets.length > 0) {
            root.selectedWidgetId = root.widgets[0].id
        }
        root._undoStack = []
        root._redoStack = []
        root._pendingUndoSnap = ""
        undoCoalesceTimer.stop()
        root.historyVersion++
        root.extractPalette()
        root.editMode = true
    }

    function applyEdit() {
        undoCoalesceTimer.stop()
        root._undoStack = []
        root._redoStack = []
        root._pendingUndoSnap = ""
        root._editBackup = null
        root.widgetMenuOpen = false
        root.inspectorOpen = false
        root.editMode = false
        root.persist()
        Notifs.notifySystem("DEPTH", "LAYOUT SAVED", "All widget styles & positions applied.", 1)
    }

    function cancelEdit() {
        undoCoalesceTimer.stop()
        root._undoStack = []
        root._redoStack = []
        root._pendingUndoSnap = ""
        if (root._editBackup) {
            try {
                const snap = JSON.parse(root._editBackup)
                if (Array.isArray(snap.widgets)) {
                    root.widgets = snap.widgets
                    root.widgetsVersion++
                }
                if (Array.isArray(snap.customPresets)) {
                    root.customPresets = snap.customPresets
                    root.presetsVersion++
                }
                if (snap.originalAspects && typeof snap.originalAspects === "object") {
                    root.originalAspects = snap.originalAspects
                }
                if (snap.cavaEngine && typeof snap.cavaEngine === "object") {
                    const ce = snap.cavaEngine
                    Cava.engineFramerate = ce.framerate
                    Cava.engineSensitivity = ce.sensitivity
                    Cava.engineIntegral = ce.integral
                    Cava.engineGravity = ce.gravity
                    Cava.engineNoiseReduction = ce.noiseReduction
                    Cava.engineSource = ce.source
                    Cava.engineChannels = ce.channels
                    Cava.engineAutosens = !!ce.autosens
                }
            } catch (e) {}
        }
        root._editBackup = null
        root.widgetMenuOpen = false
        root.inspectorOpen = false
        root.editMode = false
    }

    function resetClock() {
        const w = root.selectedWidget()
        if (w) {
            root.updateWidget(w.id, { x: 0.50, y: 0.23, scale: 1.0, customWidth: 0, customHeight: 0, opacity: 0.96 })
        } else {
            root.addWidgetFromPreset(Presets.BUILTIN_PRESETS[0])
        }
    }

    // ---- Legacy single-widget setters (keep SettingsWindow & IPC 100% compatible!) ----
    function setClockStyle(style) {
        const p = Presets.BUILTIN_PRESETS.find(it => it.type === style) || Presets.BUILTIN_PRESETS[0]
        const w = root.selectedWidget()
        if (w) root.updateWidget(w.id, { type: p.type, fontSlot: p.fontSlot, showDate: p.showDate, enabled: true })
        else root.addWidgetFromPreset(p)
    }
    function toggleClock() {
        const w = root.selectedWidget()
        if (w) root.updateWidget(w.id, { enabled: !w.enabled })
    }
    function toggleDate() {
        const w = root.selectedWidget()
        if (w) root.updateWidget(w.id, { showDate: !w.showDate })
    }
    function setClockPosXY(xFrac, yFrac) {
        const w = root.selectedWidget()
        if (!w) return
        root.updateWidget(w.id, {
            x: Presets.clamp(xFrac, -0.5, 1.5),
            y: Presets.clamp(yFrac, -0.5, 1.5)
        })
    }
    function setClockPos(yFrac) {
        const w = root.selectedWidget()
        if (w) root.updateWidget(w.id, { y: Presets.clamp(yFrac, -0.5, 1.5) })
    }
    function setClockScale(s) {
        const w = root.selectedWidget()
        if (!w) return
        // Unlimited resize (just prevent zero/negative inversion)
        const nextScale = Math.max(0.05, Number(s) || 1.0)
        root.updateWidget(w.id, { scale: nextScale, customWidth: 0, customHeight: 0 })
    }
    function setClockOpacity(op) {
        const w = root.selectedWidget()
        if (w) root.updateWidget(w.id, { opacity: Presets.clamp(op, 0.1, 1.0) })
    }

    function toggle() {
        root.enabled = !root.enabled
        root.persist()
        if (root.enabled && !root.wallpaperPath) {
            if (!detectProc.running) detectProc.running = true
        } else if (root.enabled && root.wallpaperPath && !root.fgPath) {
            root.generateForeground(false)
        }
    }

    function setWallpaper(path, autoCutout) {
        const clean = String(path || "").trim().replace(/^file:\/\//, "")
        if (!clean) return
        const useDepth = (autoCutout !== false)
        const changed = (clean !== root.wallpaperPath)
        root.wallpaperPath = clean
        root.enabled = useDepth
        if (!useDepth || changed) root.fgPath = ""
        root.persist()
        if (useDepth) {
            root.extractPalette()
            root.generateForeground(false)
        }
    }

    function setLayers(bgPath, fgPngPath) {
        root.wallpaperPath = String(bgPath || "").trim().replace(/^file:\/\//, "")
        root.fgPath = String(fgPngPath || "").trim().replace(/^file:\/\//, "")
        root.enabled = root.wallpaperPath.length > 0
        root.lastError = ""
        root.persist()
        root.extractPalette()
    }

    function setModel(m) {
        const clean = String(m || "").trim()
        if (!clean) return
        root.model = clean
        root.persist()
    }
}
