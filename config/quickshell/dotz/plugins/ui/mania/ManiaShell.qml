import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.modules

// First-class Sonic Mania UI Shell Plugin!
// Now loaded identically to Minecraft Classic or any user plugin via
// `PluginManager.activeUiEntry` — dotz core (`shell.qml`) knows NOTHING
// about Mania Bar, Drawers, or hold timers!
Item {
    id: root

    property bool holdLauncher: false
    property bool holdOsd: false
    property bool holdNotifs: false
    property bool holdNotifCenter: false
    property bool holdMediaPopup: false
    property bool holdTrayPopup: false
    property bool holdPower: false
    property bool holdAlarm: false
    property bool holdControlCenter: false

    readonly property bool anyDrawerActive: (ShellState.panel === "launcher" || root.holdLauncher)
        || (ShellState.osdVisible || root.holdOsd)
        || (Notifs.activeModel.count > 0 || root.holdNotifs)
        || (ShellState.panel === "notifications" || root.holdNotifCenter)
        || (ShellState.panel === "mediaPopup" || root.holdMediaPopup)
        || (ShellState.panel === "trayMenu" || root.holdTrayPopup)
        || (ShellState.panel === "power" || root.holdPower)
        || (ShellState.panel === "controlCenter" || root.holdControlCenter)
        || (Alarms.ringing || root.holdAlarm)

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

        if (p === "controlCenter") { ccUnload.stop(); root.holdControlCenter = true }
        else if (root.holdControlCenter) { ccUnload.restart() }
    }

    Connections {
        target: ShellState
        function onPanelChanged() { root.updatePanelHolds() }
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
    Timer { id: ccUnload; interval: Config.overlayUnloadHoldMs; onTriggered: { if (ShellState.panel !== "controlCenter") root.holdControlCenter = false } }

    Component.onCompleted: {
        if (ShellState.panel !== "") root.updatePanelHolds()
        if (ShellState.osdVisible) root.holdOsd = true
        if (Notifs.activeModel.count > 0) root.holdNotifs = true
        if (Alarms.ringing) root.holdAlarm = true
    }

    // Sonic Mania Bar per monitor
    Variants {
        model: Quickshell.screens
        Bar {}
    }

    // Single unified Drawers overlay surface (lazy-loaded: 0 GPU buffers when idle!)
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
            showControlCenter: ShellState.panel === "controlCenter" || root.holdControlCenter
            showAlarm: Alarms.ringing || root.holdAlarm
        }
    }
}
