import QtQuick
import qs.theme
import qs.core.kit
import "components"
import qs.services

// Sonic Mania Pomodoro view backed by the background-safe Pomodoro singleton.
// Keeps ticking even when Dashboard is closed and fires Mania notifications!
Item {
    id: root

    property real framePadding: 26
    property int token: 0
    property int dir: 1
    property bool active: false
    readonly property real leftW: Math.round(width * 0.46)

    // Left: Big countdown hero inside starry SpaceViewport
    ManiaSlideItem {
        x: -root.framePadding + 3
        y: 0
        width: root.leftW + root.framePadding
        height: root.height
        token: root.token; dir: root.dir; active: root.active
        delay: 0; duration: 240; distance: 84

        SpaceViewport {
            anchors.fill: parent
            cut: 92
            padding: 26

        Column {
            width: parent.width - 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 18

            CutoutText {
                text: Pomodoro.modeLabel
                color: Pomodoro.mode === "focus" ? Theme.gold : (Pomodoro.mode === "short" ? Theme.cyan : Theme.green)
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2.4
                shadowX: 1.5
                shadowY: 2
                shadowSteps: 1
                font.family: Theme.logoFamily
                font.pixelSize: 20
                font.letterSpacing: 1.6
            }

            CutoutText {
                text: Pomodoro.timeText
                color: Pomodoro.running ? Theme.gold : Theme.white
                bottomColor: Pomodoro.running ? Theme.goldDeep : "transparent"
                outlineColor: Theme.ink
                shadowColor: Pomodoro.running ? Theme.goldDeep : Theme.ink
                outlineWidth: 3.8
                shadowX: 3.5
                shadowY: 4.5
                shadowSteps: 3
                font.family: Theme.displayFamily
                font.pixelSize: 72
                font.letterSpacing: 2

                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    running: Pomodoro.running && root.visible && !Config.reducedMotion
                    NumberAnimation { to: 0.88; duration: 750; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 750; easing.type: Easing.InOutSine }
                }
            }

            BlockMeter {
                width: Math.max(120, parent.width - 28)
                height: 28
                slant: 8
                segments: 14
                fontSize: 11
                value: Pomodoro.progress
                color: Pomodoro.mode === "focus" ? Theme.gold : (Pomodoro.mode === "short" ? Theme.cyan : Theme.green)
            }

            // Golden rings earned counter!
            Row {
                spacing: 8
                PixelIcon {
                    kind: "ring"
                    size: 28
                    color: Theme.gold
                    accentColor: Theme.goldDeep
                    anchors.verticalCenter: parent.verticalCenter
                }
                CutoutText {
                    text: "x " + Pomodoro.completedSessions + " RINGS"
                    color: Theme.gold
                    outlineColor: Theme.ink
                    shadowColor: Theme.ink
                    outlineWidth: 2.2
                    shadowX: 1.5
                    shadowY: 2
                    shadowSteps: 1
                    font.family: Theme.logoFamily
                    font.pixelSize: 18
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
        }
    }

    // Right: Mode selector, duration adjusters & big transport controls (staggered slides!)
    Column {
        x: root.leftW + 26
        anchors.verticalCenter: parent.verticalCenter
        width: root.width - x
        spacing: 24

        // Mode tabs card
        ManiaSlideItem {
            width: parent.width
            height: 92
            token: root.token; dir: root.dir; active: root.active
            delay: 35; duration: 260; distance: 96

            Card {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 76
                slant: 18
                padding: 16
                shadowVisible: true
                shadowColor: Theme.crimson
                shadowX: 6
                shadowY: 6

                Row {
                    anchors.centerIn: parent
                    spacing: 12

                    ManiaButton {
                        text: "FOCUS"
                        active: Pomodoro.mode === "focus"
                        accent: Pomodoro.mode === "focus"
                        quiet: Pomodoro.mode !== "focus"
                        fontSize: 15
                        barHeight: 28
                        popRoom: 14
                        minWidth: 96
                        slant: 9
                        shadowSize: 4
                        onClicked: Pomodoro.setMode("focus")
                    }
                    ManiaButton {
                        text: "SHORT"
                        active: Pomodoro.mode === "short"
                        accent: Pomodoro.mode === "short"
                        quiet: Pomodoro.mode !== "short"
                        fontSize: 15
                        barHeight: 28
                        popRoom: 14
                        minWidth: 96
                        slant: 9
                        shadowSize: 4
                        onClicked: Pomodoro.setMode("short")
                    }
                    ManiaButton {
                        text: "LONG"
                        active: Pomodoro.mode === "long"
                        accent: Pomodoro.mode === "long"
                        quiet: Pomodoro.mode !== "long"
                        fontSize: 15
                        barHeight: 28
                        popRoom: 14
                        minWidth: 92
                        slant: 9
                        shadowSize: 4
                        onClicked: Pomodoro.setMode("long")
                    }
                }
            }

            CutoutText {
                x: 24
                y: -2
                text: "MODE"
                color: Theme.white
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2.4
                shadowX: 1.5
                shadowY: 2
                shadowSteps: 1
                font.family: Theme.logoFamily
                font.pixelSize: 19
            }
        }

        // Duration tweak row
        ManiaSlideItem {
            width: parent.width
            height: 82
            token: root.token; dir: root.dir; active: root.active
            delay: 85; duration: 300; distance: 116

            Card {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 68
                slant: 16
                padding: 16

                Row {
                    anchors.centerIn: parent
                    spacing: 16

                    ManiaButton {
                        text: "-5M"
                        quiet: true
                        fontSize: 14
                        barHeight: 26
                        popRoom: 12
                        minWidth: 64
                        slant: 8
                        shadowSize: 3
                        onClicked: Pomodoro.adjustMinutes(-5)
                    }
                    ManiaButton {
                        text: "-1M"
                        quiet: true
                        fontSize: 14
                        barHeight: 26
                        popRoom: 12
                        minWidth: 64
                        slant: 8
                        shadowSize: 3
                        onClicked: Pomodoro.adjustMinutes(-1)
                    }
                    ManiaButton {
                        text: "+1M"
                        quiet: true
                        fontSize: 14
                        barHeight: 26
                        popRoom: 12
                        minWidth: 64
                        slant: 8
                        shadowSize: 3
                        onClicked: Pomodoro.adjustMinutes(1)
                    }
                    ManiaButton {
                        text: "+5M"
                        quiet: true
                        fontSize: 14
                        barHeight: 26
                        popRoom: 12
                        minWidth: 64
                        slant: 8
                        shadowSize: 3
                        onClicked: Pomodoro.adjustMinutes(5)
                    }
                }
            }

            CutoutText {
                x: 24
                y: -2
                text: "DURATION"
                color: Theme.white
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2.4
                shadowX: 1.5
                shadowY: 2
                shadowSteps: 1
                font.family: Theme.logoFamily
                font.pixelSize: 19
            }
        }

        // Primary actions
        ManiaSlideItem {
            width: parent.width
            height: 58
            token: root.token; dir: root.dir; active: root.active
            delay: 130; duration: 340; distance: 136

            Row {
                anchors.centerIn: parent
                spacing: 18

            ManiaButton {
                text: Pomodoro.running ? "PAUSE" : "START"
                accent: true
                fontSize: 22
                barHeight: 40
                popRoom: 18
                minWidth: 150
                slant: 14
                shadowSize: 6
                onClicked: Pomodoro.toggle()
            }
            ManiaButton {
                text: "RESET"
                quiet: true
                fontSize: 18
                barHeight: 36
                popRoom: 16
                minWidth: 112
                slant: 12
                shadowSize: 5
                onClicked: Pomodoro.reset()
            }
            ManiaButton {
                text: "SKIP"
                danger: true
                fontSize: 18
                barHeight: 36
                popRoom: 16
                minWidth: 102
                slant: 12
                shadowSize: 5
                onClicked: Pomodoro.skip()
            }
            }
        }
    }
}
