import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import "components"

// Authentic Minecraft Java "Game Menu" (Esc Pause Screen!) Power Menu!
PanelWindow {
    id: win
    screen: ShellState.overlayScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-mc-pause"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property string armedAction: ""

    function triggerConfirmed(action, label) {
        if (win.armedAction !== action) {
            win.armedAction = action
            confirmResetTimer.restart()
            return
        }
        confirmResetTimer.stop()
        win.armedAction = ""
        ShellState.closePanel()
        if (action === "logout") Compositor.exitSession()
        else ShellState.runPowerAction(action, label)
    }

    Timer {
        id: confirmResetTimer
        interval: 4000
        onTriggered: win.armedAction = ""
    }

    Component.onCompleted: keyScope.forceActiveFocus()

    Rectangle {
        anchors.fill: parent; color: Theme.scrim; opacity: 0.62
        MouseArea { anchors.fill: parent; onClicked: { win.armedAction = ""; ShellState.closePanel() } }
    }

    Item {
        id: keyScope
        anchors.fill: parent; focus: true
        Keys.onEscapePressed: {
            if (win.armedAction.length > 0) win.armedAction = ""
            else ShellState.closePanel()
        }

        Column {
            anchors.centerIn: parent
            width: 320
            spacing: 10

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                McPixelBlock { kind: "grass"; size: 22; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Game Menu"
                    color: Theme.white
                    font.family: Theme.uiMonoFamily; font.pixelSize: 19; font.bold: true
                    style: Text.Outline; styleColor: Theme.borderStrong
                }
            }

            Item { width: 1; height: 8 }

            McButton { width: parent.width; barHeight: 34; darkMode: true; text: "Back to Game"; onClicked: ShellState.closePanel() }

            Row {
                width: parent.width; spacing: 8
                McButton { width: (parent.width - 8) / 2; barHeight: 32; text: "Advancements"; onClicked: ShellState.togglePanel("notifications") }
                McButton { width: (parent.width - 8) / 2; barHeight: 32; text: "Statistics"; onClicked: { ShellState.closePanel(); ShellState.toggleTaskManager() } }
            }

            Row {
                width: parent.width; spacing: 8
                McButton { width: (parent.width - 8) / 2; barHeight: 32; text: "Options..."; onClicked: ShellState.togglePanel("controlCenter") }
                McButton { width: (parent.width - 8) / 2; barHeight: 32; text: "Settings..."; onClicked: { ShellState.closePanel(); ShellState.openSettings("themes") } }
            }

            Row {
                width: parent.width; spacing: 8
                McButton { width: (parent.width - 8) / 2; barHeight: 34; darkMode: true; text: "Lock"; onClicked: ShellState.lockScreen() }
                McButton { width: (parent.width - 8) / 2; barHeight: 34; darkMode: true; text: "Suspend"; onClicked: { ShellState.closePanel(); ShellState.runPowerAction("suspend", "SUSPEND") } }
            }

            Row {
                width: parent.width; spacing: 8
                McButton {
                    width: (parent.width - 8) / 2; barHeight: 34; darkMode: true
                    text: win.armedAction === "reboot" ? "Confirm Reboot?" : "Reboot"
                    onClicked: win.triggerConfirmed("reboot", "REBOOT")
                }
                McButton {
                    width: (parent.width - 8) / 2; barHeight: 34; darkMode: true
                    text: win.armedAction === "logout" ? "Confirm Logout?" : "Log Out"
                    onClicked: win.triggerConfirmed("logout", "LOG OUT")
                }
            }

            McButton {
                width: parent.width; barHeight: 34; darkMode: true
                text: win.armedAction === "poweroff" ? "Click Again to Power Off" : "Save and Quit (Power Off)"
                onClicked: win.triggerConfirmed("poweroff", "POWER OFF")
            }
        }
    }
}
