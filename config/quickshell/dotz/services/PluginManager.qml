pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import "../utils/widgetRegistry.js" as WidgetRegistry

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
        return uiPlugins.length > 0 ? uiPlugins[0] : ({ id: "mania", name: "Sonic Mania", barPosition: "top", entry: "", theme: "" })
    }
    readonly property bool usingCustomShell: activeUiId !== "mania" && String(activeUi.entry || "").length > 0
    readonly property string activeBarPosition: String(activeUi.barPosition || "top")

    function refresh() {
        if (!scanProc.running) scanProc.running = true
    }

    function setUiPlugin(id) {
        const target = String(id || "mania")
        Config.setValue("plugins.ui", target)
        // If plugin ships its own dedicated color system, switch to it automatically!
        for (let i = 0; i < uiPlugins.length; i++) {
            if (uiPlugins[i].id === target && uiPlugins[i].theme) {
                const fn = uiPlugins[i].theme.split("/").pop().replace(/\.json$/, "")
                root._applyPluginTheme(uiPlugins[i].theme, fn)
                break
            }
        }
    }

    function _applyPluginTheme(absPath, fallbackId) {
        if (absPath && absPath.length > 0) {
            Config.setValue("theme.active", "_plugin_")
            Config.setValue("plugins.activeThemePath", absPath)
        } else {
            Config.setValue("plugins.activeThemePath", "")
            if (fallbackId) Config.setValue("theme.active", fallbackId)
        }
    }

    function registerWidgetManifests() {
        for (let i = 0; i < widgetPlugins.length; i++) {
            const w = widgetPlugins[i]
            WidgetRegistry.registerWidget({
                id: w.id,
                prefix: w.id + "_",
                category: "plugin",
                label: w.name,
                capabilities: w.capabilities || ({}),
                inspectorSections: (w.inspectorSections && w.inspectorSections.length > 0) ? w.inspectorSections : ["transform", "style", "depth"],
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
                } catch (e) {
                    console.warn("dotz: failed parsing plugin scan:", e)
                }
            }
        }
    }

    Component.onCompleted: root.refresh()
}
