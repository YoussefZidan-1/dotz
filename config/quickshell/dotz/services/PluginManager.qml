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
    readonly property string userRoot: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/dotz/plugins"
    readonly property string scanScript: Qt.resolvedUrl("../scripts/list-plugins.py").toString().replace(/^file:\/\//, "")

    property var uiPlugins: []
    property var colorPlugins: []
    property var widgetPlugins: []
    property bool loaded: false

    readonly property string activeUiId: String(Config.get("plugins.ui", "mania") || "mania")
    readonly property var activeUi: {
        for (let i = 0; i < uiPlugins.length; i++) {
            if (uiPlugins[i].id === root.activeUiId) return uiPlugins[i]
        }
        return uiPlugins.length > 0 ? uiPlugins[0] : ({
            id: root.activeUiId,
            name: root.activeUiId,
            barPosition: "top",
            entry: root.builtinRoot + "/ui/mania/ManiaShell.qml",
            theme: ""
        })
    }
    readonly property string activeUiEntry: {
        const e = String((root.activeUi && root.activeUi.entry) || "")
        if (e.length > 0) return e
        // Cold-start cache avoids briefly loading ManiaShell before list-plugins.py finishes!
        const cached = String(Config.get("plugins.cachedEntry", "") || "")
        if (cached.length > 0) return cached
        return root.loaded ? (root.builtinRoot + "/ui/mania/ManiaShell.qml") : ""
    }
    readonly property bool usingCustomShell: activeUiId !== "mania" && String((root.activeUi && root.activeUi.entry) || "").length > 0
    readonly property string activeBarPosition: String((root.activeUi && root.activeUi.barPosition) || "top")
    readonly property int activeBarReserveHeight: (root.activeUi && root.activeUi.reserveHeight !== undefined && root.activeUi.reserveHeight !== null)
        ? Math.max(0, Math.round(Number(root.activeUi.reserveHeight)))
        : Config.barReserveHeight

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

    function setUiPlugin(id) {
        const target = String(id || "mania")
        // Close transient overlays from the previous skin so zero state leaks into the new skin!
        ShellState.panel = ""
        ShellState.launcherPrefix = ""
        ShellState.osdVisible = false

        const patch = { "plugins.ui": target, "plugins.activeThemePath": "" }
        let matched = null
        for (let i = 0; i < uiPlugins.length; i++) {
            if (uiPlugins[i].id === target) { matched = uiPlugins[i]; break }
        }
        if (matched && matched.entry) {
            patch["plugins.cachedEntry"] = String(matched.entry)
        }
        if (matched && matched.theme) {
            const catId = root._resolveCatalogIdForPath(matched.theme)
            if (catId.length > 0) {
                // Use real catalog theme ID so Settings -> Themes & ThemeSelector highlight accurately!
                patch["theme.active"] = catId
                patch["plugins.activeThemePath"] = ""
            } else {
                patch["theme.active"] = "_plugin_"
                patch["plugins.activeThemePath"] = matched.theme
            }
        }
        Config.setValues(patch)
        if (ThemeEngine.enabled) ThemeEngine.applyNow(false)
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

    // Declarative per-plugin settings stored cleanly under config.json -> plugins.settings.<id>.<key>
    function getSetting(pluginId, key, fallback) {
        return Config.get("plugins.settings." + String(pluginId) + "." + String(key), fallback)
    }

    function setSetting(pluginId, key, value) {
        Config.setValue("plugins.settings." + String(pluginId) + "." + String(key), value)
    }

    Process {
        id: scanProc
        command: ["python3", root.scanScript, root.builtinRoot, root.userRoot]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const data = JSON.parse(raw)
                    if (Array.isArray(data.ui)) root.uiPlugins = data.ui
                    if (Array.isArray(data.colors)) root.colorPlugins = data.colors
                    if (Array.isArray(data.widgets)) {
                        root.widgetPlugins = data.widgets
                        root.registerWidgetManifests()
                    }
                    root.loaded = true
                    // Keep cachedEntry synchronized so next cold boot opens the right skin immediately
                    if (root.activeUi && root.activeUi.entry) {
                        const curCached = String(Config.get("plugins.cachedEntry", "") || "")
                        if (curCached !== String(root.activeUi.entry)) {
                            Config.setValue("plugins.cachedEntry", String(root.activeUi.entry))
                        }
                    }
                } catch (e) {
                    console.warn("dotz: failed parsing plugin scan:", e)
                }
            }
        }
    }

    Component.onCompleted: root.refresh()
}
