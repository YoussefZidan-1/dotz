import QtQuick
import qs.theme
import qs.services
import qs.core.kit

// Separated UI Skin vs Color Theme live mix-and-match surface (zero coupling!).
DotzPanel {
    id: root

    property string colorFilter: "all" // "all" | "dark" | "light" | "custom"
    readonly property string recThemeId: String((PluginManager.activeUi && PluginManager.activeUi.recommendedColorTheme) || "")
    readonly property var filteredColors: {
        const list = Theme.catalog || []
        if (root.colorFilter === "all") return list
        if (root.colorFilter === "custom") {
            return list.filter(t => t.source === "user" || t.source === "user-legacy" || String(t.path || "").indexOf("/.config/dotz/themes/") >= 0)
        }
        return list.filter(t => t.kind === root.colorFilter)
    }

    padding: 16
    implicitWidth: 680
    implicitHeight: 500

    Column {
        anchors.fill: parent
        spacing: 14

        DotzHeader {
            text: "Mix & Match Look"
            subtitle: "UI Skin and Color Theme are completely independent — combine any skin with any palette."
        }

        // Section 1: UI Skin Plugins
        DotzCard {
            width: parent.width
            padding: 12
            Column {
                width: parent.width
                spacing: 8
                Text {
                    text: "UI SKIN"
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 10
                    font.bold: true
                }
                Flow {
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: PluginManager.uiPlugins
                        DotzButton {
                            required property var modelData
                            text: String(modelData.name || modelData.id)
                            compact: true
                            active: PluginManager.activeUiId === modelData.id
                            variant: PluginManager.activeUiId === modelData.id ? "primary" : "default"
                            onClicked: PluginManager.setUiPlugin(modelData.id)
                        }
                    }
                }
            }
        }

        // Section 2: Color Themes
        DotzCard {
            width: parent.width
            height: Math.max(160, parent.height - 170)
            padding: 12

            Column {
                anchors.fill: parent
                spacing: 10

                Item {
                    width: parent.width
                    height: 26
                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "COLOR THEME (" + root.filteredColors.length + ")"
                        color: Theme.uiTextSub
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 10
                        font.bold: true
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Repeater {
                            model: ["all", "dark", "light", "custom"]
                            DotzButton {
                                required property string modelData
                                text: modelData.toUpperCase()
                                compact: true
                                active: root.colorFilter === modelData
                                variant: root.colorFilter === modelData ? "primary" : "ghost"
                                onClicked: root.colorFilter = modelData
                            }
                        }
                    }
                }

                Flickable {
                    id: palFlick
                    width: parent.width
                    height: Math.max(80, parent.height - 36)
                    contentHeight: palFlow.implicitHeight
                    clip: true

                    Flow {
                        id: palFlow
                        width: parent.width
                        spacing: 8
                        readonly property int cols: Math.max(2, Math.floor((width + 8) / 140))

                        Repeater {
                            model: root.filteredColors
                            Rectangle {
                                required property var modelData
                                readonly property bool sel: Theme.requested === modelData.id
                                readonly property bool isRec: root.recThemeId.length > 0 && root.recThemeId === modelData.id
                                width: Math.max(100, Math.floor((palFlow.width - (palFlow.cols - 1) * 8) / palFlow.cols))
                                height: 54
                                radius: 6
                                color: sel ? Theme.surfaceHover : Theme.surface
                                border.color: sel ? Theme.secondary : (isRec ? Theme.accent : Theme.border)
                                border.width: sel ? 2 : 1

                                Column {
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 5
                                    Row {
                                        width: parent.width
                                        spacing: 4
                                        Text {
                                            width: parent.width - (parent.parent.parent.isRec ? 30 : 0)
                                            elide: Text.ElideRight
                                            text: modelData.name
                                            color: Theme.uiText
                                            font.family: Theme.uiMonoFamily
                                            font.pixelSize: 11
                                            font.bold: true
                                            textFormat: Text.PlainText
                                        }
                                        Text {
                                            visible: parent.parent.parent.isRec
                                            text: "REC"
                                            color: Theme.accent
                                            font.family: Theme.uiMonoFamily
                                            font.pixelSize: 9
                                            font.bold: true
                                        }
                                    }
                                    Row {
                                        spacing: 3
                                        Rectangle { width: 16; height: 10; radius: 2; color: modelData.c || Theme.bg }
                                        Rectangle { width: 16; height: 10; radius: 2; color: modelData.s || Theme.surface }
                                        Rectangle { width: 16; height: 10; radius: 2; color: modelData.b || Theme.accent }
                                        Rectangle { width: 16; height: 10; radius: 2; color: modelData.g || Theme.secondary }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Config.setValues({ "theme.active": modelData.id, "plugins.activeThemePath": "" })
                                        if (ThemeEngine.enabled) ThemeEngine.applyNow(false)
                                    }
                                }
                            }
                        }
                    }

                    DotzScrollBar { flick: palFlick }
                }
            }
        }
    }
}
