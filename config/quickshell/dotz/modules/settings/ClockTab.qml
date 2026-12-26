import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

Item {
    id: tabRoot
    required property var host
    width: parent ? parent.width : 600
    implicitHeight: innerSlide.height
    height: implicitHeight

    ManiaSlideItem {
        id: innerSlide
        visible: true
        width: tabRoot.width
        height: clkCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: clkCol
            width: parent.width
            spacing: 14

            CutoutText {
                text: "CLOCK & ALARMS"
                color: Theme.gold
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2.5
                shadowX: 2
                shadowY: 2.5
                shadowSteps: 2
                font.family: Theme.titleFamily
                font.pixelSize: 28
            }

            SettingCard {
                Slant {
                    width: parent.width; height: 68; slant: 8
                    fill: Theme.blue; borderColor: Theme.gold; borderWidth: 2; shadowVisible: false
                    Row {
                        anchors.centerIn: parent; spacing: 10
                        CutoutText {
                            text: Time.time
                            color: Time.heroTop; bottomColor: Time.heroBot
                            outlineColor: Theme.ink; shadowColor: Theme.ink
                            outlineWidth: 2.6; shadowX: 2; shadowY: 3; shadowSteps: 2
                            font.family: Theme.displayFamily; font.pixelSize: 36
                        }
                        Text {
                            visible: Time.showSec || Time.ampm.length > 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: (Time.showSec && Time.ampm.length > 0) ? (Time.seconds + " " + Time.ampm) : (Time.showSec ? Time.seconds : Time.ampm)
                            color: Theme.white; font.family: Theme.logoFamily; font.pixelSize: 16
                        }
                    }
                }
                SettingRow {
                    title: "24-Hour Format"
                    desc: "Synced live across Bar, Hub Clock, and Depth Wallpaper."
                    TogglePill { checked: Time.use24h; onToggled: { Time.toggle24h(); tabRoot.host.flashSaved() } }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Show Seconds"
                    desc: "Display ticking seconds inside the pill beside the clock."
                    TogglePill { checked: Time.showSec; onToggled: { Time.toggleSec(); tabRoot.host.flashSaved() } }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Clock Color Style"
                    desc: "Cycle between GOLD, CYAN, and RETRO clock gradients."
                    ManiaButton {
                        text: Time.styleIdx === 0 ? "GOLD" : (Time.styleIdx === 1 ? "CYAN" : "RETRO")
                        accent: true; fontSize: 12; barHeight: 26; popRoom: 8; minWidth: 92; slant: 6; shadowSize: 2
                        onClicked: { Time.cycleStyle(); tabRoot.host.flashSaved() }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Alarms & Stopwatch"
                    desc: "Manage persistent alarms directly inside the Mania Hub."
                    ManiaButton {
                        text: "OPEN CLOCKS"
                        fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 118; slant: 6; shadowSize: 2
                        onClicked: { ShellState.settingsOpen = false; ShellState.openDashboardTab("clock") }
                    }
                }
            }
        }
    }
}
