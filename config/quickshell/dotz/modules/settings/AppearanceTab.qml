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
        height: appCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: appCol
            width: parent.width
            spacing: 14

            CutoutText {
                text: "APPEARANCE & BAR"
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
                SettingRow {
                    title: "Active Palette (" + Theme.name + ")"
                    desc: "Switch across " + tabRoot.host.themeCatalog.length + " color-only themes with live mini-UI previews."
                    ManiaButton {
                        text: "OPEN THEMES"
                        iconKind: "star"
                        accent: true
                        fontSize: 11; barHeight: 26; popRoom: 6; minWidth: 126; slant: 6; shadowSize: 2
                        onClicked: tabRoot.host.switchSection("themes")
                    }
                }
                Row {
                    spacing: 8
                    Repeater {
                        model: [
                            { lbl: "CANVAS",  c: Theme.canvas },
                            { lbl: "BLUE",    c: Theme.blue },
                            { lbl: "CRIMSON", c: Theme.crimson },
                            { lbl: "GREEN",   c: Theme.green },
                            { lbl: "CYAN",    c: Theme.cyan },
                            { lbl: "GOLD",    c: Theme.gold },
                            { lbl: "DARK",    c: Theme.surfaceDark }
                        ]
                        Column {
                            required property var modelData
                            spacing: 4
                            Rectangle {
                                width: 52; height: 28
                                color: modelData.c
                                border.color: Theme.white; border.width: 1.5
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.lbl
                                color: Theme.uiTextSub
                                font.family: Theme.monoFamily
                                font.pixelSize: 10
                            }
                        }
                    }
                }
            }

            SettingCard {
                SettingRow {
                    title: "Reduced Motion"
                    desc: "Pause ambient spinning rings, twinkling stars, header bob & pulsing dots."
                    TogglePill {
                        checked: Config.reducedMotion
                        onToggled: tabRoot.host.setCfg("motion.reduced", !Config.reducedMotion)
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Always Show Media Chip"
                    desc: "Keep the Sound Test chip visible even when no player is running."
                    TogglePill {
                        checked: Config.barAlwaysShowMedia
                        onToggled: tabRoot.host.setCfg("bar.alwaysShowMedia", !Config.barAlwaysShowMedia)
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Bar Reserve Height"
                    desc: "Top-edge exclusive zone reserved for tiled windows (px)."
                    Stepper {
                        value: Config.barReserveHeight; step: 2; minVal: 56; maxVal: 110; suffix: " px"
                        onStepped: (v) => tabRoot.host.setCfg("bar.reserveHeight", Math.round(v))
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Compact Media Threshold"
                    desc: "Collapse bar media title to bars-only below this width."
                    Stepper {
                        value: Config.barCompactMediaWidth; step: 40; minVal: 760; maxVal: 1800; suffix: " px"
                        onStepped: (v) => tabRoot.host.setCfg("bar.compactMediaWidth", Math.round(v))
                    }
                }
            }
        }
    }
}
