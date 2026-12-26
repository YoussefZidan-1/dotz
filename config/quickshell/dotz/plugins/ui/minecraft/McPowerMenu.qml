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

    Component.onCompleted: keyScope.forceActiveFocus()

    Rectangle {
        anchors.fill: parent; color: "#000000"; opacity: 0.62
        MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }
    }

    Item {
        id: keyScope
        anchors.fill: parent; focus: true
        Keys.onEscapePressed: ShellState.closePanel()

        Column {
            anchors.centerIn: parent
            width: 320
            spacing: 10

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Game Menu"
                color: "#FFFFFF"
                font.family: Theme.uiMonoFamily; font.pixelSize: 18; font.bold: true
                style: Text.Raised; styleColor: "#3F3F3F"
            }

            Item { width: 1; height: 8 }

            McButton { width: parent.width; barHeight: 34; darkMode: true; text: "Back to Game"; onClicked: ShellState.closePanel() }

            Row {
                width: parent.width; spacing: 8
                McButton { width: (parent.width - 8) / 2; barHeight: 34; darkMode: true; text: "Lock"; onClicked: ShellState.lockScreen() }
                McButton { width: (parent.width - 8) / 2; barHeight: 34; darkMode: true; text: "Suspend"; onClicked: { ShellState.closePanel(); Quickshell.execDetached(["systemctl", "suspend"]) } }
            }

            Row {
                width: parent.width; spacing: 8
                McButton { width: (parent.width - 8) / 2; barHeight: 34; darkMode: true; text: "Reboot"; onClicked: Quickshell.execDetached(["systemctl", "reboot"]) }
                McButton { width: (parent.width - 8) / 2; barHeight: 34; darkMode: true; text: "Log Out"; onClicked: Compositor.exitSession() }
            }

            McButton {
                width: parent.width; barHeight: 34; darkMode: true
                text: "Save and Quit (Power Off)"
                onClicked: Quickshell.execDetached(["systemctl", "poweroff"])
            }
        }
    }
}
