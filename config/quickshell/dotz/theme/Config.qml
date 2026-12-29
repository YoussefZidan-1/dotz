pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Central customizable configuration singleton for dotz.
// Holds layout dimensions, polling intervals, animation hold windows, and
// history caps in one place so you can tweak the shell without hunting
// through dozens of QML files.
//
// Optional user overrides: create ~/.config/dotz/config.json matching any
// dot-path below (for example: {"bar":{"height":54},"stats":{"intervalMs":2500}}).
// Missing keys fall back to the exact default values below.
Singleton {
    id: root

    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/dotz"
    readonly property string configPath: configDir + "/config.json"

    property var overrides: ({})
    property bool _loaded: false
    property double _ignoreSelfWriteUntil: 0

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.configDir])
        reloadFromFile()
    }

    FileView {
        id: cfgFile
        path: root.configPath
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: root.reloadFromFile()
        onFileChanged: {
            if (Date.now() < root._ignoreSelfWriteUntil) return
            reload()
        }
    }

    function reloadFromFile() {
        const raw = cfgFile.text()
        if (!raw || raw.trim().length === 0) {
            root.overrides = ({})
            root._loaded = true
            return
        }
        try {
            const parsed = JSON.parse(raw)
            root.overrides = (parsed && typeof parsed === "object") ? parsed : ({})
        } catch (e) {
            console.warn("dotz: ignoring invalid config.json:", e)
            root.overrides = ({})
        }
        root._loaded = true
    }

    function setValue(path, val) {
        const patch = ({})
        patch[path] = val
        root.setValues(patch)
    }

    // Atomic multi-key config update: ONE overrides swap, ONE JSON write,
    // ZERO intermediate frame mixing an old UI skin with a new color theme!
    function setValues(patch) {
        if (!patch || typeof patch !== "object") return
        const next = JSON.parse(JSON.stringify(root.overrides || ({})))
        for (const path in patch) {
            const val = patch[path]
            const keys = String(path).split(".")
            let cur = next
            for (let i = 0; i < keys.length - 1; i++) {
                const k = keys[i]
                if (!cur[k] || typeof cur[k] !== "object") cur[k] = ({})
                cur = cur[k]
            }
            cur[keys[keys.length - 1]] = val
        }
        // Selecting any real color theme explicitly clears any stale plugin-bundled theme override
        if (patch.hasOwnProperty("theme.active") && patch["theme.active"] !== "_plugin_" && !patch.hasOwnProperty("plugins.activeThemePath")) {
            if (!next.plugins || typeof next.plugins !== "object") next.plugins = ({})
            next.plugins.activeThemePath = ""
        }
        root.overrides = next
        root.save()
    }

    function save() {
        try {
            root._ignoreSelfWriteUntil = Date.now() + 800
            cfgFile.setText(JSON.stringify(root.overrides || ({}), null, 2))
        } catch (e) {
            console.warn("dotz: failed saving config.json:", e)
        }
    }

    function resetAll() {
        root.overrides = ({})
        root.save()
    }

    function get(path, fallback) {
        let cur = root.overrides
        const keys = path.split(".")
        for (let i = 0; i < keys.length; i++) {
            if (cur === undefined || cur === null || cur[keys[i]] === undefined) return fallback
            cur = cur[keys[i]]
        }
        return cur
    }

    // ---- Active theme override ("" = follow DOTZ_THEME env or "mania") ----
    readonly property string activeTheme: get("theme.active", "")

    // ---- Top Bar & reserved space ----
    readonly property int barReserveHeight: get("bar.reserveHeight", 74)
    readonly property int barCompactMediaWidth: get("bar.compactMediaWidth", 1140)
    readonly property bool barAlwaysShowMedia: get("bar.alwaysShowMedia", true)
    // "number" | "icon" | "halfIcon" | "numberIcon"
    readonly property string barWorkspaceStyle: get("bar.workspaceStyle", "number")
    readonly property bool barWorkspaceShowTitle: get("bar.workspaceShowTitle", false)
    readonly property int barWorkspaceTitleMaxWidth: get("bar.workspaceTitleMaxWidth", 170)

    // ---- Overlay unloading & deferred GC timings (ms) ----
    readonly property int overlayUnloadHoldMs: get("motion.overlayUnloadHoldMs", 460)
    readonly property int toastUnloadHoldMs: get("motion.toastUnloadHoldMs", 260)
    readonly property int osdArmDelayMs: get("motion.osdArmDelayMs", 1600)
    readonly property int idleGcDelayMs: get("motion.idleGcDelayMs", 8000)
    readonly property bool reducedMotion: get("motion.reduced", false)

    // ---- Smart Spotlight Launcher ----
    readonly property int spotlightMaxWidth: get("spotlight.maxWidth", 760)
    readonly property int spotlightMinWidth: get("spotlight.minWidth", 320)
    readonly property int spotlightMaxVisibleRows: get("spotlight.maxVisibleRows", 6)
    readonly property int spotlightMinVisibleRows: get("spotlight.minVisibleRows", 3)
    readonly property int spotlightEmojiResultLimit: get("spotlight.emojiResultLimit", 120)
    readonly property int spotlightLinkBadgeSize: get("spotlight.linkBadgeSize", 26)
    readonly property int spotlightLinkDecodeSize: get("spotlight.linkDecodeSize", 128)

    // ---- Background polling & history caps ----
    readonly property int statsIntervalMs: get("stats.intervalMs", 2500)
    readonly property int clipboardMaxEntries: get("clipboard.maxEntries", 500)
    readonly property bool clipboardLinkPreviews: get("clipboard.linkPreviews", true)
    readonly property int clipboardSecretClearMs: get("clipboard.secretClearMs", 30000)
    readonly property bool clipboardSaveImages: get("clipboard.saveImages", true)
    readonly property int clipboardMaxImages: get("clipboard.maxImages", 100)
    readonly property bool clipboardAutoOcr: get("clipboard.autoOcr", true)
    readonly property bool clipboardPreviewPane: get("clipboard.previewPane", true)
    readonly property string clipboardSecretPolicy: {
        const p = String(get("clipboard.secretPolicy", "warn") || "warn")
        return (p === "ignore" || p === "ephemeral" || p === "auto_lock") ? p : "warn"
    }
    readonly property bool clipboardEnterPastes: get("clipboard.enterPastes", false)
    readonly property string spotlightDefaultBang: String(get("spotlight.defaultBang", "g") || "g")
    readonly property int notifTopMargin: get("notifications.topMargin", 78)
    readonly property int notifRightMargin: get("notifications.rightMargin", 16)
    readonly property int notifWidth: get("notifications.width", 420)
    readonly property int notifTimeoutSec: Math.max(2, Math.min(30, Math.round(Number(get("notifications.timeoutSec", 5)) || 5)))
    readonly property int alarmTopMargin: get("alarm.topMargin", 84)
    readonly property int osdBottomMargin: get("osd.bottomMargin", 54)

    // ---- 3-layer Depth Wallpaper ----
    readonly property string depthModel: get("depth.model", "auto")
}
