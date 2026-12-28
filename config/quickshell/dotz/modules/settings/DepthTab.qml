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
        height: depCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: depCol
            width: parent.width
            spacing: 14

            CutoutText {
                text: "3-LAYER DEPTH WALLPAPER"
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
                    title: "Enable Depth Wallpaper"
                    desc: "Layer 1 (BG) -> Layer 2 (Clock/Widgets) -> Layer 3 (FG cutout)."
                    TogglePill { checked: Depth.enabled; onToggled: { Depth.toggle(); tabRoot.host.flashSaved() } }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Edit Layout on Desktop (SUPER + SHIFT + E)"
                    desc: "Open KDE-style Edit Mode to add Clocks, CAVA & Music widgets, resize with borders, and undo with Ctrl+Z."
                    ManiaButton {
                        text: "EDIT MODE"
                        iconKind: "gear"
                        accent: true; fontSize: 12; barHeight: 26; popRoom: 8; minWidth: 126; slant: 6; shadowSize: 2
                        onClicked: {
                            if (!Depth.enabled) Depth.toggle()
                            ShellState.settingsOpen = false
                            Depth.enterEditMode()
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Layer 2 Clock Widget"
                    desc: "Choose between Full Clock, Time Only, or Giant Hour Only."
                    Row {
                        spacing: 6
                        Repeater {
                            model: [
                                { id: "full", lbl: "FULL" },
                                { id: "time", lbl: "TIME" },
                                { id: "hour", lbl: "HOUR" }
                            ]
                            ManiaButton {
                                required property var modelData
                                text: modelData.lbl
                                accent: Depth.showClock && Depth.clockStyle === modelData.id
                                quiet: !(Depth.showClock && Depth.clockStyle === modelData.id)
                                fontSize: 11; barHeight: 24; popRoom: 6; minWidth: 58; slant: 5; shadowSize: 2
                                onClicked: { Depth.setClockStyle(modelData.id); tabRoot.host.flashSaved() }
                            }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Show Clock / Date Pill"
                    desc: "Load or unload Layer 2 widgets immediately."
                    Row {
                        spacing: 8
                        TogglePill { checked: Depth.showClock; onToggled: { Depth.toggleClock(); tabRoot.host.flashSaved() } }
                        TogglePill { checked: Depth.showDate; onToggled: { Depth.toggleDate(); tabRoot.host.flashSaved() } }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Scale & Opacity"
                    desc: "Adjust size and opacity of the clock behind the subject."
                    Row {
                        spacing: 8
                        Stepper {
                            value: Depth.clockScale; step: 0.1; minVal: 0.45; maxVal: 2.2; suffix: "x"
                            onStepped: (v) => { Depth.setClockScale(v); Depth.persist(); tabRoot.host.flashSaved() }
                        }
                        Stepper {
                            value: Depth.clockOpacity; step: 0.05; minVal: 0.1; maxVal: 1.0; suffix: ""
                            onStepped: (v) => { Depth.setClockOpacity(v); tabRoot.host.flashSaved() }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Cutout Model"
                    desc: "auto = razor-sharp edge flood-fill or birefnet-general-lite."
                    Row {
                        spacing: 6
                        Repeater {
                            model: ["auto", "birefnet-general-lite", "isnet-anime", "u2netp"]
                            ManiaButton {
                                required property string modelData
                                text: modelData === "birefnet-general-lite" ? "BIREF" : modelData.toUpperCase()
                                accent: Depth.model === modelData
                                quiet: Depth.model !== modelData
                                fontSize: 10; barHeight: 22; popRoom: 6; minWidth: 52; slant: 5; shadowSize: 2
                                onClicked: { Depth.setModel(modelData); tabRoot.host.setCfg("depth.model", modelData) }
                            }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Actions"
                    desc: Depth.generating ? "Generating foreground cutout..." : ("Active: " + (Depth.wallpaperPath ? Depth.wallpaperPath.split("/").pop() : "None") + "  ·  Tip: triple-click a desktop widget to enter Edit Mode.")
                    Row {
                        spacing: 8
                        ManiaButton {
                            text: "REGENERATE"
                            accent: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 108; slant: 6; shadowSize: 2
                            onClicked: Depth.generateForeground(true)
                        }
                        ManiaButton {
                            text: "RESET POS"
                            quiet: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 92; slant: 6; shadowSize: 2
                            onClicked: { Depth.resetClock(); Depth.persist(); tabRoot.host.flashSaved() }
                        }
                    }
                }
            }

            SettingCard {
                Text { text: "AVAILABLE WALLPAPERS"; color: Theme.gold; font.family: Theme.displayFamily; font.pixelSize: 14 }
                Text {
                    visible: tabRoot.host.wallpaperList.length === 0
                    text: "No images found in wallpapers/ or ~/Wallpapers/."
                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                }
                Repeater {
                    model: tabRoot.host.wallpaperList
                    Slant {
                        id: wItem
                        required property string modelData
                        readonly property bool selected: Depth.wallpaperPath === modelData
                        width: parent.width; height: 34; slant: 6
                        fill: selected ? Theme.blue : (wmItemM.containsMouse ? Theme.surfaceHover : Theme.ink)
                        borderColor: selected ? Theme.gold : Theme.gridLine
                        borderWidth: selected ? 2 : 1; shadowVisible: false
                        padLeft: 12; padRight: 10
                        Row {
                            anchors.fill: parent; spacing: 8
                            Text {
                                width: parent.width - 76; anchors.verticalCenter: parent.verticalCenter
                                text: wItem.modelData.split("/").pop()
                                elide: Text.ElideRight
                                color: wItem.selected ? Theme.gold : Theme.white
                                font.family: Theme.uiMonoFamily; font.pixelSize: 12
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: wItem.selected ? "ACTIVE" : "USE"
                                color: wItem.selected ? Theme.green : Theme.cyan
                                font.family: Theme.monoFamily; font.pixelSize: 10
                            }
                        }
                        MouseArea {
                            id: wmItemM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { Depth.setWallpaper(wItem.modelData, true); tabRoot.host.flashSaved() }
                        }
                    }
                }
            }
        }
    }
}
