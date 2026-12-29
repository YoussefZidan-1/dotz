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
import qs.core.surfaces

// dotz Core Desktop Shell Host (skin-agnostic renderer!).
// Owns ONLY shared desktop infrastructure: edge reserve, wallpaper/depth layer,
// active UI shell plugin Loader, lock screen, Settings, Task Manager, pickers,
// OSD/Cava triggers, GlobalShortcuts, and IPC.
// ALL visual shells (Sonic Mania, Minecraft Classic, user drop-in UIs) are
// equal plugins loaded dynamically via `PluginManager.activeUiEntry`!
ShellRoot {
    id: root

    // Edge reserve surface adapts cleanly to the active UI plugin's barPosition ("top" | "bottom")
    // and autoHide setting (shared `bar.autoHide` or plugin-local `autoHide`).
    Variants {
        model: PluginManager.activeOwnsReserveZone ? [] : Quickshell.screens
        PanelWindow {
            required property ShellScreen modelData
            screen: modelData
            anchors {
                top: PluginManager.activeBarPosition !== "bottom"
                bottom: PluginManager.activeBarPosition === "bottom"
                left: true
                right: true
            }
            implicitHeight: Math.max(1, PluginManager.activeBarReserveHeight)
            color: "transparent"
            mask: Region {}
            exclusiveZone: (!!Config.get("bar.autoHide", false) || !!PluginManager.getSetting(PluginManager.activeUiId, "autoHide", false) || PluginManager.activeBarReserveHeight <= 0) ? 0 : PluginManager.activeBarReserveHeight
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "dotz-bar-reserve"
        }
    }

    // Native wallpaper layer (replaces external awww-daemon when 3-layer Depth mode is OFF!)
    Variants {
        model: Quickshell.screens
        delegate: Component {
            LazyLoader {
                id: wpBaseLoader
                required property ShellScreen modelData
                active: !Depth.enabled
                WallpaperLayer { modelData: wpBaseLoader.modelData }
            }
        }
    }

    // 3-layer Depth Wallpaper (Layer 1: BG -> Layer 2: Clock/Widgets/CAVA -> Layer 3: FG cutout)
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

    // Dynamic UI Shell Plugin Host — all UI plugins load through this single slot.
    // Falls back cleanly to built-in neutral RecoveryShell on crash/error/empty plugins/ui/.
    Loader {
        id: uiPluginLoader
        active: !PluginManager.safeMode && !PluginManager.reloading && PluginManager.activeUiEntry.length > 0
        source: (!PluginManager.safeMode && !PluginManager.reloading && PluginManager.activeUiEntry.length > 0) ? PluginManager.fileUrl(PluginManager.activeUiEntry) : ""
        onStatusChanged: {
            if (status === Loader.Error) {
                const failedUrl = String(source)
                console.warn("dotz: UI plugin failed to load:", failedUrl)
                Qt.callLater(() => PluginManager.enterSafeMode("Failed to load UI plugin '" + PluginManager.activeUiId + "' (" + failedUrl + ")."))
            }
        }
    }

    LazyLoader {
        active: PluginManager.safeMode || (PluginManager.loaded && PluginManager.activeUiEntry.length === 0)
        RecoveryShell {
            errorText: PluginManager.safeModeReason
        }
    }

    // Core hardware OSD trigger arming + Cava demand sync (shared across ALL plugins!)
    property bool osdArmed: false
    property bool holdWallpaperPicker: false
    property bool holdThemePicker: false
    property bool shotFlashActive: false

    Timer {
        id: shotFlashTimer
        interval: 220
        onTriggered: root.shotFlashActive = false
    }

    Connections {
        target: Screenshot
        function onFlashTokenChanged() {
            if (Screenshot.flashToken <= 0) return
            root.shotFlashActive = true
            shotFlashTimer.restart()
        }
    }

    Timer {
        interval: Config.osdArmDelayMs
        running: true
        onTriggered: root.osdArmed = true
    }

    Connections {
        target: Audio
        function onVolumeChanged() {
            if (root.osdArmed && Audio.ready && !Audio.muted && ShellState.panel === "")
                ShellState.showOsd("volume", Audio.volume, Audio.volume > 1.0 ? (Math.round(Audio.volume * 100) + "%") : "")
        }
        function onMutedChanged() {
            if (root.osdArmed && Audio.ready && ShellState.panel === "")
                ShellState.showOsd("volume", Audio.muted ? 0 : Audio.volume, Audio.muted ? "MUTED" : (Audio.volume > 1.0 ? (Math.round(Audio.volume * 100) + "%") : ""))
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
        Cava.depthActive = Depth.needsCava
    }

    Connections {
        target: Depth
        function onNeedsCavaChanged() { root.syncCava() }
    }

    Connections {
        target: ShellState
        function onPanelChanged() {
            root.syncCava()
            if (ShellState.panel === "") idleGcTimer.restart()
        }
        function onDashboardTabChanged() { root.syncCava() }
    }

    Timer { id: wpPickerUnload; interval: 260; onTriggered: { if (!ShellState.wallpaperPickerOpen) root.holdWallpaperPicker = false } }
    Timer { id: thPickerUnload; interval: 260; onTriggered: { if (!ShellState.themePickerOpen) root.holdThemePicker = false } }

    // Two-pass deferred V4 JS garbage collection strictly AFTER heavy overlays close
    // (pass 1 clears cyclic refs with finalizers; pass 2 120ms later reclaims them).
    Timer {
        id: idleGcTimer
        interval: Config.idleGcDelayMs
        onTriggered: {
            gc()
            idleGcPass2.restart()
        }
    }
    Timer {
        id: idleGcPass2
        interval: 120
        onTriggered: gc()
    }
    Connections {
        target: TaskMgr
        function onOpenChanged() { if (!TaskMgr.open) idleGcTimer.restart() }
    }
    Connections {
        target: ShellState
        function onLockedChanged() { if (!ShellState.locked) idleGcTimer.restart() }
        function onSettingsOpenChanged() {
            if (!ShellState.settingsOpen) {
                ThemeEngine.releasePreviewCaches()
                idleGcTimer.restart()
            }
        }
        function onWallpaperPickerOpenChanged() {
            if (ShellState.wallpaperPickerOpen) { wpPickerUnload.stop(); root.holdWallpaperPicker = true }
            else { wpPickerUnload.restart(); idleGcTimer.restart() }
        }
        function onThemePickerOpenChanged() {
            if (ShellState.themePickerOpen) { thPickerUnload.stop(); root.holdThemePicker = true }
            else { thPickerUnload.restart(); idleGcTimer.restart() }
        }
    }
    Connections {
        target: Depth
        function onEditModeChanged() { if (!Depth.editMode) idleGcTimer.restart() }
    }
    Connections {
        target: Compositor
        function onLayoutChanged(lay) {
            if (!ShellState.locked) ShellState.showOsd("layout", 1.0, lay)
        }
    }

    Component.onCompleted: {
        void Clipboard.loaded
        void ThemeEngine.loaded
        void PluginManager.loaded
        void Workspaces.all
        root.syncCava()
    }
    LazyLoader {
        active: ShellState.locked
        LockScreen {}
    }
    // Single-process aggressive LazyLoader: 0 QML/GPU memory when closed,
    // 0 duplicated Qt6/LLVM/Gallium/codec overhead when opened (~150+ MB saved!),
    // plus preview-cache trim + deferred V4 gc() returning pages to jemalloc.
    LazyLoader {
        active: TaskMgr.open
        TaskManager {}
    }
    LazyLoader {
        active: ShellState.settingsOpen
        SettingsWindow {}
    }
    LazyLoader {
        active: ShellState.wallpaperPickerOpen || root.holdWallpaperPicker
        WallpaperSelector { shown: ShellState.wallpaperPickerOpen }
    }
    LazyLoader {
        active: ShellState.themePickerOpen || root.holdThemePicker
        ThemeSelector { shown: ShellState.themePickerOpen }
    }
    LazyLoader {
        active: Screenshot.recording
        RecordingHud {}
    }
    LazyLoader {
        active: Screenshot.countdownSeconds > 0
        CountdownHud {}
    }
    LazyLoader {
        active: root.shotFlashActive
        PanelWindow {
            screen: ShellState.overlayScreen()
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "dotz-rec-flash"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            Rectangle {
                anchors.fill: parent
                color: Theme.white
                opacity: 0.42
                Component.onCompleted: { if (!Config.reducedMotion) opacity = 0 }
                Behavior on opacity {
                    enabled: !Config.reducedMotion
                    NumberAnimation { duration: 190; easing.type: Easing.OutQuad }
                }
            }
        }
    }

    // Native Hyprland GlobalShortcuts (zero subprocess spawn! Bind in Hyprland as:
    // bind = ..., global, dotz:toggleLauncher)
    GlobalShortcut {
        appid: "dotz"
        name: "toggleDashboard"
        description: "Toggle Hub dashboard"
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
        description: "Toggle standalone Task Manager"
        onPressed: ShellState.toggleTaskManager()
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleControlCenter"
        description: "Toggle Wi-Fi / Bluetooth Control Center"
        onPressed: ShellState.togglePanel("controlCenter")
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
        description: "Close active overlay"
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
        name: "toggleWallpaperPicker"
        description: "Toggle animated Wallpaper Selector"
        onPressed: ShellState.toggleWallpaperPicker()
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleThemePicker"
        description: "Toggle animated Theme Selector"
        onPressed: ShellState.toggleThemePicker()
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
    GlobalShortcut {
        appid: "dotz"
        name: "captureRegion"
        description: "Screenshot selected region (PNG)"
        onPressed: Screenshot.captureRegion()
    }
    GlobalShortcut {
        appid: "dotz"
        name: "captureScreen"
        description: "Screenshot full screen (PNG)"
        onPressed: Screenshot.captureScreen()
    }
    GlobalShortcut {
        appid: "dotz"
        name: "captureWindow"
        description: "Screenshot active window (PNG)"
        onPressed: Screenshot.captureWindow()
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleRecording"
        description: "Toggle 60fps screen recording"
        onPressed: Screenshot.toggleRecording()
    }
    GlobalShortcut {
        appid: "dotz"
        name: "toggleMicMute"
        description: "Toggle microphone mute"
        onPressed: {
            Audio.toggleMicMute()
            ShellState.showOsd("mic", Audio.micMuted ? 0 : Audio.micVolume, Audio.micMuted ? "MUTED" : "")
        }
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
            Notifs.notifySystem("DOTZ", "TEST ALERT", "Normal notification toast — hover to pause or click X.", 1)
            Notifs.notifySystem("ALERT", "WARNING!", "Urgent notification toast.", 2)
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
        function pasteNext(): void {
            Clipboard.pasteNext()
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
        function captureRegion(): void {
            Screenshot.captureRegion()
        }
        function captureScreen(): void {
            Screenshot.captureScreen()
        }
        function captureWindow(): void {
            Screenshot.captureWindow()
        }
        function toggleRecording(): void {
            Screenshot.toggleRecording()
        }
        function togglePauseRecording(): void {
            Screenshot.togglePauseRecording()
        }
        function toggleMicMute(): void {
            Audio.toggleMicMute()
            ShellState.showOsd("mic", Audio.micMuted ? 0 : Audio.micVolume, Audio.micMuted ? "MUTED" : "")
        }
        function nextPlayer(): void {
            Media.nextPlayer()
        }
        function toggleShuffle(): void {
            Media.toggleShuffle()
        }
        function cycleLoop(): void {
            Media.cycleLoop()
        }
        function muteApp(appName: string): void {
            Notifs.toggleMuteApp(appName)
        }
        function toggleControlCenter(): void {
            ShellState.togglePanel("controlCenter")
        }
        function listUiPlugins(): string {
            return JSON.stringify(PluginManager.listUiPluginsSummary())
        }
        function setUiPlugin(id: string): void {
            PluginManager.setUiPlugin(id)
        }
        function reloadPlugin(): void {
            PluginManager.reloadActivePlugin()
        }
    }
}
