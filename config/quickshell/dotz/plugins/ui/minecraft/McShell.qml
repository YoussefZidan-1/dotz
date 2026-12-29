import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.core.kit
import qs.core.behaviors
import "components"

// Config-Driven Dock & HUD Renderer for UI Skin Plugins (default: Minecraft Classic).
// ZERO hardcoded slot order: reads `PluginManager.activeLayout` (`left`, `center`, `right`),
// `PluginManager.activeBarStyle`, `PluginManager.activeSurface`, and `manifest.json` settings!
// Includes the live `media` (Now Playing) music widget with `McMediaPopup`!
Item {
    id: root

    readonly property string uiId: PluginManager.activeUiId
    readonly property bool autoHide: !!Config.get("bar.autoHide", false) || !!PluginManager.getSetting(uiId, "autoHide", false)
    readonly property bool showActiveTitle: !!PluginManager.getSetting(uiId, "showActiveTitle", PluginManager.barStyleVal("showActiveTitle", true))
    readonly property bool showXpBar: !!PluginManager.getSetting(uiId, "showXpBar", PluginManager.barStyleVal("showXpBar", true))
    readonly property bool showMediaWidget: !!PluginManager.getSetting(uiId, "showMediaWidget", true)
    readonly property bool advancementToasts: !!PluginManager.getSetting(uiId, "advancementToasts", true)
    readonly property string xpSource: String(PluginManager.getSetting(uiId, "xpSource", "cpu"))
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

    Variants {
        model: Quickshell.screens
        delegate: Component {
            PanelWindow {
                id: hudWin
                required property ShellScreen modelData
                screen: modelData
                anchors { bottom: true; left: true; right: true }
                implicitHeight: Math.round(138 * root.guiScale)
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.namespace: "dotz-minecraft-hotbar"
                // Single always-valid Region switched cleanly in-place when revealed/hidden
                mask: Region {
                    id: hotbarMask
                    item: autoHideCtrl.revealed ? hotbarPanelArea : edgeTrigger
                }

                // True KDE Plasma Auto-Hide Engine (proven Mania Bar pattern):
                // MouseArea edge strip guarantees wl_pointer.enter at fractional DPI;
                // passive HoverHandler directly on hotbarWrap stays true over all child slots!
                AutoHideController {
                    id: autoHideCtrl
                    enabled: root.autoHide
                    holdOpen: ShellState.panel !== ""
                    edgeHovered: edgeHoverProxy.hovered
                    panelHovered: hotbarHover.hovered || zoneHover.hovered
                    revealDelayMs: 90
                    hideDelayMs: 420
                    edgeTriggerPx: 8
                }

                QtObject {
                    id: edgeHoverProxy
                    property bool hovered: false
                }

                readonly property int activeWsId: Workspaces.activeId

                readonly property var _bat: UPower.displayDevice
                readonly property bool _hasBat: _bat !== null && _bat.isPresent && _bat.percentage >= 0
                readonly property real heartFraction: _hasBat ? Math.max(0, Math.min(1, _bat.percentage)) : Math.max(0, Math.min(1, 1.0 - (SysStats.cpu || 0)))
                readonly property real armorFraction: Math.max(0, Math.min(1, 1.0 - (SysStats.mem || 0)))
                readonly property real xpFraction: {
                    if (root.xpSource === "ram") return Math.max(0, Math.min(1, (SysStats.mem || 0)))
                    if (root.xpSource === "cpu") return Math.max(0, Math.min(1, (SysStats.cpu || 0)))
                    if (_hasBat) return Math.max(0, Math.min(1, _bat.percentage))
                    return Math.max(0, Math.min(1, 1.0 - (SysStats.mem || 0)))
                }
                readonly property int xpLevel: Math.round(xpFraction * 100)
                readonly property string wsStyle: String(Config.get("bar.workspaceStyle", "halfIcon"))

                function hasWindows(wsId) {
                    return Workspaces.hasWindows(wsId)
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

                // Full-width thin 8px bottom-edge trigger (MouseArea guarantees wl_pointer.enter on Wayland)
                Item {
                    id: edgeTrigger
                    z: 200
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: autoHideCtrl.edgeTriggerPx

                    Rectangle {
                        anchors.fill: parent
                        color: "transparent"
                    }

                    MouseArea {
                        id: edgeMouse
                        anchors.fill: parent
                        enabled: root.autoHide
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                        onContainsMouseChanged: edgeHoverProxy.hovered = containsMouse
                    }

                    // Subtle charging indicator while dwelling at the bottom edge
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 180
                        height: 2
                        color: Theme.gold
                        opacity: (root.autoHide && !autoHideCtrl.revealed && edgeMouse.containsMouse) ? 0.85 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                    }
                }

                // Bounded bottom hotbar hit area (lets ultrawide corner clicks pass through!)
                Item {
                    id: hotbarPanelArea
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(hudWin.width, Math.max(200, Math.round(hotbarWrap.implicitWidth * root.guiScale) + 28))
                    height: Math.min(hudWin.implicitHeight, Math.max(64, Math.round(hotbarWrap.implicitHeight * root.guiScale) + 16))
                    HoverHandler { id: zoneHover }
                }

                Column {
                    id: hotbarWrap
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4
                    scale: root.guiScale
                    transformOrigin: Item.Bottom
                    // Passive HoverHandler ON hotbarWrap itself stays true over ALL child MouseAreas/slots!
                    HoverHandler { id: hotbarHover }
                    transform: Translate {
                        y: autoHideCtrl.revealed ? 0 : (hudWin.implicitHeight + 12)
                        Behavior on y {
                            enabled: !Config.reducedMotion
                            NumberAnimation { duration: 190; easing.type: autoHideCtrl.revealed ? Easing.OutCubic : Easing.InCubic }
                        }
                    }

                    // Held-item style Active Window Title (or crisp Enchanted Tooltip when hovering Hearts / Armor / XP!)
                    readonly property string hudTipText: heartMouse.containsMouse
                        ? (hudWin._hasBat ? ("Battery  •  " + Math.round(hudWin.heartFraction * 100) + "%") : ("CPU Free  •  " + Math.round(hudWin.heartFraction * 100) + "%"))
                        : (armorMouse.containsMouse
                            ? ("RAM Free  •  " + Math.round(hudWin.armorFraction * 100) + "%  (" + SysStats.memText + ")")
                            : (xpMouse.containsMouse
                                ? ("XP (" + root.xpSource.toUpperCase() + ")  •  " + hudWin.xpLevel + "%")
                                : ""))

                    McTooltip {
                        visible: hotbarWrap.hudTipText.length > 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: hotbarWrap.hudTipText
                        bgColor: PluginManager.skinColor("tooltipBg", Qt.alpha(Theme.bgAlt, 0.94))
                        borderColor: PluginManager.skinColor("tooltipBorder", Theme.accent)
                    }

                    Rectangle {
                        visible: hotbarWrap.hudTipText.length === 0 && root.showActiveTitle && Workspaces.activeTitle.length > 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(560, titleLbl.implicitWidth + 16)
                        height: titleLbl.implicitHeight + 6
                        color: Qt.alpha(Theme.shadow, 0.52)
                        border.color: Qt.alpha(Theme.borderStrong, 0.65)
                        border.width: 1

                        Text {
                            id: titleLbl
                            anchors.centerIn: parent
                            width: Math.min(544, implicitWidth)
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: Workspaces.activeTitle
                            color: Theme.white
                            style: Text.Outline
                            styleColor: Theme.borderStrong
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 11
                            font.bold: true
                            textFormat: Text.PlainText
                        }
                    }

                    // Classic Survival HUD Row: Pixel Hearts (Health/Battery) & Armor (RAM Free)
                    Item {
                        visible: root.showXpBar
                        width: Math.max(300, Math.min(640, barRow.implicitWidth))
                        height: 11
                        anchors.horizontalCenter: parent.horizontalCenter

                        McPixelBar {
                            id: heartBar
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            kind: "heart"
                            value: hudWin.heartFraction
                            pulseLow: hudWin.heartFraction <= 0.2
                            iconSize: 10
                            iconGap: 1
                            MouseArea {
                                id: heartMouse
                                anchors.fill: parent
                                anchors.margins: -3
                                hoverEnabled: true
                                acceptedButtons: Qt.NoButton
                            }
                        }

                        McPixelBar {
                            id: armorBar
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            kind: "armor"
                            value: hudWin.armorFraction
                            fillColor: Theme.info
                            iconSize: 10
                            iconGap: 1
                            MouseArea {
                                id: armorMouse
                                anchors.fill: parent
                                anchors.margins: -3
                                hoverEnabled: true
                                acceptedButtons: Qt.NoButton
                            }
                        }
                    }

                    // Classic XP level bar (config-controlled!)
                    Item {
                        visible: root.showXpBar
                        width: Math.max(300, Math.min(640, barRow.implicitWidth))
                        height: 18
                        anchors.horizontalCenter: parent.horizontalCenter

                        MouseArea {
                            id: xpMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.NoButton
                        }

                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            height: 10; color: Theme.bgAlt; border.color: Theme.outline; border.width: 2

                            Rectangle {
                                x: 2; y: 2; height: parent.height - 4
                                width: Math.max(0, (parent.width - 4) * hudWin.xpFraction)
                                color: Theme.success
                                Rectangle {
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                    height: 2
                                    color: Qt.lighter(parent.color, 1.35)
                                }
                                Rectangle {
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                    height: 2
                                    color: Theme.successDeep
                                }
                            }
                            Row {
                                anchors.fill: parent; anchors.margins: 2
                                Repeater {
                                    model: 17
                                    Item { width: parent.width / 17; height: parent.height; Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Qt.rgba(0,0,0,0.4) } }
                                }
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 5
                            text: String(hudWin.xpLevel)
                            color: Theme.success
                            style: Text.Outline; styleColor: Theme.borderStrong
                            font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
                        }
                    }

                    // Main Theme-Reactive Config-Driven Dock Panel
                    McPanel {
                        width: Math.min(hudWin.width - 16, barRow.implicitWidth + 24)
                        height: 58
                        pad: 4
                        anchors.horizontalCenter: parent.horizontalCenter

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

                            // Live REC button directly inside the hotbar while recording!
                            Rectangle {
                                visible: Screenshot.recording
                                anchors.verticalCenter: parent.verticalCenter
                                width: mcRecRow.implicitWidth + 14
                                height: 42
                                color: Screenshot.recordingPaused ? Theme.secondaryDeep : Theme.danger
                                border.color: Theme.borderStrong
                                border.width: 2

                                Row {
                                    id: mcRecRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    Rectangle {
                                        width: 8; height: 8; radius: 4
                                        color: Theme.white
                                        anchors.verticalCenter: parent.verticalCenter
                                        SequentialAnimation on opacity {
                                            running: Screenshot.recording && !Screenshot.recordingPaused && !Config.reducedMotion
                                            loops: Animation.Infinite
                                            NumberAnimation { from: 1.0; to: 0.25; duration: 600 }
                                            NumberAnimation { from: 0.25; to: 1.0; duration: 600 }
                                        }
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: (Screenshot.recordingPaused ? "II " : "") + Screenshot.recordingTimeText
                                        color: Theme.white
                                        font.family: Theme.uiMonoFamily
                                        font.pixelSize: 10
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (m) => {
                                        if (m.button === Qt.RightButton) Screenshot.togglePauseRecording()
                                        else Screenshot.toggleRecording()
                                    }
                                }
                            }
                        }
                    }
                }

                // === Declarative Dock Widget Components ===
                Component {
                    id: wSeparator
                    Rectangle { width: 2; height: 34; color: Theme.gridLine }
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
                            color: ShellState.panel === "dashboard" ? Theme.warning : Theme.white
                            style: Text.Outline; styleColor: Theme.outline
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
                        DotzIcon { anchors.centerIn: parent; kind: "star"; size: 22; color: Theme.secondary }
                    }
                }

                Component {
                    id: wSettings
                    McSlot {
                        width: 42; height: 42
                        onClicked: ShellState.openSettings("plugins")
                        DotzIcon { anchors.centerIn: parent; kind: "gear"; size: 22; color: Theme.uiText }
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
                                readonly property string iconUrl: Workspaces.appIconFor(wsId)
                                readonly property var wsFlags: PluginManager.workspaceFlags(hudWin.wsStyle, iconUrl)
                                readonly property bool showIcon: wsFlags.showIcon
                                readonly property bool showNum: wsFlags.showNum
                                width: 42; height: 42
                                selected: hudWin.activeWsId === wsId
                                onClicked: Workspaces.focus(wsId)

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
                                    color: wsSlot.selected ? Theme.white : (hudWin.hasWindows(wsSlot.wsId) ? Theme.white : Qt.alpha(Theme.white, 0.72))
                                    style: Text.Outline
                                    styleColor: Theme.borderStrong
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
                        color: ShellState.panel === "mediaPopup" ? Theme.accent : Theme.track
                        border.color: ShellState.panel === "mediaPopup" ? Theme.white : Theme.outline
                        border.width: 2

                        Row {
                            id: mediaRow
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 12, implicitWidth)
                            spacing: 6

                            DotzEqBars {
                                width: implicitWidth
                                height: 14
                                playing: Media.playing
                                bars: 4
                                barWidth: 3
                                gap: 2
                                color: Theme.success
                                idleColor: Media.hasPlayer ? Theme.uiTextSub : Theme.textDim
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                width: Math.min(104, implicitWidth)
                                elide: Text.ElideRight
                                text: Media.hasPlayer ? (Media.title.length > 0 ? Media.title : "Playing") : "Music"
                                color: Media.playing ? Theme.warning : Theme.white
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
                                const act = PluginManager.mediaClickAction(m.button === Qt.RightButton, m.button === Qt.MiddleButton)
                                if (act === "soundTest") {
                                    if (ShellState.panel === "dashboard" && ShellState.dashboardTab === "media")
                                        ShellState.closePanel()
                                    else
                                        ShellState.openDashboardTab("media")
                                } else if (act === "toggle") {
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
                        DotzIcon { anchors.centerIn: parent; kind: Audio.muted ? "muted" : "volume"; size: 22; level: Audio.volume; color: Audio.muted ? Theme.danger : Theme.uiText }
                    }
                }

                Component {
                    id: wControl
                    McSlot {
                        width: 42; height: 42
                        selected: ShellState.panel === "controlCenter"
                        onClicked: ShellState.togglePanel("controlCenter")
                        DotzIcon { anchors.centerIn: parent; kind: "control"; size: 22; color: Theme.uiText }
                    }
                }

                Component {
                    id: wNotifs
                    McSlot {
                        width: 42; height: 42
                        selected: ShellState.panel === "notifications"
                        onClicked: ShellState.togglePanel("notifications")
                        DotzIcon { anchors.centerIn: parent; kind: "bell"; size: 22; color: Notifs.unreadCount > 0 ? Theme.secondary : Theme.uiText }
                        Rectangle {
                            visible: Notifs.unreadCount > 0
                            anchors.right: parent.right; anchors.top: parent.top
                            width: 12; height: 12; color: Theme.danger; border.color: Theme.outline; border.width: 1
                            Text { anchors.centerIn: parent; text: Notifs.unreadCount > 9 ? "+" : String(Notifs.unreadCount); color: Theme.onDanger; font.pixelSize: 8; font.bold: true }
                        }
                    }
                }

                Component {
                    id: wPower
                    McSlot {
                        width: 42; height: 42
                        selected: ShellState.panel === "power"
                        onClicked: ShellState.togglePower()
                        DotzIcon { anchors.centerIn: parent; kind: "power"; size: 22; color: Theme.danger }
                    }
                }

                Component {
                    id: wClock
                    Rectangle {
                        width: (Time.showSec ? 94 : 74) + (Time.ampm.length > 0 ? 22 : 0); height: 42
                        color: Theme.track; border.color: Theme.outline; border.width: 2
                        Column {
                            anchors.centerIn: parent; spacing: 1
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Time.timeDisplay
                                color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Qt.formatDate(Time.now, "MMM d").toUpperCase()
                                color: Theme.success; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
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

    // Hold timers so McOsd/McToasts fade/slide out smoothly before LazyLoader unmounts!
    property bool holdOsd: false
    property bool holdToasts: false
    Timer { id: osdHoldTimer; interval: Math.max(120, Config.overlayUnloadHoldMs); onTriggered: { if (!ShellState.osdVisible) root.holdOsd = false } }
    Timer { id: toastHoldTimer; interval: Math.max(160, Config.toastUnloadHoldMs); onTriggered: { if (Notifs.activeModel.count === 0) root.holdToasts = false } }
    Connections {
        target: ShellState
        function onOsdVisibleChanged() {
            if (ShellState.osdVisible) { osdHoldTimer.stop(); root.holdOsd = true }
            else osdHoldTimer.restart()
        }
    }
    Connections {
        target: Notifs.activeModel
        function onCountChanged() {
            if (Notifs.activeModel.count > 0) { toastHoldTimer.stop(); root.holdToasts = true }
            else toastHoldTimer.restart()
        }
    }

    // 100% Skin-native Overlays (ZERO Mania Drawers loaded!)
    LazyLoader { active: ShellState.osdVisible || root.holdOsd; McOsd {} }
    LazyLoader { active: root.advancementToasts && (Notifs.activeModel.count > 0 || root.holdToasts); McToasts {} }
    LazyLoader { active: ShellState.panel === "dashboard"; McHub {} }
    LazyLoader { active: ShellState.panel === "launcher"; McLauncher {} }
    LazyLoader { active: ShellState.panel === "mediaPopup"; McMediaPopup {} }
    LazyLoader { active: ShellState.panel === "trayMenu"; McTrayPopup {} }
    LazyLoader { active: ShellState.panel === "notifications"; McNotifications {} }
    LazyLoader { active: ShellState.panel === "power"; McPowerMenu {} }
    LazyLoader { active: Alarms.ringing; McAlarmRing {} }
    LazyLoader { active: ShellState.panel === "controlCenter"; McControlDrawer { hotbarHeight: Math.round(98 * root.guiScale); onCloseRequested: ShellState.closePanel() } }
}
