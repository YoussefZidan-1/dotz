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
                            color: Theme.uiText; font.family: Theme.logoFamily; font.pixelSize: 16
                        }
                    }
                }
                SettingRow {
                    title: "Auto-Hide Bar / Hotbar"
                    desc: "Slide the bar or hotbar away when idle and reveal on edge hover or workspace change."
                    TogglePill {
                        checked: !!Config.get("bar.autoHide", false)
                        onToggled: {
                            const next = !Config.get("bar.autoHide", false)
                            Config.setValue("bar.autoHide", next)
                            PluginManager.setSetting(PluginManager.activeUiId, "autoHide", next)
                            tabRoot.host.flashSaved()
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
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

            CutoutText {
                text: "WORKSPACE CHIPS"
                color: Theme.cyan
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2.2
                shadowX: 1.5
                shadowY: 2
                shadowSteps: 1
                font.family: Theme.titleFamily
                font.pixelSize: 22
            }

            SettingCard {
                SettingRow {
                    title: "Workspace Style"
                    desc: "Choose cutout numbers, app icons, split half-icon peek, or both."
                    Row {
                        spacing: 6
                        Repeater {
                            model: [
                                { id: "number",     lbl: "NUM" },
                                { id: "icon",       lbl: "ICON" },
                                { id: "halfIcon",   lbl: "HALF" },
                                { id: "numberIcon", lbl: "BOTH" }
                            ]
                            ManiaButton {
                                required property var modelData
                                text: modelData.lbl
                                accent: Config.barWorkspaceStyle === modelData.id
                                quiet: Config.barWorkspaceStyle !== modelData.id
                                fontSize: 10; barHeight: 24; popRoom: 6; minWidth: 52; slant: 5; shadowSize: 2
                                onClicked: { Config.setValue("bar.workspaceStyle", modelData.id); tabRoot.host.flashSaved() }
                            }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Show Active Window Title"
                    desc: "Smoothly grows the focused workspace chip (never overlaps the clock)."
                    TogglePill {
                        checked: Config.barWorkspaceShowTitle
                        onToggled: { Config.setValue("bar.workspaceShowTitle", !Config.barWorkspaceShowTitle); tabRoot.host.flashSaved() }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Max Title Width"
                    desc: "Maximum extra width allocated to the active window title (px)."
                    Stepper {
                        value: Config.barWorkspaceTitleMaxWidth
                        step: 10; minVal: 80; maxVal: 280; suffix: " px"
                        onStepped: (v) => { Config.setValue("bar.workspaceTitleMaxWidth", Math.round(v)); tabRoot.host.flashSaved() }
                    }
                }
            }
        }
    }
}
