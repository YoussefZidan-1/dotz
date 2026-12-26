import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components
import "components"

// Config-Driven Dock & HUD Renderer for UI Skin Plugins (default: Minecraft Classic).
// ZERO hardcoded slot order: reads `PluginManager.activeLayout` (`left`, `center`, `right`),
// `PluginManager.activeBarStyle`, `PluginManager.activeSurface`, and `manifest.json` settings!
// Includes the live `media` (Now Playing) music widget with `McMediaPopup`!
Item {
    id: root
    property bool controlOpen: false

    readonly property string uiId: PluginManager.activeUiId
    readonly property bool autoHide: !!Config.get("bar.autoHide", false) || !!PluginManager.getSetting(uiId, "autoHide", false)
    readonly property bool showActiveTitle: !!PluginManager.getSetting(uiId, "showActiveTitle", PluginManager.barStyleVal("showActiveTitle", true))
    readonly property bool showXpBar: !!PluginManager.getSetting(uiId, "showXpBar", PluginManager.barStyleVal("showXpBar", true))
    readonly property bool showMediaWidget: !!PluginManager.getSetting(uiId, "showMediaWidget", true)
    readonly property bool advancementToasts: !!PluginManager.getSetting(uiId, "advancementToasts", true)
    readonly property string xpSource: String(PluginManager.getSetting(uiId, "xpSource", "battery"))
    readonly property int slotCount: Math.max(5, Math.min(10, Math.round(Number(PluginManager.getSetting(uiId, "slotCount", 9)) || 9)))
    readonly property real guiScale: Math.max(0.8, Math.min(1.25, (Number(PluginManager.getSetting(uiId, "barScale", 100)) || 100) / 100.0))

    // Flattened dock widget ID list straight from active UI plugin's manifest.json (or user override!)
    readonly property var dockItems: {
        const l = PluginManager.activeLayout
        const out = []
        const parts = [l.left || [], l.center || [], l.right || []]
        for (let p = 0; p < parts.length; p++) {
            const arr = parts[p]
            for (let i = 0; i < arr.length; i++) {
                const id = String(arr[i] || "")
                if (id === "media" && !root.showMediaWidget) continue
                out.push(id)
            }
        }
        return out
    }

    // App class -> icon lookup for live workspace hotbar slot icons!
    readonly property var appIconMap: {
        const map = ({})
        const list = DesktopEntries.applications ? DesktopEntries.applications.values : []
        for (let i = 0; i < list.length; i++) {
            const e = list[i]
            if (!e || !e.icon) continue
            if (e.id) map[String(e.id).toLowerCase()] = String(e.icon)
            if (e.startupClass) map[String(e.startupClass).toLowerCase()] = String(e.icon)
            if (e.name) map[String(e.name).toLowerCase()] = String(e.icon)
        }
        return map
    }

    function wsAppIcon(wsId) {
        const tls = Hyprland.toplevels ? Hyprland.toplevels.values : []
        for (let i = 0; i < tls.length; i++) {
            const t = tls[i]
            if (t && t.workspace && t.workspace.id === wsId) {
                const cls = String((t.lastIpcObject && t.lastIpcObject.class) || "").toLowerCase()
                if (cls && root.appIconMap[cls]) return Quickshell.iconPath(root.appIconMap[cls], "")
                for (const k in root.appIconMap) {
                    if (cls && k.indexOf(cls) === 0) return Quickshell.iconPath(root.appIconMap[k], "")
                }
                return Quickshell.iconPath(cls, "")
            }
        }
        return ""
    }

    function activeWindowTitle() {
        const t = Hyprland.activeToplevel
        return (t && t.title) ? String(t.title) : ""
    }

    Variants {
        model: Quickshell.screens
        delegate: Component {
            PanelWindow {
                id: hudWin
                required property ShellScreen modelData
                screen: modelData
                anchors { bottom: true; left: true; right: true }
                implicitHeight: Math.round(122 * root.guiScale)
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.namespace: "dotz-minecraft-hotbar"
                mask: Region { item: hotbarHoverSensor }

                property bool peekOpen: false
                readonly property bool revealed: !root.autoHide || peekOpen || root.controlOpen || ShellState.panel !== ""

                readonly property int activeWsId: {
                    const m = Hyprland.focusedMonitor
                    if (m && m.activeWorkspace) return m.activeWorkspace.id
                    return 1
                }
                onActiveWsIdChanged: {
                    if (root.autoHide) {
                        hudWin.peekOpen = true
                        wsPeekTimer.restart()
                    }
                }
                Timer {
                    id: wsPeekTimer
                    interval: 1800
                    onTriggered: { if (!sensorMouse.containsMouse && !root.controlOpen) hudWin.peekOpen = false }
                }

                readonly property real xpFraction: {
                    if (root.xpSource === "ram") return Math.max(0, Math.min(1, (SysStats.mem || 0)))
                    if (root.xpSource === "cpu") return Math.max(0, Math.min(1, (SysStats.cpu || 0)))
                    const bat = UPower.displayDevice
                    if (bat && bat.isPresent && bat.percentage >= 0) return Math.max(0, Math.min(1, bat.percentage))
                    return Math.max(0, Math.min(1, 1.0 - (SysStats.mem || 0)))
                }
                readonly property int xpLevel: Math.round(xpFraction * 100)
                readonly property string wsStyle: String(Config.get("bar.workspaceStyle", "halfIcon"))

                function hasWindows(wsId) {
                    const list = Hyprland.workspaces ? Hyprland.workspaces.values : []
                    for (let i = 0; i < list.length; i++) {
                        if (list[i].id === wsId) return true
                    }
                    return false
                }

                function componentFor(widgetId) {
                    switch (widgetId) {
                        case "hub": return wHub
                        case "launcher": return wLauncher
                        case "settings": return wSettings
                        case "workspaces": return wWorkspaces
                        case "media": return wMedia
                        case "volume": return wVolume
                        case "control": return wControl
                        case "notifications": return wNotifs
                        case "clock": return wClock
                        case "power": return wPower
                        case "separator": return wSeparator
                        default: return null
                    }
                }

                // Bottom edge hover sensor (reveals dock when auto-hidden!)
                Item {
                    id: hotbarHoverSensor
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(hudWin.width, hotbarWrap.width * root.guiScale + 24)
                    height: hudWin.revealed ? hudWin.height : 8

                    MouseArea {
                        id: sensorMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                        onEntered: { wsPeekTimer.stop(); hudWin.peekOpen = true }
                        onExited: if (root.autoHide) wsPeekTimer.restart()
                    }
                }

                Column {
                    id: hotbarWrap
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4
                    scale: root.guiScale
                    transformOrigin: Item.Bottom
                    transform: Translate {
                        y: hudWin.revealed ? 0 : (hotbarWrap.height * root.guiScale + 14)
                        Behavior on y {
                            enabled: !Config.reducedMotion
                            NumberAnimation { duration: 190; easing.type: hudWin.revealed ? Easing.OutCubic : Easing.InCubic }
                        }
                    }

                    // Held-item style Active Window Title above the XP bar!
                    Text {
                        visible: root.showActiveTitle && root.activeWindowTitle().length > 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(540, Math.max(120, implicitWidth))
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: root.activeWindowTitle()
                        color: "#FFFFFF"
                        style: Text.Raised
                        styleColor: "#222222"
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 11
                        font.bold: true
                    }

                    // Classic XP level bar (config-controlled!)
                    Item {
                        visible: root.showXpBar
                        width: Math.max(300, Math.min(640, barRow.implicitWidth))
                        height: 15
                        anchors.horizontalCenter: parent.horizontalCenter

                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            height: 8; color: "#222222"; border.color: "#000000"; border.width: 2

                            Rectangle {
                                x: 2; y: 2; height: parent.height - 4
                                width: Math.max(0, (parent.width - 4) * hudWin.xpFraction)
                                color: root.xpSource === "cpu" ? "#55FFFF" : (root.xpSource === "ram" ? "#FFFF55" : "#80FF20")
                                Rectangle {
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                    height: 2
                                    color: root.xpSource === "cpu" ? "#2A8F99" : (root.xpSource === "ram" ? "#B89818" : "#3C8527")
                                }
                            }
                            Row {
                                anchors.fill: parent; anchors.margins: 2
                                Repeater {
                                    model: 17
                                    Item { width: parent.width / 17; height: parent.height; Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Qt.rgba(0,0,0,0.35) } }
                                }
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                            text: String(hudWin.xpLevel)
                            color: root.xpSource === "cpu" ? "#55FFFF" : (root.xpSource === "ram" ? "#FFFF55" : "#80FF20")
                            style: Text.Outline; styleColor: "#000000"
                            font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                        }
                    }

                    // Main Config-Driven Dock Panel
                    McPanel {
                        width: Math.min(hudWin.width - 16, barRow.implicitWidth + 24)
                        height: 58
                        pad: 4
                        anchors.horizontalCenter: parent.horizontalCenter
                        faceColor: PluginManager.skinColor("panelFace", "#C6C6C6")
                        lightBevel: PluginManager.skinColor("lightBevel", "#FFFFFF")
                        darkBevel: PluginManager.skinColor("darkBevel", "#555555")
                        outlineColor: PluginManager.skinColor("outline", "#1E1E1E")

                        Row {
                            id: barRow
                            anchors.centerIn: parent
                            spacing: 4

                            Repeater {
                                model: root.dockItems
                                Loader {
                                    required property string modelData
                                    anchors.verticalCenter: parent.verticalCenter
                                    sourceComponent: hudWin.componentFor(modelData)
                                }
                            }
                        }
                    }
                }

                // === Declarative Dock Widget Components ===
                Component {
                    id: wSeparator
                    Rectangle { width: 2; height: 34; color: PluginManager.skinColor("darkBevel", "#555555") }
                }

                Component {
                    id: wHub
                    McSlot {
                        width: 42; height: 42
                        selected: ShellState.panel === "dashboard"
                        onClicked: ShellState.togglePanel("dashboard")
                        Text {
                            anchors.centerIn: parent
                            text: "☰"
                            color: ShellState.panel === "dashboard" ? "#FFFF55" : "#FFFFFF"
                            style: Text.Outline; styleColor: "#1E1E1E"
                            font.family: Theme.uiMonoFamily; font.pixelSize: 18; font.bold: true
                        }
                    }
                }

                Component {
                    id: wLauncher
                    McSlot {
                        width: 42; height: 42
                        selected: ShellState.panel === "launcher"
                        onClicked: ShellState.toggleLauncherMode("")
                        PixelIcon { anchors.centerIn: parent; kind: "star"; size: 22 }
                    }
                }

                Component {
                    id: wSettings
                    McSlot {
                        width: 42; height: 42
                        onClicked: ShellState.openSettings("plugins")
                        PixelIcon { anchors.centerIn: parent; kind: "gear"; size: 22 }
                    }
                }

                Component {
                    id: wWorkspaces
                    Row {
                        spacing: 4
                        Repeater {
                            model: root.slotCount
                            McSlot {
                                id: wsSlot
                                required property int index
                                readonly property int wsId: index + 1
                                readonly property string iconUrl: root.wsAppIcon(wsId)
                                readonly property bool showIcon: iconUrl.length > 0 && (hudWin.wsStyle === "icon" || hudWin.wsStyle === "halfIcon" || hudWin.wsStyle === "numberIcon")
                                readonly property bool showNum: !showIcon || hudWin.wsStyle === "number" || hudWin.wsStyle === "halfIcon" || hudWin.wsStyle === "numberIcon"
                                width: 42; height: 42
                                selected: hudWin.activeWsId === wsId
                                onClicked: Compositor.focusWorkspace(wsId)

                                IconImage {
                                    visible: wsSlot.showIcon
                                    anchors.centerIn: parent
                                    source: wsSlot.showIcon ? wsSlot.iconUrl : ""
                                    implicitSize: hudWin.wsStyle === "icon" ? 26 : 22
                                    opacity: wsSlot.selected ? 1.0 : 0.85
                                }
                                Text {
                                    visible: wsSlot.showNum
                                    anchors.centerIn: wsSlot.showIcon ? undefined : parent
                                    anchors.right: wsSlot.showIcon ? parent.right : undefined
                                    anchors.bottom: wsSlot.showIcon ? parent.bottom : undefined
                                    text: String(wsSlot.wsId)
                                    color: wsSlot.selected ? "#FFFFFF" : (hudWin.hasWindows(wsSlot.wsId) ? "#E8E8E8" : "#555555")
                                    style: wsSlot.showIcon ? Text.Outline : Text.Normal
                                    styleColor: "#000000"
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: wsSlot.showIcon ? 10 : (wsSlot.selected ? 16 : 13)
                                    font.bold: true
                                }
                            }
                        }
                    }
                }

                // Live Music / Now Playing widget right inside the dock!
                Component {
                    id: wMedia
                    Rectangle {
                        width: Math.min(156, Math.max(96, mediaRow.implicitWidth + 16))
                        height: 42
                        color: ShellState.panel === "mediaPopup" ? "#6B74B8" : "#404040"
                        border.color: ShellState.panel === "mediaPopup" ? "#FFFFFF" : "#1E1E1E"
                        border.width: 2

                        Row {
                            id: mediaRow
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 12, implicitWidth)
                            spacing: 6

                            EqBars {
                                width: implicitWidth
                                height: 14
                                playing: Media.playing
                                bars: 4
                                barWidth: 3
                                gap: 2
                                color: "#80FF20"
                                idleColor: Media.hasPlayer ? "#CCCCCC" : "#666666"
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                width: Math.min(104, implicitWidth)
                                elide: Text.ElideRight
                                text: Media.hasPlayer ? (Media.title.length > 0 ? Media.title : "Playing") : "Music"
                                color: Media.playing ? "#FFFF55" : "#FFFFFF"
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 10
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (m) => {
                                if (m.button === Qt.RightButton) {
                                    if (ShellState.panel === "dashboard" && ShellState.dashboardTab === "media")
                                        ShellState.closePanel()
                                    else
                                        ShellState.openDashboardTab("media")
                                } else if (m.button === Qt.MiddleButton) {
                                    Media.toggle()
                                } else {
                                    ShellState.togglePanel("mediaPopup")
                                }
                            }
                        }
                    }
                }

                Component {
                    id: wVolume
                    McSlot {
                        width: 42; height: 42
                        onClicked: Audio.toggleMute()
                        PixelIcon { anchors.centerIn: parent; kind: Audio.muted ? "muted" : "speaker"; size: 22; level: Audio.volume }
                    }
                }

                Component {
                    id: wControl
                    McSlot {
                        width: 42; height: 42
                        selected: root.controlOpen
                        onClicked: root.controlOpen = !root.controlOpen
                        PixelIcon { anchors.centerIn: parent; kind: "control"; size: 22 }
                    }
                }

                Component {
                    id: wNotifs
                    McSlot {
                        width: 42; height: 42
                        selected: ShellState.panel === "notifications"
                        onClicked: ShellState.togglePanel("notifications")
                        PixelIcon { anchors.centerIn: parent; kind: "bell"; size: 22 }
                        Rectangle {
                            visible: Notifs.unreadCount > 0
                            anchors.right: parent.right; anchors.top: parent.top
                            width: 12; height: 12; color: "#CC2B2B"; border.color: "#1E1E1E"; border.width: 1
                            Text { anchors.centerIn: parent; text: Notifs.unreadCount > 9 ? "+" : String(Notifs.unreadCount); color: "#FFFFFF"; font.pixelSize: 8; font.bold: true }
                        }
                    }
                }

                Component {
                    id: wPower
                    McSlot {
                        width: 42; height: 42
                        selected: ShellState.panel === "power"
                        onClicked: ShellState.togglePower()
                        PixelIcon { anchors.centerIn: parent; kind: "power"; size: 22 }
                    }
                }

                Component {
                    id: wClock
                    Rectangle {
                        width: (Time.showSec ? 94 : 74) + (Time.ampm.length > 0 ? 22 : 0); height: 42
                        color: "#404040"; border.color: "#1E1E1E"; border.width: 2
                        Column {
                            anchors.centerIn: parent; spacing: 1
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Time.timeDisplay
                                color: "#FFFFFF"; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Qt.formatDate(Time.now, "MMM d").toUpperCase()
                                color: "#80FF20"; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ShellState.openDashboardTab("clock")
                        }
                    }
                }
            }
        }
    }

    // 100% Skin-native Overlays (ZERO Mania Drawers loaded!)
    LazyLoader { active: ShellState.osdVisible; McOsd {} }
    LazyLoader { active: root.advancementToasts && Notifs.activeModel.count > 0; McToasts {} }
    LazyLoader { active: ShellState.panel === "dashboard"; McHub {} }
    LazyLoader { active: ShellState.panel === "launcher"; McLauncher {} }
    LazyLoader { active: ShellState.panel === "mediaPopup"; McMediaPopup {} }
    LazyLoader { active: ShellState.panel === "notifications"; McNotifications {} }
    LazyLoader { active: ShellState.panel === "power"; McPowerMenu {} }
    LazyLoader { active: root.controlOpen; McControlDrawer { onCloseRequested: root.controlOpen = false } }
}
