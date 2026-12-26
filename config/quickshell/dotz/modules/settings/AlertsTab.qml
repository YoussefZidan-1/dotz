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
        height: alCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: alCol
            width: parent.width
            spacing: 14

            CutoutText {
                text: "ALERTS & SYSTEM"
                color: Theme.gold; outlineColor: Theme.ink; shadowColor: Theme.ink
                outlineWidth: 2.5; shadowX: 2; shadowY: 2.5; shadowSteps: 2
                font.family: Theme.titleFamily; font.pixelSize: 28
            }

            SettingCard {
                SettingRow {
                    title: "Toast Width"
                    desc: "Width of incoming notification toast cards."
                    Stepper { value: Config.notifWidth; step: 20; minVal: 300; maxVal: 580; suffix: " px"; onStepped: (v) => tabRoot.host.setCfg("notifications.width", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Toast Top Margin"
                    desc: "Distance below the top of the screen."
                    Stepper { value: Config.notifTopMargin; step: 4; minVal: 56; maxVal: 180; suffix: " px"; onStepped: (v) => tabRoot.host.setCfg("notifications.topMargin", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "OSD Bottom Margin"
                    desc: "Distance above the bottom edge for volume/brightness OSD."
                    Stepper { value: Config.osdBottomMargin; step: 6; minVal: 20; maxVal: 180; suffix: " px"; onStepped: (v) => tabRoot.host.setCfg("osd.bottomMargin", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Quick Test & Actions"
                    desc: "Preview notifications, clear history, or open Task Manager."
                    Row {
                        spacing: 8
                        ManiaButton {
                            text: "TEST ALERT"
                            accent: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 100; slant: 6; shadowSize: 2
                            onClicked: Notifs.pushTest("SETTINGS", "LOOKING GOOD!", "Live notification preview from dotz Settings.", 1)
                        }
                        ManiaButton {
                            text: "CLEAR"
                            danger: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 74; slant: 6; shadowSize: 2
                            onClicked: Notifs.clearHistory()
                        }
                        ManiaButton {
                            text: "TASK MGR"
                            fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 92; slant: 6; shadowSize: 2
                            onClicked: TaskMgr.openWindow()
                        }
                    }
                }
            }
        }
    }
}
