import QtQuick
import qs.theme
import qs.services
import qs.core.kit

// Skin-neutral Clock, Alarms & Stopwatch surface powered by core/kit.
Item {
    id: root

    property int newHour: Time.now.getHours()
    property int newMin: (Time.now.getMinutes() + 5) % 60

    implicitWidth: 460
    implicitHeight: mainCol.implicitHeight

    function fmtSw(ms) {
        const total = Math.max(0, Math.floor((ms || 0) / 1000))
        const m = Math.floor(total / 60)
        const s = total % 60
        const t = Math.floor(((ms || 0) % 1000) / 100)
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s + "." + t
    }

    Column {
        id: mainCol
        width: parent.width
        spacing: 12

        // Live Clock card
        DotzCard {
            width: parent.width
            padding: 16
            Column {
                width: parent.width
                spacing: 6
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Time.timeDisplay
                    color: Theme.uiText
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 38
                    font.bold: true
                    textFormat: Text.PlainText
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Time.dateLong
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    DotzButton {
                        text: Time.use24h ? "24H" : "12H"
                        compact: true
                        active: true
                        onClicked: Time.toggle24h()
                    }
                    DotzButton {
                        text: Time.showSec ? "Seconds: ON" : "Seconds: OFF"
                        compact: true
                        onClicked: Time.toggleSec()
                    }
                }
            }
        }

        // Stopwatch card
        DotzCard {
            width: parent.width
            padding: 12
            Row {
                width: parent.width
                spacing: 10
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.fmtSw(Pomodoro.swElapsedMs)
                    color: Theme.uiText
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 18
                    font.bold: true
                }
                Item { width: Math.max(8, parent.width - 280); height: 1 }
                DotzButton { text: Pomodoro.swRunning ? "Stop" : "Start"; compact: true; variant: "primary"; onClicked: Pomodoro.swToggle() }
                DotzButton { text: "Reset"; compact: true; onClicked: Pomodoro.swReset() }
            }
        }

        // Alarms card
        DotzCard {
            width: parent.width
            padding: 12
            Column {
                width: parent.width
                spacing: 8

                Flow {
                    width: parent.width
                    spacing: 6
                    DotzButton { text: "H-"; compact: true; onClicked: root.newHour = (root.newHour + 23) % 24 }
                    DotzBadge { text: Alarms.pad2(root.newHour) + ":" + Alarms.pad2(root.newMin); tone: "accent" }
                    DotzButton { text: "H+"; compact: true; onClicked: root.newHour = (root.newHour + 1) % 24 }
                    DotzButton { text: "M+5"; compact: true; onClicked: root.newMin = (root.newMin + 5) % 60 }
                    DotzButton {
                        text: "+ Alarm"
                        compact: true
                        variant: "primary"
                        onClicked: Alarms.addAlarm(root.newHour, root.newMin, "Alarm")
                    }
                }

                Text {
                    visible: Alarms.model.count === 0
                    text: "No alarms set."
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                }

                Repeater {
                    model: Alarms.model
                    Rectangle {
                        required property var model
                        width: parent.width
                        height: 36
                        radius: 6
                        color: Theme.surface
                        border.color: model.enabled ? Theme.accent : Theme.border
                        border.width: 1

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Alarms.pad2(model.hour) + ":" + Alarms.pad2(model.minute)
                                color: Theme.uiText
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 13
                                font.bold: true
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(40, parent.width - 170)
                                elide: Text.ElideRight
                                text: model.label || "Alarm"
                                color: Theme.uiTextSub
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 11
                            }
                            DotzToggle {
                                anchors.verticalCenter: parent.verticalCenter
                                checked: !!model.enabled
                                onToggled: Alarms.toggleAlarm(model.id)
                            }
                            DotzButton {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "×"
                                compact: true
                                variant: "danger"
                                onClicked: Alarms.removeAlarm(model.id)
                            }
                        }
                    }
                }
            }
        }
    }
}
