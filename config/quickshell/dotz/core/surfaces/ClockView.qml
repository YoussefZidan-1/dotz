import QtQuick
import qs.theme
import qs.services
import qs.core.kit

// Skin-neutral Clock, Alarms & Stopwatch surface powered by core/kit.
Item {
    id: root

    property int newHour: (Time.now.getHours() + (Time.now.getMinutes() + 5 >= 60 ? 1 : 0)) % 24
    property int newMin: (Time.now.getMinutes() + 5) % 60
    property real swNowMs: Date.now()
    readonly property real liveSwMs: Pomodoro.swRunning
        ? Math.max(0, Pomodoro.swBaseMs + (root.swNowMs - Pomodoro.swStartMs))
        : Pomodoro.swElapsedMs

    implicitWidth: 460
    implicitHeight: mainCol.implicitHeight

    Timer {
        interval: 50
        repeat: true
        running: root.visible && Pomodoro.swRunning
        onTriggered: root.swNowMs = Date.now()
    }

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

        // Stopwatch card (live 50ms updates while running!)
        DotzCard {
            width: parent.width
            padding: 12
            Item {
                width: parent.width
                height: Math.max(swLbl.implicitHeight, swBtns.implicitHeight)
                Text {
                    id: swLbl
                    anchors.left: parent.left
                    anchors.right: swBtns.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.fmtSw(root.liveSwMs)
                    color: Theme.uiText
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 18
                    font.bold: true
                    textFormat: Text.PlainText
                }
                Row {
                    id: swBtns
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    DotzButton {
                        text: Pomodoro.swRunning ? "Stop" : "Start"
                        compact: true
                        variant: "primary"
                        onClicked: {
                            root.swNowMs = Date.now()
                            Pomodoro.swToggle()
                        }
                    }
                    DotzButton {
                        text: "Reset"
                        compact: true
                        onClicked: {
                            root.swNowMs = Date.now()
                            Pomodoro.swReset()
                        }
                    }
                }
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
                        id: alRow
                        required property int id
                        required property int hour
                        required property int minute
                        required property string label
                        required property bool enabled
                        width: parent.width
                        height: 36
                        radius: Theme.radius > 0 ? 6 : 0
                        color: Theme.surface
                        border.color: alRow.enabled ? Theme.accent : Theme.border
                        border.width: 1

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Alarms.pad2(alRow.hour) + ":" + Alarms.pad2(alRow.minute)
                                color: Theme.uiText
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 13
                                font.bold: true
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(40, parent.width - 170)
                                elide: Text.ElideRight
                                text: alRow.label || "Alarm"
                                color: Theme.uiTextSub
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 11
                                textFormat: Text.PlainText
                            }
                            DotzToggle {
                                anchors.verticalCenter: parent.verticalCenter
                                checked: alRow.enabled
                                onToggled: Alarms.toggleAlarm(alRow.id)
                            }
                            DotzButton {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "×"
                                compact: true
                                variant: "danger"
                                onClicked: Alarms.removeAlarm(alRow.id)
                            }
                        }
                    }
                }
            }
        }
    }
}
