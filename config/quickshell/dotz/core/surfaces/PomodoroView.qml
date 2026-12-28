import QtQuick
import qs.theme
import qs.services
import qs.core.kit

// Skin-neutral Pomodoro focus timer surface powered by core/kit.
Item {
    id: root

    implicitWidth: 420
    implicitHeight: mainCol.implicitHeight

    Column {
        id: mainCol
        width: parent.width
        spacing: 14

        Flow {
            width: parent.width
            spacing: 8
            DotzButton {
                text: "Focus"
                compact: true
                active: Pomodoro.mode === "focus"
                variant: Pomodoro.mode === "focus" ? "primary" : "default"
                onClicked: Pomodoro.setMode("focus")
            }
            DotzButton {
                text: "Short Break"
                compact: true
                active: Pomodoro.mode === "short"
                variant: Pomodoro.mode === "short" ? "primary" : "default"
                onClicked: Pomodoro.setMode("short")
            }
            DotzButton {
                text: "Long Break"
                compact: true
                active: Pomodoro.mode === "long"
                variant: Pomodoro.mode === "long" ? "primary" : "default"
                onClicked: Pomodoro.setMode("long")
            }
        }

        DotzCard {
            width: parent.width
            padding: 20

            Column {
                width: parent.width
                spacing: 12

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Pomodoro.modeLabel
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                    font.bold: true
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Pomodoro.timeText
                    color: Theme.uiText
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 44
                    font.bold: true
                    textFormat: Text.PlainText
                }

                DotzMeter {
                    width: parent.width
                    height: 10
                    value: Pomodoro.progress
                    color: Pomodoro.mode === "focus" ? Theme.accent : Theme.success
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    DotzButton { text: "-1m"; compact: true; onClicked: Pomodoro.adjustMinutes(-1) }
                    DotzButton {
                        text: Pomodoro.running ? "Pause" : "Start"
                        variant: "primary"
                        onClicked: Pomodoro.toggle()
                    }
                    DotzButton { text: "Reset"; onClicked: Pomodoro.reset() }
                    DotzButton { text: "+1m"; compact: true; onClicked: Pomodoro.adjustMinutes(1) }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Completed sessions: " + Pomodoro.completedSessions
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                }
            }
        }
    }
}
