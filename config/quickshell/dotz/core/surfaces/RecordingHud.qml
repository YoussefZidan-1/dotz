import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.core.kit

// Skin-neutral floating Screen Recording HUD (shared across ALL UI plugins!).
// Dedicated Wayland surface (`dotz-rec-hud`) so Hyprland's `no_screen_share = true`
// layer rule hides ONLY this pill from screencopy / portal / OBS / Discord captures
// while keeping the desktop 100% visible.
// Lazy-loaded in shell.qml only when Screenshot.recording is true (0 B idle).
PanelWindow {
    id: win

    screen: ShellState.overlayScreen()
    anchors {
        top: true
        right: true
    }
    implicitWidth: pill.width + 24
    implicitHeight: pill.height + 24
    margins {
        top: 54
        right: 14
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-rec-hud"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: pill }

    Rectangle {
        id: pill
        anchors.centerIn: parent
        width: row.implicitWidth + 20
        height: 36
        radius: 18
        color: Qt.alpha(Theme.surface, 0.94)
        border.color: Screenshot.recordingPaused ? Theme.warning : Theme.danger
        border.width: 2

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 8

            // Pulsing REC indicator dot (static amber when paused)
            Rectangle {
                id: recDot
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                height: 10
                radius: 5
                color: Screenshot.recordingPaused ? Theme.warning : Theme.danger

                SequentialAnimation on opacity {
                    running: Screenshot.recording && !Screenshot.recordingPaused && !Config.reducedMotion
                    loops: Animation.Infinite
                    NumberAnimation { from: 1.0; to: 0.25; duration: 650; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.25; to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                }
            }

            // State + live MM:SS timer
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: (Screenshot.recordingPaused ? "PAUSED " : "REC ") + Screenshot.recordingTimeText
                color: Theme.uiText
                font.family: Theme.uiMonoFamily
                font.pixelSize: 11
                font.bold: true
                textFormat: Text.PlainText
            }

            // Pause / Resume button
            Rectangle {
                id: pauseBtn
                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 24
                radius: 12
                color: pauseMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceDeep
                border.color: Theme.border
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: Screenshot.recordingPaused ? "▶" : "‖"
                    color: Screenshot.recordingPaused ? Theme.success : Theme.warning
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                    font.bold: true
                }

                MouseArea {
                    id: pauseMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Screenshot.togglePauseRecording()
                }
            }

            // Stop & Save button
            Rectangle {
                id: stopBtn
                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 24
                radius: 12
                color: stopMouse.containsMouse ? Theme.danger : Theme.dangerDeep
                border.color: Theme.danger
                border.width: 1

                Rectangle {
                    anchors.centerIn: parent
                    width: 8
                    height: 8
                    radius: 1.5
                    color: Theme.onDanger
                }

                MouseArea {
                    id: stopMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Screenshot.toggleRecording()
                }
            }
        }
    }
}
