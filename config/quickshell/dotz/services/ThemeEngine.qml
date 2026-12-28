pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.services

// Native C11 system-wide theme & cursor engine controller (`dotz-theme`).
// Zero UI freeze: runs asynchronously with a short debounce when tweaking
// accent/cursor/icon/font/radius/gaps, and syncs Hyprland, GTK2/3/4, Qt5/6,
// Kvantum, XWayland/Cursors, Terminals, Browsers, Electron, Zed, btop/Starship,
// and Flatpak from one single source of truth!
Singleton {
    id: root

    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/dotz"
    readonly property string settingsPath: configDir + "/theme-engine.json"
    readonly property string engineDir: Qt.resolvedUrl("../scripts/theme-engine/").toString().replace(/^file:\/\//, "")
    readonly property string binPath: engineDir + "dotz-theme"

    property bool loaded: false
    property bool applying: false
    property bool building: false
    property string lastStatus: "READY"
    property real lastApplyMs: 0
    property int lastTargets: 0
    property string lastAccent: ""
    property real lastContrast: 0
    property string lastTermBg: "#10162B"
    property string lastTermFg: "#E8EEF8"
    property var lastAnsi: [
        "#232E54","#F05664","#45D47C","#F0CF52","#5C8FFF","#C792EA","#48CBF2","#C8D4EE",
        "#4E6091","#FF7A85","#6AE69A","#FFE169","#82AAFF","#DCB2FF","#7AE0FF","#F4F7FC"
    ]
    property string lastThemeName: ""
    property string lastKind: "dark"

    // Persisted engine settings (~/.config/dotz/theme-engine.json)
    property bool enabled: false
    property string accentOverride: ""
    property string cursorTheme: "Adwaita"
    property int cursorSize: 24
    property string iconTheme: "Adwaita"
    property string gtkTheme: "Adwaita"
    property string uiFont: "sans-serif"
    property string monoFont: "monospace"
    property int fontSize: 10

    property int rounding: 0
    property int borderSize: 3
    property int gapsIn: 5
    property int gapsOut: 10
    property bool blurEnabled: true
    property int blurPasses: 4
    property int blurSize: 5
    property bool shadowEnabled: true
    property bool reloadHypr: true

    property bool syncHyprland: true
    property bool syncGtk: true
    property bool syncQt: true
    property bool syncKvantum: true
    property bool syncTerminals: true
    property bool syncBrowsers: false
    property bool syncElectron: true
    property bool syncCursors: true
    property bool syncShellTools: true
    property bool syncZed: true
    property bool syncFlatpak: false
    property bool syncKde: true
    property bool syncEditors: true
    property bool keepTerminalsDark: false
    property int terminalOpacity: 100

    // Day / Night auto-scheduler
    property bool autoSchedule: false
    property int dayStartHour: 7
    property int nightStartHour: 19
    property string dayTheme: "catppuccin-latte"
    property string nightTheme: "mania-enhanced"

    // Smart Moods (per-wallpaper theme pairing) + Live Media Accent Sync
    property var wallpaperMoods: ({})
    property bool mediaAccentSync: false
    property string _savedAccentBeforeMedia: ""
    property string _lastArtPath: ""

    // Live discovered system assets & health diagnostics
    property var cursors: []
    property var cursorPreviews: ({})
    property var cursorStrip: ({})
    property var icons: []
    property var iconPreviews: ({})
    property var gtkThemes: []
    property var doctor: ({})
    property bool extracting: false
    property double _ignoreSelfWriteUntil: 0

    FileView {
        id: cfgFile
        path: root.settingsPath
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: root.loadFromDisk()
        onFileChanged: {
            if (Date.now() < root._ignoreSelfWriteUntil) return
            reload()
        }
        onLoadFailed: {
            root.loaded = true
            Quickshell.execDetached(["mkdir", "-p", root.configDir])
        }
    }

    function loadFromDisk() {
        const raw = cfgFile.text()
        if (!raw || raw.trim().length === 0) {
            root.loaded = true
            return
        }
        try {
            const d = JSON.parse(raw)
            const setB = (k, def) => (typeof d[k] === "boolean") ? d[k] : def
            const setI = (k, def) => (d[k] !== undefined && !isNaN(Number(d[k]))) ? Math.round(Number(d[k])) : def
            root.enabled = setB("enabled", false)
            if (d.accentOverride !== undefined) root.accentOverride = String(d.accentOverride || "")
            if (d.cursorTheme) root.cursorTheme = String(d.cursorTheme)
            root.cursorSize = Math.max(12, Math.min(96, setI("cursorSize", 24)))
            if (d.iconTheme) root.iconTheme = String(d.iconTheme)
            if (d.gtkTheme) root.gtkTheme = String(d.gtkTheme)
            if (d.uiFont) root.uiFont = String(d.uiFont)
            if (d.monoFont) root.monoFont = String(d.monoFont)
            root.fontSize = Math.max(7, Math.min(24, setI("fontSize", 10)))
            root.rounding = Math.max(0, Math.min(32, setI("rounding", 0)))
            root.borderSize = Math.max(0, Math.min(12, setI("borderSize", 3)))
            root.gapsIn = Math.max(0, Math.min(40, setI("gapsIn", 5)))
            root.gapsOut = Math.max(0, Math.min(60, setI("gapsOut", 10)))
            root.blurEnabled = setB("blurEnabled", true)
            root.blurPasses = Math.max(1, Math.min(6, setI("blurPasses", 4)))
            root.blurSize = Math.max(1, Math.min(16, setI("blurSize", 5)))
            root.shadowEnabled = setB("shadowEnabled", true)
            root.reloadHypr = setB("reloadHypr", true)
            root.syncHyprland = setB("syncHyprland", true)
            root.syncGtk = setB("syncGtk", true)
            root.syncQt = setB("syncQt", true)
            root.syncKvantum = setB("syncKvantum", true)
            root.syncTerminals = setB("syncTerminals", true)
            root.syncBrowsers = setB("syncBrowsers", false)
            root.syncElectron = setB("syncElectron", true)
            root.syncCursors = setB("syncCursors", true)
            root.syncShellTools = setB("syncShellTools", true)
            root.syncZed = setB("syncZed", true)
            root.syncFlatpak = setB("syncFlatpak", false)
            root.syncKde = setB("syncKde", true)
            root.syncEditors = setB("syncEditors", true)
            root.keepTerminalsDark = setB("keepTerminalsDark", false)
            root.terminalOpacity = Math.max(60, Math.min(100, setI("terminalOpacity", 100)))
            root.autoSchedule = setB("autoSchedule", false)
            root.dayStartHour = Math.max(0, Math.min(23, setI("dayStartHour", 7)))
            root.nightStartHour = Math.max(0, Math.min(23, setI("nightStartHour", 19)))
            if (d.dayTheme) root.dayTheme = String(d.dayTheme)
            if (d.nightTheme) root.nightTheme = String(d.nightTheme)
            if (d.wallpaperMoods && typeof d.wallpaperMoods === "object") root.wallpaperMoods = d.wallpaperMoods
            root.mediaAccentSync = setB("mediaAccentSync", false)
        } catch (e) {
            console.warn("dotz: failed parsing theme-engine.json:", e)
        }
        root.loaded = true
    }

    function settingsObj() {
        return {
            enabled: root.enabled,
            accentOverride: root.accentOverride,
            cursorTheme: root.cursorTheme,
            cursorSize: root.cursorSize,
            iconTheme: root.iconTheme,
            gtkTheme: root.gtkTheme,
            uiFont: root.uiFont,
            monoFont: root.monoFont,
            fontSize: root.fontSize,
            rounding: root.rounding,
            borderSize: root.borderSize,
            gapsIn: root.gapsIn,
            gapsOut: root.gapsOut,
            blurEnabled: root.blurEnabled,
            blurPasses: root.blurPasses,
            blurSize: root.blurSize,
            shadowEnabled: root.shadowEnabled,
            reloadHypr: root.reloadHypr,
            syncHyprland: root.syncHyprland,
            syncGtk: root.syncGtk,
            syncQt: root.syncQt,
            syncKvantum: root.syncKvantum,
            syncTerminals: root.syncTerminals,
            syncBrowsers: root.syncBrowsers,
            syncElectron: root.syncElectron,
            syncCursors: root.syncCursors,
            syncShellTools: root.syncShellTools,
            syncZed: root.syncZed,
            syncFlatpak: root.syncFlatpak,
            syncKde: root.syncKde,
            syncEditors: root.syncEditors,
            keepTerminalsDark: root.keepTerminalsDark,
            terminalOpacity: root.terminalOpacity,
            autoSchedule: root.autoSchedule,
            dayStartHour: root.dayStartHour,
            nightStartHour: root.nightStartHour,
            dayTheme: root.dayTheme,
            nightTheme: root.nightTheme,
            wallpaperMoods: root.wallpaperMoods,
            mediaAccentSync: root.mediaAccentSync
        }
    }

    function save() {
        try {
            root._ignoreSelfWriteUntil = Date.now() + 800
            cfgFile.setText(JSON.stringify(root.settingsObj(), null, 2))
        } catch (e) {
            console.warn("dotz: failed saving theme-engine.json:", e)
        }
    }

    function setProp(key, val, autoApply) {
        if (root[key] === val) return
        root[key] = val
        root.save()
        if (key === "cursorTheme") root.refreshCursorStrip()
        if (autoApply !== false && root.enabled) {
            applyDebounce.restart()
        }
    }

    function _launchApply() {
        if (applyProc.running) {
            applyDebounce.restart()
            return
        }
        root.applying = true
        // Pipe settings straight via stdin ("-") — ZERO 40ms FileView flush race!
        const cmd = [root.binPath, "apply", Theme.activePath, "-"]
        if (root._mediaAccentOverride.length === 7 && root._mediaAccentOverride.startsWith("#")) {
            cmd.push("--accent-override", root._mediaAccentOverride)
        }
        if (root._applyLightMode) {
            cmd.push("--light")
            root._applyLightMode = false
        }
        applyProc.pendingSettingsJson = JSON.stringify(root.settingsObj())
        applyProc.stdinEnabled = true
        applyProc.command = cmd
        applyProc.running = true
    }

    function applyNow(notify) {
        root.save()
        root._pendingNotify = !!notify
        applyDebounce.stop()
        root._launchApply()
    }

    property bool _pendingNotify: false
    property string _mediaAccentOverride: ""
    property bool _applyLightMode: false

    Timer {
        id: applyDebounce
        interval: 120
        onTriggered: root._launchApply()
    }

    Process {
        id: buildProc
        command: ["make", "-C", root.engineDir]
        stderr: StdioCollector { id: buildStderr }
        onExited: (code) => {
            root.building = false
            if (code === 0) {
                root.refreshDiscovery()
            } else {
                const firstErr = (buildStderr.text || "").trim().split("\n")[0]
                root.lastStatus = firstErr ? ("BUILD FAILED: " + firstErr.slice(0, 80)) : "BUILD FAILED"
            }
        }
    }

    Process {
        id: applyProc
        property string pendingSettingsJson: ""
        stdinEnabled: false
        onStarted: {
            if (applyProc.pendingSettingsJson.length > 0) {
                applyProc.write(applyProc.pendingSettingsJson)
                applyProc.pendingSettingsJson = ""
            }
            applyProc.stdinEnabled = false
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const res = JSON.parse(raw.split("\n").pop())
                    if (res.ok) {
                        root.lastApplyMs = Number(res.ms) || 0
                        root.lastTargets = Number(res.targets) || 0
                        root.lastAccent = String(res.accent || "")
                        root.lastContrast = Number(res.contrast) || 0
                        root.lastThemeName = String(res.theme || "")
                        root.lastKind = String(res.kind || "dark")
                        if (res.termBg) root.lastTermBg = String(res.termBg)
                        if (res.termFg) root.lastTermFg = String(res.termFg)
                        if (Array.isArray(res.ansi) && res.ansi.length === 16) root.lastAnsi = res.ansi
                        root.lastStatus = "SYNCED " + root.lastTargets + " TARGETS IN " + root.lastApplyMs.toFixed(1) + " MS"
                        if (root._pendingNotify) {
                            Notifs.notifySystem("THEME ENGINE", "SYSTEM SYNCED", String(res.theme) + " → " + root.lastTargets + " targets (" + root.lastApplyMs.toFixed(1) + " ms)", 1)
                        }
                        if (ShellState.settingsOpen && ShellState.settingsSection === "themeengine") {
                            root.runDoctor()
                        }
                    } else {
                        root.lastStatus = "ERROR: " + String(res.error || "failed")
                    }
                } catch (e) {
                    root.lastStatus = "PARSE ERROR"
                }
            }
        }
        onExited: (code) => {
            root.applying = false
            root._pendingNotify = false
            if (code === 127 && !root.building) {
                root.building = true
                buildProc.running = true
            }
        }
    }

    Process {
        id: curProc
        command: [root.binPath, "list-cursors"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse((this.text || "[]").trim())
                    if (Array.isArray(arr)) root.cursors = arr
                } catch (e) {}
            }
        }
    }

    Process {
        id: curPrevProc
        command: [root.binPath, "cursor-previews"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse((this.text || "{}").trim())
                    if (obj && typeof obj === "object") root.cursorPreviews = obj
                } catch (e) {}
            }
        }
    }

    Process {
        id: iconProc
        command: [root.binPath, "list-icons"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse((this.text || "[]").trim())
                    if (Array.isArray(arr)) root.icons = arr
                } catch (e) {}
            }
        }
    }

    Process {
        id: iconPrevProc
        command: [root.binPath, "icon-previews"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse((this.text || "{}").trim())
                    if (obj && typeof obj === "object") root.iconPreviews = obj
                } catch (e) {}
            }
        }
    }

    Process {
        id: gtkProc
        command: [root.binPath, "list-gtk"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse((this.text || "[]").trim())
                    if (Array.isArray(arr)) root.gtkThemes = arr
                } catch (e) {}
            }
        }
    }

    Process {
        id: previewProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const res = JSON.parse(raw.split("\n").pop())
                    if (res.ok) {
                        root.lastAccent = String(res.accent || "")
                        root.lastContrast = Number(res.contrast) || 0
                        root.lastThemeName = String(res.theme || "")
                        root.lastKind = String(res.kind || "dark")
                        if (res.termBg) root.lastTermBg = String(res.termBg)
                        if (res.termFg) root.lastTermFg = String(res.termFg)
                        if (Array.isArray(res.ansi) && res.ansi.length === 16) root.lastAnsi = res.ansi
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: curStripProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse((this.text || "{}").trim())
                    if (obj && obj.ok && obj.shapes) root.cursorStrip = obj.shapes
                } catch (e) {}
            }
        }
    }

    Process {
        id: snapProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const res = JSON.parse((this.text || "{}").trim())
                    if (res && res.ok) {
                        const verb = res.action === "rollback" ? "ROLLED BACK " : "SNAPSHOT SAVED ("
                        root.lastStatus = res.action === "rollback"
                            ? (verb + res.files + " FILES")
                            : (verb + res.files + " FILES)")
                        Notifs.notifySystem("THEME ENGINE", res.action === "rollback" ? "ROLLED BACK" : "SNAPSHOT SAVED", res.files + " config files", 1)
                        if (ShellState.settingsOpen && ShellState.settingsSection === "themeengine") {
                            root.runDoctor()
                        }
                        if (res.action === "rollback") {
                            cfgFile.reload()
                            root.refreshPreview()
                        }
                    }
                } catch (e) {}
            }
        }
    }

    property string _extractSlug: "wallpaper"
    Process {
        id: extractProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const res = JSON.parse(raw.split("\n").pop())
                    if (res && res.ok) {
                        Theme.refreshCatalog()
                        Config.setValue("theme.active", root._extractSlug)
                        root.lastStatus = "EXTRACTED " + String(res.accent || "") + " (" + String(res.kind || "dark").toUpperCase() + ")"
                        Notifs.notifySystem("THEME ENGINE", "WALLPAPER THEME CREATED", String(res.name) + " → " + String(res.accent), 1)
                        if (root.enabled) applyDebounce.restart()
                        else root.refreshPreview()
                    } else {
                        root.lastStatus = "EXTRACT FAILED"
                    }
                } catch (e) {
                    root.lastStatus = "EXTRACT ERROR"
                }
            }
        }
        onExited: root.extracting = false
    }

    Timer {
        id: scheduleTimer
        interval: 60000
        repeat: true
        running: root.loaded && root.autoSchedule
        triggeredOnStart: true
        onTriggered: {
            const h = new Date().getHours()
            const isDay = (root.dayStartHour < root.nightStartHour)
                ? (h >= root.dayStartHour && h < root.nightStartHour)
                : (h >= root.dayStartHour || h < root.nightStartHour)
            const target = isDay ? root.dayTheme : root.nightTheme
            const cur = Config.activeTheme === "" ? "mania" : Config.activeTheme
            if (target && target !== cur) {
                Config.setValue("theme.active", target)
            }
        }
    }

    Process {
        id: docProc
        command: [root.binPath, "doctor", root.settingsPath]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse((this.text || "{}").trim())
                    if (d && d.ok) root.doctor = d
                } catch (e) {}
            }
        }
    }

    function refreshPreview() {
        if (previewProc.running || !Theme.activePath) return
        previewProc.command = [root.binPath, "preview", Theme.activePath, root.settingsPath]
        previewProc.running = true
    }

    function refreshCursorStrip() {
        if (curStripProc.running || !root.cursorTheme) return
        curStripProc.command = [root.binPath, "cursor-strip", root.cursorTheme]
        curStripProc.running = true
    }

    function takeSnapshot() {
        if (snapProc.running) return
        snapProc.command = [root.binPath, "snapshot"]
        snapProc.running = true
    }

    function rollbackSnapshot() {
        if (snapProc.running) return
        snapProc.command = [root.binPath, "rollback"]
        snapProc.running = true
    }

    function extractFromWallpaper(imgPath, kind, themeName, scheme) {
        if (extractProc.running || !imgPath) return
        const slug = String(themeName || "wallpaper").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "wallpaper"
        const outPath = root.configDir + "/themes/" + slug + ".json"
        root._extractSlug = slug
        root.extracting = true
        root.lastStatus = "EXTRACTING " + String(scheme || "tonal").toUpperCase() + "..."
        extractProc.command = [root.binPath, "extract", imgPath, kind || "dark", themeName || "Wallpaper Adaptive", outPath, scheme || "tonal"]
        extractProc.running = true
    }

    function pairWallpaperMood(wpPath, themeId) {
        if (!wpPath) return
        const next = Object.assign({}, root.wallpaperMoods || ({}))
        if (!themeId) delete next[wpPath]
        else next[wpPath] = String(themeId)
        root.wallpaperMoods = next
        root.save()
    }

    function moodForWallpaper(wpPath) {
        return (root.wallpaperMoods && root.wallpaperMoods[wpPath]) ? String(root.wallpaperMoods[wpPath]) : ""
    }

    // Prune stale deleted/moved wallpaper paths from persisted `wallpaperMoods`.
    function pruneMissingMoods(existingPaths) {
        if (!Array.isArray(existingPaths) || !root.wallpaperMoods) return 0
        const alive = ({})
        for (let i = 0; i < existingPaths.length; i++) alive[String(existingPaths[i])] = true
        const next = ({})
        let removed = 0
        for (const k in root.wallpaperMoods) {
            if (alive[k]) next[k] = root.wallpaperMoods[k]
            else removed++
        }
        if (removed > 0) {
            root.wallpaperMoods = next
            root.save()
        }
        return removed
    }

    Process {
        id: mediaAccProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const res = JSON.parse((this.text || "{}").trim())
                    if (res && res.ok && res.accent) {
                        // Transient override via CLI flag — never clobbers user's saved accentOverride!
                        root._mediaAccentOverride = String(res.accent)
                        root._applyLightMode = true
                        if (root.enabled) applyDebounce.restart()
                    }
                } catch (e) {}
            }
        }
    }

    function syncMediaAccent() {
        if (!root.loaded || !root.mediaAccentSync) return
        const url = (typeof Media !== "undefined" && Media.playing && Media.artUrl) ? String(Media.artUrl) : ""
        if (!url || !url.startsWith("file://")) {
            if (root._lastArtPath !== "") {
                root._lastArtPath = ""
                root._mediaAccentOverride = ""
                root._applyLightMode = true
                if (root.enabled) applyDebounce.restart()
            }
            return
        }
        const p = url.replace(/^file:\/\//, "")
        if (p === root._lastArtPath || mediaAccProc.running) return
        root._lastArtPath = p
        mediaAccProc.command = [root.binPath, "extract-accent", p]
        mediaAccProc.running = true
    }

    Connections {
        target: Media
        function onArtUrlChanged() { root.syncMediaAccent() }
        function onPlayingChanged() { root.syncMediaAccent() }
    }

    function releasePreviewCaches() {
        root.cursorPreviews = ({})
        root.iconPreviews = ({})
        root.cursorStrip = ({})
    }

    function refreshDiscovery() {
        if (!curProc.running) curProc.running = true
        if (!curPrevProc.running) curPrevProc.running = true
        if (!iconProc.running) iconProc.running = true
        if (!iconPrevProc.running) iconPrevProc.running = true
        if (!gtkProc.running) gtkProc.running = true
        root.refreshCursorStrip()
        root.runDoctor()
        root.refreshPreview()
    }

    function runDoctor() {
        if (!docProc.running) docProc.running = true
    }

    // Automatically sync the entire OS whenever the user switches dotz theme (when enabled!)
    Connections {
        target: Theme
        function onRequestedChanged() {
            if (root.loaded && root.enabled) {
                applyDebounce.restart()
            } else {
                root.refreshPreview()
            }
        }
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.configDir])
        if (!root.loaded) root.loadFromDisk()
    }
}
