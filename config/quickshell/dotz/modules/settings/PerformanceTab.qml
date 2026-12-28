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
        height: pfCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: pfCol
            width: parent.width
            spacing: 14

            CutoutText {
                text: "PERFORMANCE & RESET"
                color: Theme.gold; outlineColor: Theme.ink; shadowColor: Theme.ink
                outlineWidth: 2.5; shadowX: 2; shadowY: 2.5; shadowSteps: 2
                font.family: Theme.titleFamily; font.pixelSize: 28
            }

            SettingCard {
                SettingRow {
                    title: "Bar Stats Poll Interval"
                    desc: "How often CPU/RAM meters sample /proc (higher = lower CPU)."
                    Stepper { value: Config.statsIntervalMs; step: 500; minVal: 1000; maxVal: 10000; suffix: " ms"; onStepped: (v) => tabRoot.host.setCfg("stats.intervalMs", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Overlay Unload Hold"
                    desc: "Grace period before destroying closed Drawers GPU buffers."
                    Stepper { value: Config.overlayUnloadHoldMs; step: 40; minVal: 260; maxVal: 1200; suffix: " ms"; onStepped: (v) => tabRoot.host.setCfg("motion.overlayUnloadHoldMs", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Idle GC Sweep Delay"
                    desc: "Wait time after closing overlays before running V4 gc()."
                    Stepper { value: Config.idleGcDelayMs; step: 100; minVal: 400; maxVal: 3000; suffix: " ms"; onStepped: (v) => tabRoot.host.setCfg("motion.idleGcDelayMs", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Reset Config Overrides"
                    desc: "Clears ~/.config/dotz/config.json back to built-in defaults."
                    ManiaButton {
                        text: "RESET ALL"
                        danger: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 102; slant: 6; shadowSize: 2
                        onClicked: { Config.resetAll(); tabRoot.host.flashSaved(); Notifs.notifySystem("SETTINGS", "DEFAULTS RESTORED", "All config overrides cleared.", 1) }
                    }
                }
            }
        }
    }
}
