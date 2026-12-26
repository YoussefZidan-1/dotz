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
        height: thCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: thCol
            width: parent.width
            spacing: 14

            Item {
                width: parent.width
                height: 34
                CutoutText {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "COLOR THEMES"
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
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    ManiaButton {
                        text: "RANDOM"
                        iconKind: "star"
                        accent: true
                        fontSize: 11; barHeight: 26; popRoom: 6; minWidth: 96; slant: 6; shadowSize: 2
                        onClicked: tabRoot.host.applyRandomTheme()
                    }
                    ManiaButton {
                        text: "MANIA"
                        quiet: true
                        fontSize: 11; barHeight: 26; popRoom: 6; minWidth: 74; slant: 6; shadowSize: 2
                        onClicked: tabRoot.host.applyTheme("mania")
                    }
                }
            }

            // Filter bar: ALL / DARK / LIGHT
            Row {
                spacing: 8
                Repeater {
                    model: [
                        { id: "all",   lbl: "ALL (" + tabRoot.host.themeCatalog.length + ")" },
                        { id: "dark",  lbl: "DARK (" + tabRoot.host.darkCount + ")" },
                        { id: "light", lbl: "LIGHT (" + tabRoot.host.lightCount + ")" }
                    ]
                    ManiaButton {
                        required property var modelData
                        text: modelData.lbl
                        accent: tabRoot.host.themeFilter === modelData.id
                        quiet: tabRoot.host.themeFilter !== modelData.id
                        fontSize: 10; barHeight: 24; popRoom: 5; minWidth: 92; slant: 6; shadowSize: 2
                        onClicked: tabRoot.host.themeFilter = modelData.id
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 8
                    text: "Pure color swaps — instant live reload, zero restart."
                    color: Theme.textOnCanvas
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                    visible: thCol.width >= 600
                }
            }

            // Empty search state
            SettingCard {
                visible: tabRoot.host.filteredThemes.length === 0
                Text {
                    text: "No themes match \"" + tabRoot.host.searchQuery + "\"."
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 12
                }
            }

            // Responsive visual theme swatch grid
            Grid {
                visible: tabRoot.host.filteredThemes.length > 0
                width: parent.width
                columns: tabRoot.host.themeCols
                columnSpacing: 12
                rowSpacing: 12

                Repeater {
                    model: tabRoot.host.filteredThemes
                    Rectangle {
                        id: tCard
                        required property var modelData
                        readonly property bool isActive: tabRoot.host.activeThemeId === modelData.id
                        width: Math.floor((thCol.width - (tabRoot.host.themeCols - 1) * 12) / tabRoot.host.themeCols)
                        height: 118
                        color: Theme.surfaceDark
                        border.color: isActive ? Theme.gold : (tM.containsMouse ? Theme.cyan : Theme.ink)
                        border.width: isActive ? 3 : 2
                            scale: tCard.isActive ? 1.015 : (tM.containsMouse ? 1.025 : 1.0)
                            Behavior on scale { SpringAnimation { spring: 6.5; damping: 0.34 } }

                        // Mini live UI mockup in that theme's real palette!
                        Rectangle {
                            id: previewBox
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 4
                            height: 66
                            color: tCard.modelData.c
                            border.color: Theme.ink
                            border.width: 1
                            clip: true

                            // Mini top bar
                            Rectangle {
                                x: 8; y: 6
                                width: parent.width - 16
                                height: 12
                                color: tCard.modelData.s
                                Rectangle { x: 4; y: 3; width: 16; height: 6; color: tCard.modelData.b }
                                Rectangle { x: 24; y: 3; width: 12; height: 6; color: tCard.modelData.g }
                                Rectangle { anchors.right: parent.right; anchors.rightMargin: 4; y: 3; width: 14; height: 6; color: tCard.modelData.y }
                            }

                            // Mini card + bars
                            Rectangle {
                                x: 8; y: 24
                                width: Math.floor(parent.width * 0.56)
                                height: 34
                                color: tCard.modelData.s
                                Rectangle { x: 6; y: 7; width: parent.width - 18; height: 5; color: tCard.modelData.t }
                                Rectangle { x: 6; y: 16; width: Math.floor((parent.width - 18) * 0.72); height: 4; color: tCard.modelData.y }
                                Rectangle { x: 6; y: 24; width: Math.floor((parent.width - 18) * 0.5); height: 4; color: tCard.modelData.a }
                            }

                            // Accent swatch stack right side
                            Column {
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                y: 24
                                spacing: 3
                                Row {
                                    spacing: 3
                                    Rectangle { width: 14; height: 15; color: tCard.modelData.b }
                                    Rectangle { width: 14; height: 15; color: tCard.modelData.g }
                                    Rectangle { width: 14; height: 15; color: tCard.modelData.a }
                                }
                                Row {
                                    spacing: 3
                                    Rectangle { width: 22; height: 15; color: tCard.modelData.y }
                                    Rectangle { width: 23; height: 15; color: tCard.modelData.t }
                                }
                            }

                            // Active pill top-right
                            Rectangle {
                                visible: tCard.isActive
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 4
                                width: actLbl.implicitWidth + 10
                                height: 16
                                color: Theme.gold
                                border.color: Theme.ink; border.width: 1
                                Text {
                                    id: actLbl
                                    anchors.centerIn: parent
                                    text: "ACTIVE"
                                    color: Theme.ink
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                        }

                        // Card footer
                        Column {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            anchors.bottomMargin: 8
                            spacing: 1
                            Row {
                                width: parent.width
                                Text {
                                    width: parent.width - 42
                                    text: tCard.modelData.name
                                    elide: Text.ElideRight
                                    color: tCard.isActive ? Theme.gold : Theme.white
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                                Text {
                                    width: 42
                                    horizontalAlignment: Text.AlignRight
                                    text: tCard.modelData.kind.toUpperCase()
                                    color: tCard.modelData.kind === "light" ? Theme.gold : Theme.cyan
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 10
                                }
                            }
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: tCard.modelData.desc
                                color: Theme.textSub
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 10
                            }
                        }

                        MouseArea {
                            id: tM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: tabRoot.host.applyTheme(tCard.modelData.id)
                        }
                    }
                }
            }

            SettingCard {
                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: "Want your own palette? Copy any file in theme/themes/ (e.g. tokyo-night.json) to <name>.json and launch with DOTZ_THEME=<name>. All 50 color tokens hot-reload live."
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                }
            }
        }
    }
}
