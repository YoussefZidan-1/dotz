pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../utils/settingsRegistry.js" as SettingsRegistry
import qs.services

// Shared state of the dotz shell: which panel is open and what the OSD shows.
Singleton {
    id: root

    property string panel: ""            // "", "dashboard", "launcher", "notifications", "mediaPopup", "trayMenu", "power"
    property string launcherPrefix: ""   // optional prefilled Spotlight mode prefix ("clip ", ":", "fav ", "=", ">")
    property string dashboardTab: "home" // "home", "calendar", "notes", "pomodoro", "clock", "media"
    property bool locked: false
    property bool settingsOpen: false
    property string settingsSection: "appearance"
    property bool settingsSectionExplicit: false
    property bool wallpaperPickerOpen: false
    property bool themePickerOpen: false
    property double lastPowerToggleMs: 0
    property var trayMenuHandle: null
    property string trayMenuTitle: ""
    property real trayMenuX: 0
    property ShellScreen screen: Quickshell.screens[0] ?? null
    property bool osdVisible: false
    property string osdKind: "volume"
    property real osdValue: 0
    property string osdNote: ""
    property int osdToken: 0

    function overlayScreen() {
        return Compositor.focusedScreen()
    }

    function openPanel(name) {
        if (locked) return
        const s = overlayScreen()
        if (s) screen = s
        panel = name
    }

    function openDashboardTab(tab) {
        if (locked) return
        dashboardTab = tab
        openPanel("dashboard")
    }

    function openTrayMenu(handle, title, anchorX) {
        if (locked) return
        const s = overlayScreen()
        if (s) screen = s
        if (panel === "trayMenu" && trayMenuHandle === handle) {
            panel = ""
            return
        }
        trayMenuHandle = handle
        trayMenuTitle = title || "MENU"
        trayMenuX = anchorX
        panel = "trayMenu"
    }

    function closePanel() {
        panel = ""
    }

    function lockScreen() {
        panel = ""
        settingsOpen = false
        wallpaperPickerOpen = false
        themePickerOpen = false
        locked = true
    }

    function toggleWallpaperPicker() {
        if (locked) return
        if (wallpaperPickerOpen) {
            wallpaperPickerOpen = false
        } else {
            panel = ""
            themePickerOpen = false
            wallpaperPickerOpen = true
        }
    }

    function toggleThemePicker() {
        if (locked) return
        if (themePickerOpen) {
            themePickerOpen = false
        } else {
            panel = ""
            wallpaperPickerOpen = false
            themePickerOpen = true
        }
    }

    function unlockScreen() {
        locked = false
    }

    property string settingsTargetRow: ""
    property bool settingsExpandAdvanced: false

    function openSettings(section, targetRow, expandAdvanced) {
        if (locked) return
        if (section) {
            const raw = String(section)
            settingsSection = SettingsRegistry.resolveSection(raw)
            settingsTargetRow = targetRow ? String(targetRow) : SettingsRegistry.resolveTargetRow(raw)
            settingsExpandAdvanced = !!expandAdvanced
            settingsSectionExplicit = true
        } else {
            settingsSectionExplicit = false
            settingsTargetRow = ""
            settingsExpandAdvanced = false
        }
        panel = ""
        settingsOpen = true
    }

    function toggleSettings() {
        if (locked) return
        if (settingsOpen) settingsOpen = false
        else {
            settingsSectionExplicit = false
            panel = ""
            settingsOpen = true
        }
    }

    function toggleTaskManager() {
        if (locked) return
        TaskMgr.toggleWindow()
    }

    function togglePanel(name) {
        if (locked) return
        if (panel === name) {
            panel = ""
            return
        }
        if (name === "launcher") launcherPrefix = ""
        openPanel(name)
    }

    function toggleLauncherMode(prefix) {
        if (locked) return
        const p = String(prefix || "")
        if (panel === "launcher" && launcherPrefix === p) {
            launcherPrefix = ""
            panel = ""
            return
        }
        launcherPrefix = p
        openPanel("launcher")
    }

    // Debounce duplicate hardware KEY_POWER events (e.g. HP laptops emit from
    // both /dev/input/event0 and /dev/input/event3 at the exact same timestamp,
    // which otherwise opens and immediately closes PowerMenu in 0ms!).
    function togglePower() {
        if (locked) return
        const now = Date.now()
        if (now - lastPowerToggleMs < 350) return
        lastPowerToggleMs = now
        togglePanel("power")
    }

    function showOsd(kind, value, note) {
        osdKind = kind
        osdValue = Math.max(0, Math.min(1, value))
        osdNote = note ?? ""
        osdToken++
        osdVisible = true
        osdTimer.restart()
    }

    Timer {
        id: osdTimer
        interval: 1500
        onTriggered: root.osdVisible = false
    }

    // Singleton power action runner (survives PowerMenu LazyLoader teardown!)
    Process {
        id: powerProc
        property string label: ""
        stderr: StdioCollector {}
        onExited: (code) => {
            if (code !== 0) {
                const msg = (stderr.text || "").trim().split("\n")[0] || ("exit code " + code)
                Notifs.notifySystem("POWER", powerProc.label + " FAILED", msg, 2)
            }
        }
    }

    function runPowerAction(action, label) {
        const act = String(action || "")
        if (act === "logout") {
            root.exitSession()
            return
        }
        if (powerProc.running) return
        powerProc.label = String(label || act || "POWER")
        powerProc.command = ["systemctl", act]
        powerProc.running = true
    }

    // Compositor IPC delegates (single backend lives in services/Compositor.qml)
    function dispatch(luaExpr) {
        Compositor.dispatch(luaExpr)
    }

    function focusWorkspace(id) {
        Compositor.focusWorkspace(id)
    }

    function exitSession() {
        Compositor.exitSession()
    }

    function run(args) {
        Quickshell.execDetached(args)
    }
}
