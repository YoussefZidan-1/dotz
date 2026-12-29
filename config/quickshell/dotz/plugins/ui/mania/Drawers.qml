import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.theme

// Caelestia-style single unified overlay surface:
// All overlays (Launcher, NotificationCenter, MediaPopup, TrayPopup, PowerMenu,
// AlarmRing, Osd, NotificationLayer) share ONE single Wayland PanelWindow and
// ONE GPU buffer instead of allocating up to 8 separate 1080p surfaces.
// Dynamic Region masking keeps empty space 100% click-through!
PanelWindow {
    id: drawersWin

    required property bool showLauncher
    required property bool showOsd
    required property bool showNotifs
    required property bool showNotifCenter
    required property bool showMediaPopup
    required property bool showTrayPopup
    required property bool showPower
    required property bool showAlarm
    required property bool showControlCenter

    readonly property bool modalOpen: {
        const p = ShellState.panel
        return (showLauncher && p === "launcher")
            || (showNotifCenter && p === "notifications")
            || (showMediaPopup && p === "mediaPopup")
            || (showTrayPopup && p === "trayMenu")
            || (showPower && p === "power")
            || (showControlCenter && p === "controlCenter")
    }

    readonly property ShellScreen _stableScreen: Compositor.focusedScreen()
    property ShellScreen _pinnedScreen: null

    onModalOpenChanged: {
        if (modalOpen) _pinnedScreen = ShellState.screen ?? _stableScreen
        else _pinnedScreen = null
    }

    screen: (drawersWin.modalOpen && drawersWin._pinnedScreen)
        ? drawersWin._pinnedScreen
        : (drawersWin._stableScreen ?? Quickshell.screens[0] ?? null)
    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: Depth.editMode ? WlrLayer.Top : WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-drawers"
    WlrLayershell.keyboardFocus: (drawersWin.modalOpen || Alarms.ringing)
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    // Dynamic click-through input mask (Caelestia Drawers pattern)
    mask: drawersWin.modalOpen ? fullRegion : overlayRegion

    Region {
        id: fullRegion
        item: rootArea
    }

    Region {
        id: overlayRegion
        Region {
            item: (notifLoader.item && notifLoader.item.visible) ? notifLoader.item : emptyTarget
        }
        Region {
            item: (alarmLoader.item && alarmLoader.item.visible) ? alarmLoader.item.hitItem : emptyTarget
        }
    }

    Item {
        id: rootArea
        anchors.fill: parent

        Item {
            id: emptyTarget
            x: 0; y: 0; width: 0; height: 0
        }

        Loader {
            id: osdLoader
            z: 10
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Config.osdBottomMargin
            anchors.horizontalCenter: parent.horizontalCenter
            active: drawersWin.showOsd
            sourceComponent: Osd {}
        }

        Loader {
            id: notifLoader
            z: 20
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: Config.notifTopMargin
            anchors.rightMargin: Config.notifRightMargin
            active: drawersWin.showNotifs
            sourceComponent: NotificationLayer {}
        }

        Loader {
            id: alarmLoader
            z: 25
            anchors.top: parent.top
            anchors.topMargin: Config.alarmTopMargin
            anchors.left: parent.left
            anchors.right: parent.right
            height: 168
            active: drawersWin.showAlarm
            sourceComponent: AlarmRing {}
        }

        Loader {
            id: mediaPopupLoader
            z: 30
            anchors.fill: parent
            active: drawersWin.showMediaPopup
            sourceComponent: MediaPopup {}
        }

        Loader {
            id: trayPopupLoader
            z: 35
            anchors.fill: parent
            active: drawersWin.showTrayPopup
            sourceComponent: TrayPopup {}
        }

        Loader {
            id: notifCenterLoader
            z: 40
            anchors.fill: parent
            active: drawersWin.showNotifCenter
            sourceComponent: NotificationCenter {}
        }

        Loader {
            id: launcherLoader
            z: 50
            anchors.fill: parent
            active: drawersWin.showLauncher
            sourceComponent: Launcher {}
        }

        Loader {
            id: powerLoader
            z: 60
            anchors.fill: parent
            active: drawersWin.showPower
            sourceComponent: PowerMenu {}
        }

        Loader {
            id: controlCenterLoader
            z: 55
            anchors.fill: parent
            active: drawersWin.showControlCenter
            sourceComponent: ControlCenter {}
        }
    }
}
