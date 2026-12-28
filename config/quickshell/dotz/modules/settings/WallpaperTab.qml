import QtQuick
import qs.theme
import qs.components
import qs.services
import "../../utils/settingsRegistry.js" as SettingsRegistry

// Redesigned Wallpaper & 3-Layer Depth page:
// - Active hero preview with clear status & primary actions
// - Virtualized GridView thumbnail gallery (low VRAM: sourceSize 320x180, cache: false!)
// - Plain-English Depth Effect card with friendly cutout model names
// - Collapsed Quick Clock Controls drawer
Item {
    id: tabRoot
    required property var host
    width: parent ? parent.width : 600
    implicitHeight: innerSlide.height
    height: implicitHeight

    property bool showQuickClock: !!tabRoot.host.expandAdvanced
    readonly property var cutoutModels: SettingsRegistry.cutoutModels()

    function fileUrl(p) {
        if (!p) return ""
        return "file://" + String(p).split("/").map(seg => encodeURIComponent(seg)).join("/")
    }

    ManiaSlideItem {
        id: innerSlide
        visible: true
        width: tabRoot.width
        height: wpCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: wpCol
            width: parent.width
            spacing: 14

            PageHeader {
                title: "Wallpaper"
                subtitle: "Pick your background image and configure 3-layer subject pop-out."
                statusText: Depth.enabled ? "DEPTH: ON" : "FLAT"
                statusColor: Depth.enabled ? Theme.green : Theme.cyan
                ManiaButton {
                    text: "Edit Widgets on Desktop"
                    accent: true; popOut: false; fontSize: 11; barHeight: 26; minWidth: 170; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
                    onClicked: {
                        if (!Depth.enabled) Depth.toggle()
                        ShellState.settingsOpen = false
                        Depth.enterEditMode()
                    }
                }
            }

            // 1) Active Wallpaper Hero Preview
            SettingCard {
                Flow {
                    id: heroFlow
                    width: parent.width
                    spacing: 14
                    readonly property bool stackHero: width < 520

                    Rectangle {
                        width: heroFlow.stackHero ? Math.min(260, heroFlow.width) : 176
                        height: heroFlow.stackHero ? Math.round(Math.min(260, heroFlow.width) * 9 / 16) : 99
                        radius: Theme.chromeIsSlanted ? 0 : 6
                        color: Theme.surfaceDeep
                        border.color: Theme.gold; border.width: 2
                        clip: true
                        Image {
                            anchors.fill: parent
                            source: tabRoot.fileUrl(Depth.wallpaperPath)
                            sourceSize.width: 320; sourceSize.height: 180
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true; cache: false
                        }
                        Text {
                            visible: !Depth.wallpaperPath
                            anchors.centerIn: parent
                            text: "No Wallpaper"
                            color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                        }
                    }

                    Column {
                        width: heroFlow.stackHero ? heroFlow.width : Math.max(120, heroFlow.width - 190)
                        spacing: 6

                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: Depth.wallpaperPath ? Depth.wallpaperPath.split("/").pop() : "None selected"
                            color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 14; font.bold: true
                        }
                        Text {
                            width: parent.width; wrapMode: Text.Wrap
                            text: Depth.generating ? "Generating foreground cutout..."
                                : (Depth.enabled ? (Depth.fgPath ? "Depth cutout: Ready" : "Depth cutout: Not generated yet") : "Depth effect disabled")
                            color: Depth.generating ? Theme.cyan : Theme.uiTextSub
                            font.family: Theme.uiMonoFamily; font.pixelSize: 11
                        }
                        Flow {
                            width: parent.width; spacing: 8
                            ManiaButton {
                                text: "Regenerate Cutout"
                                quiet: true; popOut: false; fontSize: 10; barHeight: 24; hPadding: 10; minWidth: 118; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                                onClicked: Depth.generateForeground(true)
                            }
                            ManiaButton {
                                text: "Open Full Picker"
                                quiet: true; popOut: false; fontSize: 10; barHeight: 24; hPadding: 10; minWidth: 110; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                                onClicked: { ShellState.settingsOpen = false; ShellState.toggleWallpaperPicker() }
                            }
                        }
                    }
                }
            }

            // 2) Virtualized Thumbnail Gallery (GridView keeps VRAM tiny even with 200+ images!)
            SettingCard {
                title: "WALLPAPER GALLERY (" + tabRoot.host.wallpaperList.length + ")"
                subtitle: "Showing images from wallpapers/ and ~/Wallpapers/."
                titleColor: Theme.gold
                rowId: "wall_grid"
                highlighted: tabRoot.host.highlightRowId === "wall_grid"

                Text {
                    visible: tabRoot.host.wallpaperList.length === 0
                    text: "No wallpapers found in wallpapers/ or ~/Wallpapers/."
                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                }

                Item {
                    visible: tabRoot.host.wallpaperList.length > 0
                    width: parent.width
                    readonly property int cols: width >= 640 ? 4 : (width >= 420 ? 3 : 2)
                    readonly property real cellW: Math.floor(width / cols)
                    readonly property real cellH: Math.round(cellW * 0.56) + 22
                    readonly property int rows: Math.ceil(tabRoot.host.wallpaperList.length / cols)
                    height: Math.min(340, Math.max(cellH, rows * cellH))

                    GridView {
                        id: wpGrid
                        anchors.fill: parent
                        clip: true
                        cellWidth: parent.cellW
                        cellHeight: parent.cellH
                        model: tabRoot.host.wallpaperList
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Item {
                            id: wTile
                            required property string modelData
                            readonly property bool isSel: Depth.wallpaperPath === modelData
                            width: wpGrid.cellWidth
                            height: wpGrid.cellHeight

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 4
                                radius: Theme.chromeIsSlanted ? 0 : 6
                                color: Theme.surfaceDeep
                                border.color: wTile.isSel ? Theme.gold : (wtM.containsMouse ? Theme.cyan : Theme.gridLine)
                                border.width: wTile.isSel ? 2.5 : 1.5
                                clip: true

                                Image {
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                    anchors.bottom: fnLbl.top
                                    source: tabRoot.fileUrl(wTile.modelData)
                                    sourceSize.width: 320; sourceSize.height: 180
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true; cache: false
                                }

                                Rectangle {
                                    visible: wTile.isSel
                                    anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4
                                    width: aTxt.implicitWidth + 8; height: 15
                                    color: Theme.gold; border.color: Theme.ink; border.width: 1
                                    Text { id: aTxt; anchors.centerIn: parent; text: "ACTIVE"; color: Theme.ink; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                                }

                                Text {
                                    id: fnLbl
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                    anchors.leftMargin: 6; anchors.rightMargin: 6; anchors.bottomMargin: 3
                                    height: 16
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                    text: wTile.modelData.split("/").pop()
                                    color: wTile.isSel ? Theme.gold : Theme.uiText
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    id: wtM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Depth.setWallpaper(wTile.modelData, Depth.enabled)
                                        tabRoot.host.flashSaved()
                                    }
                                }
                            }
                        }
                    }

                    ManiaScrollBar { flick: wpGrid }
                }
            }

            // 3) Depth Effect (3-Layer Subject Pop-Out)
            SettingCard {
                title: "3-LAYER DEPTH EFFECT"
                subtitle: "BG → Clock / Widgets → Subject. Tip: Triple-click any desktop widget to customize it live."
                titleColor: Theme.cyan

                SettingRow {
                    rowId: "depth_enable"
                    highlighted: tabRoot.host.highlightRowId === "depth_enable"
                    title: "Enable 3-Layer Depth Effect"
                    desc: "Place desktop clocks and widgets cleanly behind the wallpaper subject."
                    TogglePill {
                        checked: Depth.enabled
                        onToggled: { Depth.toggle(); tabRoot.host.flashSaved() }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }

                Column {
                    width: parent.width; spacing: 8
                    Text {
                        text: "Cutout Quality"
                        color: tabRoot.host.highlightRowId === "depth_model" ? Theme.gold : Theme.uiText
                        font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
                    }
                    Grid {
                        width: parent.width
                        columns: width >= 540 ? 2 : 1
                        columnSpacing: 8; rowSpacing: 8
                        readonly property real mW: Math.floor((width - (columns - 1) * columnSpacing) / columns)

                        Repeater {
                            model: tabRoot.cutoutModels
                            Rectangle {
                                id: mCard
                                required property var modelData
                                readonly property bool sel: Depth.model === modelData.id
                                width: parent.mW; height: 50
                                radius: Theme.chromeIsSlanted ? 0 : 6
                                color: sel ? Qt.alpha(Theme.blue, 0.36) : Theme.surfaceDeep
                                border.color: sel ? Theme.gold : (mcM.containsMouse ? Theme.cyan : Theme.gridLine)
                                border.width: sel ? 2 : 1.5
                                Column {
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; anchors.topMargin: 7
                                    spacing: 2
                                    Text { text: mCard.modelData.label; color: mCard.sel ? Theme.gold : Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                                    Text { width: parent.width; elide: Text.ElideRight; text: mCard.modelData.desc; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                }
                                MouseArea {
                                    id: mcM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { Depth.setModel(mCard.modelData.id); tabRoot.host.setCfg("depth.model", mCard.modelData.id) }
                                }
                            }
                        }
                    }
                }
            }

            // 4) Collapsed Quick Clock Controls
            SettingCard {
                title: "Quick Clock Widget Controls"
                subtitle: "Adjust the primary clock widget without entering desktop Edit Mode."
                titleColor: Theme.uiTextSub
                collapsible: true
                expanded: tabRoot.showQuickClock
                onExpandedChanged: tabRoot.showQuickClock = expanded
                rowId: "depth_clock_quick"
                highlighted: tabRoot.host.highlightRowId === "depth_clock_quick"

                SettingRow {
                    title: "Clock Visibility"
                    desc: "Show or hide the primary wallpaper clock widget."
                    TogglePill {
                        checked: Depth.showClock
                        onToggled: { Depth.toggleClock(); tabRoot.host.flashSaved() }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Show Date"
                    desc: "Display weekday and date beneath the clock."
                    TogglePill {
                        checked: Depth.showDate
                        onToggled: { Depth.toggleDate(); tabRoot.host.flashSaved() }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Clock Scale & Opacity"
                    desc: "Resize or soften the primary clock widget."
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
                    title: "Reset Position"
                    desc: "Snap the primary clock back to its default spot."
                    ManiaButton {
                        text: "Reset Pos"
                        quiet: true; popOut: false; fontSize: 10; barHeight: 24; minWidth: 88; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                        onClicked: { Depth.resetClock(); Depth.persist(); tabRoot.host.flashSaved() }
                    }
                }
            }
        }
    }
}
