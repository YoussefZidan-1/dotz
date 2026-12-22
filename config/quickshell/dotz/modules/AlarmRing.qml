import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.theme
import qs.components
import qs.services

// Expressive Sonic Mania Alarm Ringing overlay:
// Pops at top-center only while an alarm is actively ringing, with shaking
// bell icon, lagging crimson shadow, SNOOZE 5M and STOP buttons.
Item {
    id: win

    height: 168
    visible: Alarms.ringing || keepOpen
    readonly property alias hitItem: wrap

    property bool keepOpen: false
    property real popY: -120
    property real shadowY: -155
    property real popScale: 0.86
    property real popOp: 0
    property real shakeX: 0

    Component.onCompleted: {
        if (Alarms.ringing) {
            exitAnim.stop()
            win.keepOpen = true
            enterAnim.restart()
        }
    }

    Connections {
        target: Alarms
        function onRingingChanged() {
            if (Alarms.ringing) {
                exitAnim.stop()
                win.keepOpen = true
                enterAnim.restart()
            } else if (win.keepOpen) {
                enterAnim.stop()
                exitAnim.restart()
            }
        }
    }

    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: win; property: "popOp"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
        NumberAnimation { target: win; property: "popY"; from: -120; to: 0; duration: 280; easing.type: Easing.OutBack; easing.overshoot: 1.45 }
        NumberAnimation { target: win; property: "shadowY"; from: -155; to: 0; duration: 390; easing.type: Easing.OutBack; easing.overshoot: 1.25 }
        NumberAnimation { target: win; property: "popScale"; from: 0.86; to: 1.0; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
    }

    SequentialAnimation {
        id: exitAnim
        ParallelAnimation {
            NumberAnimation { target: win; property: "popY"; to: 12; duration: 75; easing.type: Easing.OutCubic }
            NumberAnimation { target: win; property: "popScale"; to: 1.04; duration: 75; easing.type: Easing.OutCubic }
        }
        ParallelAnimation {
            NumberAnimation { target: win; property: "popY"; to: -130; duration: 210; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "shadowY"; to: -90; duration: 255; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "popOp"; to: 0; duration: 190; easing.type: Easing.InQuad }
        }
        ScriptAction {
            script: { if (!Alarms.ringing) win.keepOpen = false }
        }
    }

    SequentialAnimation {
        loops: Animation.Infinite
        running: Alarms.ringing
        NumberAnimation { target: win; property: "shakeX"; to: -5; duration: 60 }
        NumberAnimation { target: win; property: "shakeX"; to: 5; duration: 60 }
        NumberAnimation { target: win; property: "shakeX"; to: -4; duration: 60 }
        NumberAnimation { target: win; property: "shakeX"; to: 4; duration: 60 }
        NumberAnimation { target: win; property: "shakeX"; to: 0; duration: 60 }
        PauseAnimation { duration: 480 }
    }

    Item {
        id: wrap
        anchors.horizontalCenter: parent.horizontalCenter
        y: 14
        width: Math.min(460, win.width - 36)
        height: 126
        opacity: win.popOp
        scale: win.popScale
        focus: Alarms.ringing

        Keys.onEscapePressed: Alarms.stopRinging()
        Keys.onSpacePressed: Alarms.stopRinging()

        // Lagging crimson offset shadow
        Slant {
            x: 8 + win.shakeX * 0.5
            y: win.shadowY + 8
            width: parent.width
            height: parent.height
            slant: 18
            fill: Theme.crimson
            shadowVisible: false
        }

        // Main vivid golden-yellow Mania ringing card
        Slant {
            x: win.shakeX
            y: win.popY
            width: parent.width
            height: parent.height
            slant: 18
            fill: Theme.canvas
            borderColor: Theme.ink
            borderWidth: 4
            shadowVisible: false
            padLeft: 20
            padRight: 20
            padTop: 14
            padBottom: 14

            Row {
                anchors.fill: parent
                spacing: 16

                // Ringing pulsing pixel bell
                Item {
                    width: 54
                    height: 54
                    anchors.verticalCenter: parent.verticalCenter

                    PixelIcon {
                        anchors.centerIn: parent
                        kind: "bell"
                        size: 48
                        color: Theme.red
                        accentColor: Theme.crimson
                        SequentialAnimation on rotation {
                            loops: Animation.Infinite
                            running: Alarms.ringing
                            NumberAnimation { to: -18; duration: 80 }
                            NumberAnimation { to: 18; duration: 110 }
                            NumberAnimation { to: -12; duration: 90 }
                            NumberAnimation { to: 0; duration: 80 }
                            PauseAnimation { duration: 220 }
                        }
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 70
                    spacing: 8

                    Row {
                        width: parent.width
                        spacing: 10
                        CutoutText {
                            id: ringTimeTxt
                            text: Alarms.ringTime
                            color: Theme.textOnCanvas
                            outlineColor: Theme.gold
                            shadowColor: Theme.red
                            outlineWidth: 2
                            shadowX: 2
                            shadowY: 2.5
                            shadowSteps: 2
                            font.family: Theme.titleFamily
                            font.pixelSize: 28
                        }
                        CutoutText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(60, parent.width - ringTimeTxt.implicitWidth - 10)
                            elide: Text.ElideRight
                            text: Alarms.ringLabel
                            color: Theme.red
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 2.2
                            shadowX: 1.5
                            shadowY: 2
                            shadowSteps: 1
                            font.family: Theme.logoFamily
                            font.pixelSize: 18
                        }
                    }

                    Row {
                        spacing: 12
                        ManiaButton {
                            text: "SNOOZE 5M"
                            quiet: true
                            fontSize: 13
                            barHeight: 26
                            popRoom: 12
                            hPadding: 12
                            slant: 8
                            shadowSize: 3
                            onClicked: Alarms.snooze(5)
                        }
                        ManiaButton {
                            text: "STOP"
                            danger: true
                            fontSize: 13
                            barHeight: 26
                            popRoom: 12
                            hPadding: 18
                            slant: 8
                            shadowSize: 3
                            onClicked: Alarms.stopRinging()
                        }
                    }
                }
            }
        }
    }
}
