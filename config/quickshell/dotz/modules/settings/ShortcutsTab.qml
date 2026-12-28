import QtQuick
import Quickshell
import qs.theme
import qs.components
import "../../utils/settingsRegistry.js" as SettingsRegistry

// Data-driven searchable cheat sheet of global shell hotkeys, Spotlight prefixes, and gestures.
Item {
    id: tabRoot
    required property var host
    width: parent ? parent.width : 600
    implicitHeight: innerSlide.height
    height: implicitHeight

    property string filterText: ""

    readonly property var filteredGroups: {
        const q = tabRoot.filterText.trim().toLowerCase()
        const src = SettingsRegistry.shortcutsData()
        if (!q) return src
        const out = []
        for (let g = 0; g < src.length; g++) {
            const grp = src[g]
            const items = []
            for (let i = 0; i < grp.items.length; i++) {
                const it = grp.items[i]
                const hay = (it.keys + " " + it.title + " " + it.desc + " " + grp.group).toLowerCase()
                if (hay.indexOf(q) >= 0) items.push(it)
            }
            if (items.length > 0) out.push({ group: grp.group, items: items })
        }
        return out
    }

    ManiaSlideItem {
        id: innerSlide
        visible: true
        width: tabRoot.width
        height: scCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: scCol
            width: parent.width
            spacing: 14

            PageHeader {
                title: "Shortcuts"
                subtitle: "Global shell hotkeys, Smart Spotlight prefixes, and quick mouse gestures."
            }

            SettingCard {
                rowId: "shortcuts_list"
                highlighted: tabRoot.host.highlightRowId === "shortcuts_list"

                Item {
                    width: parent.width
                    height: 32
                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.chromeIsSlanted ? 0 : 6
                        color: Theme.surfaceDeep
                        border.color: scInput.activeFocus ? Theme.gold : Theme.gridLine
                        border.width: 1.5

                        Text {
                            anchors.left: parent.left; anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: "⌕"
                            color: Theme.uiTextSub
                            font.family: Theme.uiMonoFamily; font.pixelSize: 13
                        }

                        TextInput {
                            id: scInput
                            anchors.left: parent.left; anchors.leftMargin: 30
                            anchors.right: scClear.left; anchors.rightMargin: 8
                            anchors.top: parent.top; anchors.bottom: parent.bottom
                            verticalAlignment: Text.AlignVCenter
                            color: Theme.uiText
                            font.family: Theme.uiMonoFamily; font.pixelSize: 12
                            clip: true
                            text: tabRoot.filterText
                            onTextChanged: tabRoot.filterText = text
                            Keys.onEscapePressed: tabRoot.filterText = ""
                        }

                        Text {
                            visible: scInput.text.length === 0
                            anchors.left: scInput.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Filter shortcuts, prefixes, or gestures..."
                            color: Theme.uiTextDim
                            font.family: Theme.uiMonoFamily; font.pixelSize: 11
                        }

                        Rectangle {
                            id: scClear
                            visible: scInput.text.length > 0
                            anchors.right: parent.right; anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: 20; height: 20
                            radius: Theme.chromeIsSlanted ? 0 : 4
                            color: scClrM.containsMouse ? Theme.surfaceHover : "transparent"
                            Text { anchors.centerIn: parent; text: "✕"; color: Theme.uiTextSub; font.pixelSize: 10 }
                            MouseArea {
                                id: scClrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { tabRoot.filterText = ""; scInput.forceActiveFocus() }
                            }
                        }
                    }
                }
            }

            Repeater {
                model: tabRoot.filteredGroups
                SettingCard {
                    required property var modelData
                    title: modelData.group.toUpperCase()
                    subtitle: modelData.items.length + " entries"
                    titleColor: Theme.gold

                    Flow {
                        id: scFlow
                        width: parent.width
                        spacing: 8
                        readonly property int cols: tabRoot.width < 640 ? 1 : 2
                        readonly property int cellW: Math.floor((width - (cols - 1) * 8) / cols)

                        Repeater {
                            model: modelData.items
                            Rectangle {
                                required property var modelData
                                width: scFlow.cellW
                                height: Math.max(54, scItemCol.implicitHeight + 16)
                                radius: Theme.chromeIsSlanted ? 0 : 6
                                color: Theme.surfaceDeep
                                border.color: Theme.gridLine
                                border.width: 1

                                Column {
                                    id: scItemCol
                                    anchors.left: parent.left; anchors.leftMargin: 10
                                    anchors.right: parent.right; anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 3

                                    Row {
                                        width: parent.width
                                        spacing: 8
                                        Rectangle {
                                            width: keyTxt.implicitWidth + 12
                                            height: 20
                                            radius: Theme.chromeIsSlanted ? 0 : 4
                                            color: Qt.alpha(Theme.blue, 0.25)
                                            border.color: Theme.blue
                                            border.width: 1
                                            Text {
                                                id: keyTxt
                                                anchors.centerIn: parent
                                                text: modelData.keys
                                                color: Theme.uiText
                                                font.family: Theme.uiMonoFamily
                                                font.pixelSize: 10
                                                font.bold: true
                                                textFormat: Text.PlainText
                                            }
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: Math.max(40, parent.width - keyTxt.implicitWidth - 20)
                                            elide: Text.ElideRight
                                            text: modelData.title
                                            color: Theme.uiText
                                            font.family: Theme.uiMonoFamily
                                            font.pixelSize: 11
                                            font.bold: true
                                            textFormat: Text.PlainText
                                        }
                                    }

                                    Text {
                                        width: parent.width
                                        wrapMode: Text.Wrap
                                        text: modelData.desc
                                        color: Theme.uiTextSub
                                        font.family: Theme.uiMonoFamily
                                        font.pixelSize: 10
                                        textFormat: Text.PlainText
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: tabRoot.filteredGroups.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                topPadding: 20
                text: "No shortcuts match \"" + tabRoot.filterText + "\"."
                color: Theme.textOnCanvas
                opacity: 0.72
                font.family: Theme.uiMonoFamily
                font.pixelSize: 12
                textFormat: Text.PlainText
            }
        }
    }
}
