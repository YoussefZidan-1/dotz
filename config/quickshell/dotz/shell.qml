//@ pragma UseQApplication
//@ pragma DropExpensiveFonts
//@ pragma Env QML_FORCE_DISK_CACHE=1
//@ pragma Env QSG_TRANSIENT_IMAGES=1
//@ pragma Env QSG_ATLAS_WIDTH=1024
//@ pragma Env QSG_ATLAS_HEIGHT=1024
//@ pragma Env QSG_ATLAS_SIZE_LIMIT=256
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.modules
import "modules/depth"

// dotz shell for Hyprland — theme "Mania".
// Start:     qs -c dotz -d
// Dashboard: qs -c dotz ipc call dotz toggleDashboard
// Launcher:  qs -c dotz ipc call dotz toggleLauncher
ShellRoot {
    id: root

    // Dedicated top-edge-only reserve surface per screen so Hyprland ALWAYS
    // reserves space for the bar (wlr-layer-shell ignores exclusiveZone on
    // 4-edge anchored full-screen surfaces like Bar.qml). 100% click-through.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property ShellScreen modelData
            screen: modelData
            anchors {
                top: true
                left: true
                right: true
            }
            implicitHeight: Config.barReserveHeight
            color: "transparent"
            mask: Region {}
            exclusiveZone: Config.barReserveHeight
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "dotz-bar-reserve"
        }
    }

    // 3-layer Depth Wallpaper (Layer 1: BG -> Layer 2: Clock/Widgets -> Layer 3: FG cutout)
    // Lazy-loaded per screen: 0 bytes of RAM/VRAM when Depth.enabled is false!
    Variants {
        model: Quickshell.screens
        delegate: Component {
            LazyLoader {
                id: depthLoader
                required property ShellScreen modelData
                active: Depth.enabled
                DepthWallpaper { modelData: depthLoader.modelData }
            }
        }
    }

    // Isolated tight PanelWindows for live 60 FPS Depth CAVA widgets outside Edit Mode
    // so the full-screen 1080p wallpaper surface stays static (0 swaps/s)!
    readonly property var _depthCavaWidgets: {
        const _v = Depth.widgetsVersion
        if (!Depth.enabled || Depth.editMode) return []
        return Depth.widgets.filter(w => !!w.enabled && String(w.type || "").indexOf("cava_") === 0)
    }
    Variants {
        model: Quickshell.screens
        delegate: Component {
            Scope {
                id: cavaScreenHost
                required property ShellScreen modelData
                readonly property real dpr: (modelData && modelData.devicePixelRatio > 0) ? modelData.devicePixelRatio : 1.0
                readonly property real uiScale: Math.max(0.65, Math.min(1.45, Math.min(modelData.width / 1920, modelData.height / 1080) * 1.15))
                readonly property string fgUrl: Depth.fgPath.length > 0
                    ? ("file://" + String(Depth.fgPath).split("/").map(seg => encodeURIComponent(seg)).join("/"))
                    : ""
                Variants {
                    model: root._depthCavaWidgets
                    delegate: Component {
                        DepthCavaWindow {
                            required property var modelData
                            readonly property real cw: Number(modelData.customWidth) > 0
                                ? Number(modelData.customWidth)
                                : ((Number(modelData.vizWidth) > 0 ? Number(modelData.vizWidth) : (modelData.type === "cava_radial" ? 260 : 560)) * (Number(modelData.scale) || 1.0))
                            readonly property real ch: Number(modelData.customHeight) > 0
                                ? Number(modelData.customHeight)
                                : ((Number(modelData.vizHeight) > 0 ? Number(modelData.vizHeight) : (modelData.type === "cava_radial" ? 260 : 132)) * (Number(modelData.scale) || 1.0))
                            readonly property real pad: 24
                            targetScreen: cavaScreenHost.modelData
                            widget: modelData
                            fgUrl: cavaScreenHost.fgUrl
                            stageW: cavaScreenHost.modelData.width
                            stageH: cavaScreenHost.modelData.height
                            physW: Math.max(1, Math.round(cavaScreenHost.modelData.width * cavaScreenHost.dpr))
                            physH: Math.max(1, Math.round(cavaScreenHost.modelData.height * cavaScreenHost.dpr))
                            uiScale: cavaScreenHost.uiScale
                            boxW: Math.max(24, cw + pad * 2)
                            boxH: Math.max(24, ch + pad * 2)
                            boxX: cavaScreenHost.modelData.width * (Number(modelData.x) || 0.5) - boxW / 2
                            boxY: cavaScreenHost.modelData.height * (Number(modelData.y) || 0.5) - boxH / 2
                        }
                    }
                }
            }
        }
    }

    // One bar per screen (expands seamlessly downward into the Mania Hub!).
    Variants {
        model: Quickshell.screens
        Bar {}
    }

    // Keep overlays lazy-loaded so idle RAM/VRAM stays tiny: only the Bar
    // lives permanently. Hold timers (~460ms) let every exit animation finish
    // smoothly before destroying the PanelWindow and its GPU buffers.
    property bool osdArmed: false
    property bool holdLauncher: false
    property bool holdOsd: false
    property bool holdNotifs: false
    property bool holdNotifCenter: false
    property bool holdMediaPopup: false
    property bool holdTrayPopup: false
    property bool holdPower: false
    property bool holdAlarm: false

    Timer {
        interval: Config.osdArmDelayMs
        running: true
        onTriggered: root.osdArmed = true
    }

    Connections {
        target: Audio
        function onVolumeChanged() {
            if (root.osdArmed && Audio.ready && !Audio.muted && ShellState.panel === "")
                ShellState.showOsd("volume", Audio.volume, "")
        }
        function onMutedChanged() {
            if (root.osdArmed && Audio.ready && ShellState.panel === "")
                ShellState.showOsd("volume", Audio.muted ? 0 : Audio.volume, Audio.muted ? "MUTED" : "")
        }
    }

    Connections {
        target: Brightness
        function onPercentChanged() {
            if (root.osdArmed && Brightness.available && ShellState.panel === "")
                ShellState.showOsd("bright", Brightness.percent, "")
        }
    }

    function syncCava() {
        Cava.active = (ShellState.panel === "mediaPopup")
            || (ShellState.panel === "dashboard" && ShellState.dashboardTab === "media")
    }

    function updatePanelHolds() {
        const p = ShellState.panel
        if (p === "launcher") { launcherUnload.stop(); root.holdLauncher = true }
        else if (root.holdLauncher) { launcherUnload.restart() }

        if (p === "notifications") { notifCenterUnload.stop(); root.holdNotifCenter = true }
        else if (root.holdNotifCenter) { notifCenterUnload.restart() }

        if (p === "mediaPopup") { mediaPopupUnload.stop(); root.holdMediaPopup = true }
        else if (root.holdMediaPopup) { mediaPopupUnload.restart() }

        if (p === "trayMenu") { trayPopupUnload.stop(); root.holdTrayPopup = true }
        else if (root.holdTrayPopup) { trayPopupUnload.restart() }

        if (p === "power") { powerUnload.stop(); root.holdPower = true }
        else if (root.holdPower) { powerUnload.restart() }

        root.syncCava()
    }

    Connections {
        target: ShellState
        function onPanelChanged() {
            root.updatePanelHolds()
            if (ShellState.panel === "" && !root.anyDrawerActive) idleGcTimer.restart()
        }
        function onDashboardTabChanged() { root.syncCava() }
        function onOsdVisibleChanged() {
            if (ShellState.osdVisible) { osdUnload.stop(); root.holdOsd = true }
            else if (root.holdOsd) { osdUnload.restart() }
        }
    }

    Connections {
        target: Alarms
        function onRingingChanged() {
            if (Alarms.ringing) { alarmUnload.stop(); root.holdAlarm = true }
            else if (root.holdAlarm) { alarmUnload.restart() }
        }
    }

    Connections {
        target: Notifs.activeModel
        function onCountChanged() {
            if (Notifs.activeModel.count > 0) { notifsUnload.stop(); root.holdNotifs = true }
            else if (root.holdNotifs) { notifsUnload.restart() }
        }
    }

    Timer { id: launcherUnload; interval: Config.overlayUnloadHoldMs; onTriggered: { if (ShellState.panel !== "launcher") root.holdLauncher = false } }
    Timer { id: osdUnload; interval: Config.overlayUnloadHoldMs; onTriggered: { if (!ShellState.osdVisible) root.holdOsd = false } }
    Timer { id: notifsUnload; interval: Config.toastUnloadHoldMs; onTriggered: { if (Notifs.activeModel.count === 0) root.holdNotifs = false } }
    Timer { id: notifCenterUnload; interval: Config.overlayUnloadHoldMs; onTriggered: { if (ShellState.panel !== "notifications") root.holdNotifCenter = false } }
    Timer { id: mediaPopupUnload; interval: Config.overlayUnloadHoldMs; onTriggered: { if (ShellState.panel !== "mediaPopup") root.holdMediaPopup = false } }
    Timer { id: trayPopupUnload; interval: Config.overlayUnloadHoldMs; onTriggered: { if (ShellState.panel !== "trayMenu") root.holdTrayPopup = false } }
    Timer { id: powerUnload; interval: Config.overlayUnloadHoldMs; onTriggered: { if (ShellState.panel !== "power") root.holdPower = false } }
    Timer { id: alarmUnload; interval: Config.overlayUnloadHoldMs; onTriggered: { if (!Alarms.ringing) root.holdAlarm = false } }

    // Deferred V4 JS garbage collection strictly AFTER heavy overlays finish
    // unloading (zero animation stutter; flushes dead wrappers back to jemalloc!)
    Timer {
        id: idleGcTimer
        interval: Config.idleGcDelayMs
        onTriggered: gc()
    }
    onAnyDrawerActiveChanged: {
        if (!anyDrawerActive) idleGcTimer.restart()
    }
    Connections {
        target: TaskMgr
        function onOpenChanged() { if (!TaskMgr.open) idleGcTimer.restart() }
    }
    Connections {
        target: ShellState
        function onLockedChanged() { if (!ShellState.locked) idleGcTimer.restart() }
        function onSettingsOpenChanged() { if (!ShellState.settingsOpen) idleGcTimer.restart() }
    }
    Connections {
        target: Depth
        function onEditModeChanged() { if (!Depth.editMode) idleGcTimer.restart() }
    }

    Component.onCompleted: {
        // Boot Clipboard watcher immediately at login instead of waiting for lazy Launcher/TaskMgr.
        void Clipboard.loaded
        if (ShellState.panel !== "") root.updatePanelHolds()
        if (ShellState.osdVisible) root.holdOsd = true
        if (Notifs.activeModel.count > 0) root.holdNotifs = true
        if (Alarms.ringing) root.holdAlarm = true
        root.syncCava()
    }

    readonly property bool anyDrawerActive: (ShellState.panel === "launcher" || root.holdLauncher)
        || (ShellState.osdVisible || root.holdOsd)
        || (Notifs.activeModel.count > 0 || root.holdNotifs)
        || (ShellState.panel === "notifications" || root.holdNotifCenter)
        || (ShellState.panel === "mediaPopup" || root.holdMediaPopup)
        || (ShellState.panel === "trayMenu" || root.holdTrayPopup)
        || (ShellState.panel === "power" || root.holdPower)
        || (Alarms.ringing || root.holdAlarm)

    // Caelestia-style single Drawers overlay surface + end-4 LazyLoader:
    // 0 overlay GPU buffers when idle, 1 surface max even with multiple overlays open!
    LazyLoader {
        active: root.anyDrawerActive
        Drawers {
            showLauncher: ShellState.panel === "launcher" || root.holdLauncher
            showOsd: ShellState.osdVisible || root.holdOsd
            showNotifs: Notifs.activeModel.count > 0 || root.holdNotifs
            showNotifCenter: ShellState.panel === "notifications" || root.holdNotifCenter
            showMediaPopup: ShellState.panel === "mediaPopup" || root.holdMediaPopup
            showTrayPopup: ShellState.panel === "trayMenu" || root.holdTrayPopup
            showPower: ShellState.panel === "power" || root.holdPower
            showAlarm: Alarms.ringing || root.holdAlarm
        }
    }
    LazyLoader {
        active: ShellState.locked
        LockScreen {}
    }
    LazyLoader {
        active: TaskMgr.open
        TaskManager {}
    }
    LazyLoader {
        active: ShellState.settingsOpen
        SettingsWindow {}
    }

    // Native Hyprland GlobalShortcuts (zero subprocess spawn! Bind in Hyprland as:
    // bind = ..., global, dotz:toggleLauncher)
    GlobalShortcut {
        appid: "dotz"
        name: "toggleDashboard"
        description: "Toggle Mania Hub dashboard"
        onPressed: ShellState.togglePanel("dashboard")
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleLauncher"
        description: "Toggle Smart Spotlight launcher"
        onPressed: ShellState.togglePanel("launcher")
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleNotifications"
        description: "Toggle Notification Center"
        onPressed: ShellState.togglePanel("notifications")
    }
    GlobalShortcut {
        appid: "dotz"
        name: "togglePower"
        description: "Toggle Power Menu"
        onPressed: ShellState.togglePower()
    }
    GlobalShortcut {
        appid: "dotz"
        name: "lock"
        description: "Lock screen"
        onPressed: ShellState.lockScreen()
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleTaskManager"
        description: "Toggle Task Manager"
        onPressed: TaskMgr.toggleWindow()
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleMedia"
        description: "Toggle Sound Test media view"
        onPressed: {
            if (ShellState.panel === "dashboard" && ShellState.dashboardTab === "media")
                ShellState.closePanel()
            else
                ShellState.openDashboardTab("media")
        }
    }
    GlobalShortcut {
        appid: "dotz"
        name: "closePanel"
        description: "Close active Mania overlay"
        onPressed: ShellState.closePanel()
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleDepth"
        description: "Toggle 3-layer Depth Wallpaper"
        onPressed: Depth.toggle()
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleSettings"
        description: "Toggle dotz Settings window"
        onPressed: ShellState.toggleSettings()
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleEditMode"
        description: "Toggle Depth Widget Edit Mode"
        onPressed: {
            if (!Depth.enabled) Depth.enabled = true
            if (Depth.editMode) Depth.cancelEdit()
            else Depth.enterEditMode()
        }
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleClipboard"
        description: "Open Spotlight Clipboard History"
        onPressed: ShellState.toggleLauncherMode("clip ")
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleFavorites"
        description: "Open Spotlight Favorites Vault"
        onPressed: ShellState.toggleLauncherMode("fav ")
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleEmoji"
        description: "Open Spotlight Emoji Picker"
        onPressed: ShellState.toggleLauncherMode(":")
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleKaomoji"
        description: "Open Spotlight Kaomoji Picker"
        onPressed: ShellState.toggleLauncherMode("kao ")
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleCalc"
        description: "Open Spotlight Calculator"
        onPressed: ShellState.toggleLauncherMode("=")
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleCommands"
        description: "Open Spotlight Commands"
        onPressed: ShellState.toggleLauncherMode(">")
    }

    IpcHandler {
        target: "dotz"

        function openDashboard(): void {
            ShellState.openPanel("dashboard")
        }
        function toggleDashboard(): void {
            ShellState.togglePanel("dashboard")
        }
        function openLauncher(): void {
            ShellState.openPanel("launcher")
        }
        function toggleLauncher(): void {
            ShellState.togglePanel("launcher")
        }
        function toggleNotifications(): void {
            ShellState.togglePanel("notifications")
        }
        function togglePower(): void {
            ShellState.togglePower()
        }
        function lock(): void {
            ShellState.lockScreen()
        }
        function toggleTaskManager(): void {
            TaskMgr.toggleWindow()
        }
        function toggleMedia(): void {
            if (ShellState.panel === "dashboard" && ShellState.dashboardTab === "media") {
                ShellState.closePanel()
            } else {
                ShellState.openDashboardTab("media")
            }
        }
        function openTab(tab: string): void {
            ShellState.openDashboardTab(tab)
        }
        function closePanel(): void {
            ShellState.closePanel()
        }
        function osd(kind: string, value: real): void {
            ShellState.showOsd(kind, value, "")
        }
        function notifyTest(): void {
            Notifs.pushTest("MANIA", "RING BONUS!", "Normal notification toast — hover to pause or click X.", 1)
            Notifs.pushTest("ALERT", "WARNING!", "Urgent notification toast with crimson Mania border.", 2)
        }
        function notify(appName: string, summary: string, body: string, urgency: int): void {
            Notifs.pushTest(appName, summary, body, urgency)
        }
        function clearNotifs(): void {
            Notifs.clear()
        }
        function toggleDepth(): void {
            Depth.toggle()
        }
        function toggleSettings(): void {
            ShellState.toggleSettings()
        }
        function toggleEditMode(): void {
            if (!Depth.enabled) Depth.enabled = true
            if (Depth.editMode) Depth.cancelEdit()
            else Depth.enterEditMode()
        }
        function toggleClipboard(): void {
            ShellState.toggleLauncherMode("clip ")
        }
        function toggleFavorites(): void {
            ShellState.toggleLauncherMode("fav ")
        }
        function toggleEmoji(): void {
            ShellState.toggleLauncherMode(":")
        }
        function toggleKaomoji(): void {
            ShellState.toggleLauncherMode("kao ")
        }
        function toggleCalc(): void {
            ShellState.toggleLauncherMode("=")
        }
        function toggleCommands(): void {
            ShellState.toggleLauncherMode(">")
        }
        function openSettings(section: string): void {
            ShellState.openSettings(section)
        }
        function setDepthClockStyle(style: string): void {
            Depth.setClockStyle(style)
        }
        function setDepthWallpaper(path: string): void {
            Depth.setWallpaper(path, true)
        }
        function setDepthLayers(bgPath: string, fgPath: string): void {
            Depth.setLayers(bgPath, fgPath)
        }
        function regenerateDepth(): void {
            Depth.generateForeground(true)
        }
        function setDepthClockPos(yFrac: real): void {
            Depth.setClockPos(yFrac)
        }
        function setDepthClockScale(scale: real): void {
            Depth.setClockScale(scale)
        }
        function setDepthClockOpacity(opacity: real): void {
            Depth.setClockOpacity(opacity)
        }
        function setDepthModel(model: string): void {
            Depth.setModel(model)
        }
        function theme(): string {
            return Theme.name
        }
        function version(): string {
            return "0.1.0"
        }
    }
}
