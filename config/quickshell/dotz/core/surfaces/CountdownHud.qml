import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.core.kit

// Skin-neutral on-screen Countdown HUD for timed screenshots (3 -> 2 -> 1).
// Dedicated namespace (`dotz-rec-countdown`) matched by `^dotz-rec-.*`
// so Hyprland's `no_screen_share = true` hides it from captures too!
// Click-through everywhere except the pill, so users can arrange windows.
PanelWindow {
    id: win

    screen: ShellState.overlayScreen()
    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-rec-countdown"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: card }

    DotzPanel {
        id: card
        anchors.centerIn: parent
        width: 176
        height: 156
        padding: 16

        Column {
            anchors.centerIn: parent
            spacing: 8

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: String(Math.max(1, Screenshot.countdownSeconds))
                color: Theme.secondary
                font.family: Theme.uiMonoFamily
                font.pixelSize: 64
                font.bold: true
                textFormat: Text.PlainText
            }

            DotzButton {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Cancel"
                compact: true
                variant: "danger"
                onClicked: Screenshot.cancelTimer()
            }
        }
    }
}
