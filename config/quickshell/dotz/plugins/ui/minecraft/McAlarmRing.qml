import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.core.kit
import "components"

// Authentic Minecraft Alarm Ringing overlay (mirrors Mania AlarmRing.qml).
PanelWindow {
    id: win
    screen: ShellState.overlayScreen()
    anchors { top: true; left: true; right: true }
    implicitHeight: 164
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-mc-alarm"
    WlrLayershell.keyboardFocus: Alarms.ringing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: Region { item: panel }

    property real shakeX: 0

    SequentialAnimation {
        loops: Animation.Infinite
        running: Alarms.ringing && !Config.reducedMotion
        NumberAnimation { target: win; property: "shakeX"; to: -4; duration: 60 }
        NumberAnimation { target: win; property: "shakeX"; to: 4; duration: 60 }
        NumberAnimation { target: win; property: "shakeX"; to: -3; duration: 60 }
        NumberAnimation { target: win; property: "shakeX"; to: 0; duration: 60 }
        PauseAnimation { duration: 480 }
    }

    Component.onCompleted: keyScope.forceActiveFocus()

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Alarms.stopRinging()
        Keys.onSpacePressed: Alarms.stopRinging()

        McPanel {
            id: panel
            width: Math.min(420, parent.width - 32)
            height: 126
            anchors.top: parent.top
            anchors.topMargin: 16
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: win.shakeX
            pad: 12

            Column {
                anchors.fill: parent
                spacing: 10

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    DotzIcon {
                        kind: "bell"
                        size: 28
                        color: Theme.secondary
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            text: Alarms.ringLabel || "Alarm!"
                            textFormat: Text.PlainText
                            color: Theme.uiText
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 15
                            font.bold: true
                        }
                        Text {
                            text: Alarms.ringTime || Time.timeDisplay
                            textFormat: Text.PlainText
                            color: Theme.gold
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 12
                            font.bold: true
                        }
                    }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    McButton {
                        minWidth: 132; barHeight: 30; fontSize: 11
                        text: "Snooze 5m"
                        onClicked: Alarms.snooze(5)
                    }
                    McButton {
                        minWidth: 132; barHeight: 30; fontSize: 11; darkMode: true
                        text: "Stop Alarm"
                        onClicked: Alarms.stopRinging()
                    }
                }
            }
        }
    }
}
