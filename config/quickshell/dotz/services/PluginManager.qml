pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import "../utils/widgetRegistry.js" as WidgetRegistry
import "../utils/barWidgets.js" as BarWidgets

// Unified Plugin Manager for dotz UI Shells, Color Palettes, and Widgets.
// Discovers manifests from:
//   - Built-in: <dotz>/plugins/{ui,colors,widgets}/<id>/manifest.json
//   - User:     ~/.config/dotz/plugins/{ui,colors,widgets}/<id>/manifest.json
//
// Zero hardcoding: switching `activeUiId` swaps the ENTIRE QML Shell layout,
// bar edge/position, components, and optional bundled color system cleanly!
Singleton {
    id: root

    readonly property string builtinRoot: Qt.resolvedUrl("../plugins").toString().replace(/^file:\/\//, "")
    readonly property string coreKitDir: Qt.resolvedUrl("../core/kit").toString().replace(/^file:\/\//, "")
    readonly property string coreSurfacesDir: Qt.resolvedUrl("../core/surfaces").toString().replace(/^file:\/\//, "")
    readonly property string userRoot: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/dotz/plugins"
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dotz"
    readonly property string bootGuardPath: stateDir + "/boot-guard.json"
    readonly property string discoverBin: Qt.resolvedUrl("../scripts/dotz-discover/dotz-discover").toString().replace(/^file:\/\//, "")

    property var uiPlugins: []
    property var colorPlugins: []
    property var widgetPlugins: []
    property var scanErrors: []
    property bool loaded: false
    readonly property int apiMinVersion: 1
    readonly property int apiMaxVersion: 2
    property bool safeMode: false
    property string safeModeReason: ""
    property bool reloading: false
    property bool _pendingReloadComplete: false
    property int _bootFailures: 0

    function _isPluginCompatible(p) {
        if (!p) return false
        if (p.compatible === false) return false
        const v = Number(p.apiVersion)
        if (isFinite(v) && v > 0 && (v < root.apiMinVersion || v > root.apiMaxVersion)) return false
        return true
    }

    function _firstStablePluginId() {
        for (let i = 0; i < uiPlugins.length; i++) {
            const p = uiPlugins[i]
            if (root._isPluginCompatible(p) && p.status === "stable" && String(p.entry || "").length > 0 && String(p.id || "").length > 0) {
                return String(p.id)
            }
        }
        for (let i = 0; i < uiPlugins.length; i++) {
            const p = uiPlugins[i]
            if (root._isPluginCompatible(p) && String(p.entry || "").length > 0 && String(p.id || "").length > 0) {
                return String(p.id)
            }
        }
        return uiPlugins.length > 0 ? String(uiPlugins[0].id || "") : ""
    }

    function fileUrl(path) {
        const s = String(path || "")
        if (s.length === 0) return ""
        return "file://" + s.split("/").map(seg => encodeURIComponent(seg)).join("/")
    }

    readonly property string _configuredUiId: String(Config.get("plugins.ui", "") || "")
    readonly property string activeUiId: {
        const cfg = root._configuredUiId
        if (cfg.length > 0) {
            if (!root.loaded || uiPlugins.length === 0) return cfg
            for (let i = 0; i < uiPlugins.length; i++) {
                if (uiPlugins[i] && uiPlugins[i].id === cfg) return cfg
            }
        }
        return root._firstStablePluginId()
    }
    readonly property var activeUi: {
        for (let i = 0; i < uiPlugins.length; i++) {
            if (uiPlugins[i].id === root.activeUiId) return uiPlugins[i]
        }
        return ({
            id: root.activeUiId,
            name: root.activeUiId || "Default",
            barPosition: "top",
            entry: "",
            theme: "",
            chrome: ({}),
            fonts: ({})
        })
    }
    readonly property string activeUiEntry: {
        const e = String((root.activeUi && root.activeUi.entry) || "")
        if (e.length > 0) return e
        if (root.loaded) return ""
        return String(Config.get("plugins.cachedEntry", "") || "")
    }
    readonly property bool usingCustomShell: String((root.activeUi && root.activeUi.entry) || "").length > 0
    readonly property string activeBarPosition: String((root.activeUi && root.activeUi.barPosition) || "top")
    readonly property int activeBarReserveHeight: (root.activeUi && root.activeUi.reserveHeight !== undefined && root.activeUi.reserveHeight !== null)
        ? Math.max(0, Math.round(Number(root.activeUi.reserveHeight)))
        : Config.barReserveHeight
    readonly property bool activeOwnsReserveZone: !!(root.activeUi && root.activeUi.ownsReserveZone === true)

    // Declarative Skin Config resolved from active UI plugin's manifest.json
    // with user overrides from config.json -> plugins.settings.<uiId>.layout
    readonly property var activeLayout: {
        const userLayout = Config.get("plugins.settings." + root.activeUiId + ".layout", null)
        return BarWidgets.resolveLayout(root.activeUi.layout, userLayout)
    }
    readonly property var activeBarStyle: (root.activeUi && root.activeUi.barStyle && typeof root.activeUi.barStyle === "object")
        ? root.activeUi.barStyle
        : ({})
    readonly property var activeSurface: (root.activeUi && root.activeUi.surface && typeof root.activeUi.surface === "object")
        ? root.activeUi.surface
        : ({})
    readonly property var activeChrome: (root.activeUi && root.activeUi.chrome && typeof root.activeUi.chrome === "object")
        ? root.activeUi.chrome
        : ({})

    function setLayout(section, items) {
        if (!Array.isArray(items)) return
        const next = Object.assign({}, root.activeLayout)
        next[String(section)] = items
        Config.setValue("plugins.settings." + root.activeUiId + ".layout", next)
    }

    function moveWidget(fromSection, index, toSection) {
        const src = String(fromSection || "")
        const dst = String(toSection || "")
        if (!src || !dst || src === dst) return
        const l = root.activeLayout
        const next = {
            left: (l.left || []).slice(),
            center: (l.center || []).slice(),
            right: (l.right || []).slice()
        }
        if (!Array.isArray(next[src]) || !Array.isArray(next[dst])) return
        const idx = Number(index)
        if (idx < 0 || idx >= next[src].length) return
        const item = next[src].splice(idx, 1)[0]
        next[dst].push(item)
        Config.setValue("plugins.settings." + root.activeUiId + ".layout", next)
    }

    function hasWidget(widgetId) {
        const id = String(widgetId || "")
        const l = root.activeLayout
        const sections = [l.left || [], l.center || [], l.right || []]
        for (let s = 0; s < sections.length; s++) {
            if (sections[s].indexOf(id) >= 0) return true
        }
        return false
    }

    function toggleWidget(widgetId, defaultSection) {
        const id = String(widgetId || "")
        const l = root.activeLayout
        const next = {
            left: (l.left || []).slice(),
            center: (l.center || []).slice(),
            right: (l.right || []).slice()
        }
        let removed = false
        for (const k of ["left", "center", "right"]) {
            const idx = next[k].indexOf(id)
            if (idx >= 0) {
                next[k].splice(idx, 1)
                removed = true
            }
        }
        if (!removed) {
            const target = (defaultSection === "left" || defaultSection === "center" || defaultSection === "right") ? defaultSection : "right"
            next[target].push(id)
        }
        Config.setValue("plugins.settings." + root.activeUiId + ".layout", next)
    }

    function resetLayout() {
        Config.setValue("plugins.settings." + root.activeUiId + ".layout", null)
    }

    // Shared pure bar-widget helpers exposed so standalone UI plugins never
    // need relative imports (`../../../utils/barWidgets.js`) outside their folder.
    function workspaceFlags(style, iconUrl) {
        return BarWidgets.workspaceFlags(style, iconUrl)
    }

    function mediaClickAction(isRight, isMiddle) {
        return BarWidgets.mediaClickAction(isRight, isMiddle)
    }

    function skinColor(key, fallback) {
        const s = root.activeSurface
        return (s && s[key] !== undefined && String(s[key]).length > 0) ? s[key] : fallback
    }

    function barStyleVal(key, fallback) {
        const b = root.activeBarStyle
        return (b && b[key] !== undefined && b[key] !== null) ? b[key] : fallback
    }

    function refresh() {
        if (!scanProc.running) scanProc.running = true
    }

    function _resolveCatalogIdForPath(absPath) {
        if (!absPath) return ""
        const target = String(absPath)
        const cat = Theme.catalog || []
        for (let i = 0; i < cat.length; i++) {
            if (cat[i] && cat[i].path && String(cat[i].path) === target) return String(cat[i].id || "")
        }
        return ""
    }

    function _resetThemePluginMetadata() {
        Theme.pluginChrome = ({})
        Theme.pluginFonts = ({})
        Theme.pluginFontFiles = ({})
    }

    function _syncThemePluginMetadata() {
        if (root.safeMode) {
            root._resetThemePluginMetadata()
            return
        }
        const ui = root.activeUi
        Theme.pluginChrome = (ui && ui.chrome && typeof ui.chrome === "object") ? ui.chrome : ({})
        Theme.pluginFonts = (ui && ui.fonts && typeof ui.fonts === "object") ? ui.fonts : ({})
        const resolved = ({})
        const ff = (ui && ui.fontFiles && typeof ui.fontFiles === "object") ? ui.fontFiles : null
        if (ff && ui.dir) {
            for (const fam in ff) {
                const rel = String(ff[fam] || "")
                if (rel.length > 0 && rel.indexOf("..") < 0 && rel.charAt(0) !== "/") {
                    resolved[fam] = root.fileUrl(String(ui.dir) + "/" + rel)
                }
            }
        }
        Theme.pluginFontFiles = resolved
    }

    onActiveUiChanged: root._syncThemePluginMetadata()

    function reloadActivePlugin() {
        ShellState.panel = ""
        ShellState.launcherPrefix = ""
        ShellState.osdVisible = false
        root.safeMode = false
        root.safeModeReason = ""
        root.reloading = true
        root._pendingReloadComplete = true
        root.refresh()
    }

    function listUiPluginsSummary() {
        const out = []
        for (let i = 0; i < root.uiPlugins.length; i++) {
            const p = root.uiPlugins[i]
            if (!p) continue
            out.push({
                id: String(p.id || ""),
                name: String(p.name || p.id || ""),
                version: String(p.version || "1.0.0"),
                status: String(p.status || "stable"),
                source: String(p.source || "builtin"),
                overrides: !!p.overrides,
                apiVersion: Number(p.apiVersion) || 1,
                compatible: root._isPluginCompatible(p),
                active: p.id === root.activeUiId
            })
        }
        return out
    }

    function setUiPlugin(id, opts) {
        const target = String(id || "")
        if (!target) return false
        let matched = null
        for (let i = 0; i < uiPlugins.length; i++) {
            if (uiPlugins[i] && uiPlugins[i].id === target) { matched = uiPlugins[i]; break }
        }
        if (root.loaded && !matched) {
            console.warn("dotz: unknown UI plugin:", target)
            return false
        }
        if (matched && !root._isPluginCompatible(matched)) {
            Notifs.notifySystem("SKINS", matched.name || target, "Incompatible apiVersion " + matched.apiVersion + " (supported " + root.apiMinVersion + "–" + root.apiMaxVersion + ").", 2)
            return false
        }
        if (matched && String(matched.entry || "").length === 0) {
            Notifs.notifySystem("SKINS", matched.name || target, "Plugin has no valid entry QML file.", 2)
            return false
        }

        // Close transient overlays from the previous skin so zero state leaks into the new skin!
        ShellState.panel = ""
        ShellState.launcherPrefix = ""
        ShellState.osdVisible = false

        const applyRec = !!(opts && opts.applyRecommendedColors)
        const patch = { "plugins.ui": target }
        if (matched && matched.entry) {
            patch["plugins.cachedEntry"] = String(matched.entry)
        }
        // ORTHOGONAL BY DEFAULT: NEVER overwrite theme.active unless explicitly requested!
        if (applyRec && matched) {
            const recId = String(matched.recommendedColorTheme || "")
            if (recId.length > 0) {
                patch["theme.active"] = recId
                patch["plugins.activeThemePath"] = ""
            } else if (matched.theme) {
                const catId = root._resolveCatalogIdForPath(matched.theme)
                if (catId.length > 0) {
                    patch["theme.active"] = catId
                    patch["plugins.activeThemePath"] = ""
                } else {
                    patch["theme.active"] = "_plugin_"
                    patch["plugins.activeThemePath"] = matched.theme
                }
            }
        }
        Config.setValues(patch)
        root._syncThemePluginMetadata()
        if (applyRec && ThemeEngine.enabled) ThemeEngine.applyNow(false)
        if (matched) {
            const rec = String(matched.recommendedColorTheme || "")
            const hint = (!applyRec && rec.length > 0)
                ? ("Your current color palette was kept. Recommended: " + rec + ".")
                : "Your current color palette was kept."
            Notifs.notifySystem("SKINS", matched.name, hint, 1)
        }
        return true
    }

    function setColorPlugin(id) {
        const cp = root.findColorPlugin(id)
        if (!cp || !cp.theme) return
        const catId = root._resolveCatalogIdForPath(cp.theme)
        if (catId.length > 0) {
            Config.setValues({
                "theme.active": catId,
                "plugins.activeThemePath": ""
            })
        } else {
            Config.setValues({
                "theme.active": "_plugin_",
                "plugins.activeThemePath": cp.theme
            })
        }
        if (ThemeEngine.enabled) ThemeEngine.applyNow(false)
    }

    function registerWidgetManifests() {
        if (typeof WidgetRegistry.reset === "function") WidgetRegistry.reset()
        for (let i = 0; i < widgetPlugins.length; i++) {
            const w = widgetPlugins[i]
            const v = WidgetRegistry.validate({
                id: w.id,
                renderer: "plugin",
                entry: w.entry || "",
                schema: Array.isArray(w.schema) ? w.schema : []
            })
            if (!v.ok) {
                console.warn("dotz: skipping invalid widget plugin '" + w.id + "':", v.errors.join("; "))
                continue
            }
            if (v.warnings.length > 0) {
                console.warn("dotz: widget plugin '" + w.id + "' warnings:", v.warnings.join("; "))
            }
            WidgetRegistry.registerWidget({
                id: w.id,
                prefix: w.prefix || (w.id + "_"),
                category: "plugins",
                label: w.name,
                shortLabel: w.shortLabel || w.name,
                accentToken: w.accentToken || "cyan",
                capabilities: w.capabilities || ({}),
                inspectorSections: (w.inspectorSections && w.inspectorSections.length > 0) ? w.inspectorSections : ["transform", "schema", "bg"],
                schema: Array.isArray(w.schema) ? w.schema : [],
                defaults: (w.defaults && typeof w.defaults === "object") ? w.defaults : ({}),
                entry: w.entry || ""
            })
        }
    }

    function findColorPlugin(id) {
        for (let i = 0; i < colorPlugins.length; i++) {
            if (colorPlugins[i].id === id) return colorPlugins[i]
        }
        return null
    }

    // ---- Kit & Surface Resolvers (Phase 2 v2 Plugin Contract) ----
    function _capFirst(s) {
        const str = String(s || "")
        return str.length > 0 ? (str.charAt(0).toUpperCase() + str.slice(1)) : ""
    }

    function kitUrl(name) {
        const key = String(name || "")
        if (!key) return ""
        const ui = root.activeUi
        const map = (ui && ui.kit && typeof ui.kit === "object") ? ui.kit : null
        if (map && map[key] && ui.dir) {
            const rel = String(map[key])
            if (rel.length > 0 && rel.indexOf("..") < 0 && rel.charAt(0) !== "/") return root.fileUrl(ui.dir + "/" + rel)
        }
        return root.fileUrl(root.coreKitDir + "/Dotz" + root._capFirst(key) + ".qml")
    }

    readonly property var _coreSurfaceFiles: ({
        hub: "HubSurface.qml",
        calendar: "CalendarView.qml",
        notes: "NotesView.qml",
        pomodoro: "PomodoroView.qml",
        clock: "ClockView.qml",
        media: "MediaView.qml",
        themePicker: "ThemePicker.qml",
        overlayHost: "OverlayHost.qml",
        recordingHud: "RecordingHud.qml",
        countdownHud: "CountdownHud.qml",
        recoveryShell: "RecoveryShell.qml"
    })

    function surfaceUrl(name) {
        const key = String(name || "")
        if (!key) return ""
        const ui = root.activeUi
        const map = (ui && ui.surfaces && typeof ui.surfaces === "object") ? ui.surfaces : null
        if (map && map[key] && ui.dir) {
            const rel = String(map[key])
            if (rel.length > 0 && rel.indexOf("..") < 0 && rel.charAt(0) !== "/") return root.fileUrl(ui.dir + "/" + rel)
        }
        const fname = root._coreSurfaceFiles[key] || (root._capFirst(key) + ".qml")
        return root.fileUrl(root.coreSurfacesDir + "/" + fname)
    }

    // ---- Safe Mode / Boot Guard ----
    function enterSafeMode(reason) {
        root.safeMode = true
        root.safeModeReason = String(reason || "Active UI plugin failed to load.")
        root._resetThemePluginMetadata()
        Config.setValue("plugins.cachedEntry", "")
    }

    function recoverWithPlugin(id) {
        root.safeMode = false
        root.safeModeReason = ""
        root._bootFailures = 0
        root._writeBootGuard(0, String(id || ""))
        root.setUiPlugin(id)
    }

    function switchToFirstAvailablePlugin(excludeId) {
        const ex = String(excludeId || "")
        for (let i = 0; i < root.uiPlugins.length; i++) {
            const p = root.uiPlugins[i]
            if (p && p.id !== ex && root._isPluginCompatible(p) && String(p.entry || "").length > 0) {
                root.recoverWithPlugin(p.id)
                return true
            }
        }
        root.enterSafeMode("No valid UI plugins are available.")
        return false
    }

    function markBootHealthy() {
        if (root.safeMode) return
        root._bootFailures = 0
        root._writeBootGuard(0, root.activeUiId)
    }

    function _writeBootGuard(failCount, pluginId) {
        try {
            bootGuardFile.setText(JSON.stringify({
                failures: Number(failCount) || 0,
                plugin: String(pluginId || ""),
                updatedAt: Date.now()
            }))
        } catch (e) {}
    }

    FileView {
        id: bootGuardFile
        path: root.bootGuardPath
        blockLoading: true
        printErrors: false
        onLoadFailed: {
            Quickshell.execDetached(["mkdir", "-p", root.stateDir])
        }
    }

    Timer {
        id: bootHealthyTimer
        interval: 4000
        running: true
        onTriggered: root.markBootHealthy()
    }

    Component.onDestruction: {
        // Clean shutdown/restart should never trip the crash boot-guard!
        if (!root.safeMode) root._writeBootGuard(0, root.activeUiId)
    }

    // Declarative per-plugin settings stored cleanly under config.json -> plugins.settings.<id>.<key>
    function getSetting(pluginId, key, fallback) {
        return Config.get("plugins.settings." + String(pluginId) + "." + String(key), fallback)
    }

    function setSetting(pluginId, key, value) {
        Config.setValue("plugins.settings." + String(pluginId) + "." + String(key), value)
    }

    Process {
        id: scanProc
        command: [root.discoverBin, "plugins", root.builtinRoot, root.userRoot]
        onExited: () => {
            if (root._pendingReloadComplete) {
                root._pendingReloadComplete = false
                root._syncThemePluginMetadata()
                root.reloading = false
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const data = JSON.parse(raw)
                    if (Array.isArray(data.ui)) root.uiPlugins = data.ui
                    if (Array.isArray(data.colors)) root.colorPlugins = data.colors
                    if (Array.isArray(data.errors)) root.scanErrors = data.errors
                    if (Array.isArray(data.widgets)) {
                        root.widgetPlugins = data.widgets
                        root.registerWidgetManifests()
                    }
                    root.loaded = true
                    root._syncThemePluginMetadata()
                    if (root.uiPlugins.length === 0) {
                        root.enterSafeMode("No UI plugins discovered under plugins/ui/ or ~/.config/dotz/plugins/ui/.")
                    } else {
                        // If the configured UI plugin was deleted or is missing, cleanly fall back
                        // to the first stable remaining plugin instead of reading/writing a ghost ID
                        // or keeping a stale cachedEntry that triggers Safe Mode on next boot.
                        const cfgId = root._configuredUiId
                        let hasCfg = false
                        if (cfgId.length > 0) {
                            for (let i = 0; i < root.uiPlugins.length; i++) {
                                if (root.uiPlugins[i] && root.uiPlugins[i].id === cfgId) { hasCfg = true; break }
                            }
                        }
                        if (cfgId.length > 0 && !hasCfg) {
                            const fallbackId = root._firstStablePluginId()
                            console.warn("dotz: configured UI plugin '" + cfgId + "' not found; falling back to '" + fallbackId + "'")
                        }
                        if (root.activeUi && !root._isPluginCompatible(root.activeUi)) {
                            root.enterSafeMode("Active UI plugin '" + root.activeUiId + "' requires incompatible apiVersion " + root.activeUi.apiVersion + ".")
                        } else if (root.activeUi && root.activeUi.entry) {
                            const curCached = String(Config.get("plugins.cachedEntry", "") || "")
                            if (curCached !== String(root.activeUi.entry)) {
                                Config.setValue("plugins.cachedEntry", String(root.activeUi.entry))
                            }
                        } else {
                            root.enterSafeMode("Active UI plugin '" + root.activeUiId + "' has no valid entry QML file.")
                        }
                    }
                } catch (e) {
                    console.warn("dotz: failed parsing plugin scan:", e)
                }
                if (root._pendingReloadComplete) {
                    root._pendingReloadComplete = false
                    root.reloading = false
                }
            }
        }
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.stateDir])
        const raw = bootGuardFile.text()
        if (raw && raw.trim().length > 0) {
            try {
                const bg = JSON.parse(raw)
                const prev = Math.max(0, Number(bg.failures) || 0)
                if (prev >= 2) {
                    root.enterSafeMode("Previous UI plugin '" + String(bg.plugin || root.activeUiId) + "' failed to boot " + prev + " times in a row.")
                } else {
                    root._bootFailures = prev + 1
                    root._writeBootGuard(root._bootFailures, root.activeUiId)
                }
            } catch (e) {
                root._bootFailures = 1
                root._writeBootGuard(1, root.activeUiId)
            }
        } else {
            root._bootFailures = 1
            root._writeBootGuard(1, root.activeUiId)
        }
        root.refresh()
    }
}
