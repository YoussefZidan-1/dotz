import QtQuick
import qs.theme
import qs.components
import qs.services
import "../../utils/barWidgets.js" as BarWidgets

// Unified Plugin Studio tab inside Settings:
// Switch live between full QML UI Shell plugins (Sonic Mania <-> Minecraft Classic),
// inspect Color Palette plugins, and see installed Widget plugins!
Item {
    id: tabRoot
    required property var host
    width: parent ? parent.width : 600
    implicitHeight: innerSlide.height
    height: implicitHeight

    Component.onCompleted: PluginManager.refresh()
    onVisibleChanged: if (visible) PluginManager.refresh()

    ManiaSlideItem {
        id: innerSlide
        visible: true
        width: tabRoot.width
        height: col.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: col
            width: parent.width
            spacing: 14

            Item {
                width: parent.width; height: 34
                CutoutText {
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                    text: "PLUGINS"
                    color: Theme.gold; outlineColor: Theme.ink; shadowColor: Theme.ink
                    outlineWidth: 2.5; shadowX: 2; shadowY: 2.5; shadowSteps: 2
                    font.family: Theme.titleFamily; font.pixelSize: 28
                }
                ManiaButton {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: "RESCAN"
                    popOut: false; quiet: true; fontSize: 10; barHeight: 24; minWidth: 74; slant: 5; shadowSize: 1
                    onClicked: PluginManager.refresh()
                }
            }

            // 1) UI SHELL PLUGINS (full alternate QML shells!)
            SettingCard {
                Text { text: "UI SHELL PLUGINS"; color: Theme.gold; font.family: Theme.displayFamily; font.pixelSize: 13 }
                Text {
                    width: parent.width; wrapMode: Text.Wrap
                    text: "Swap the entire desktop shell layout, bar position, bevel components, and bundled color system live. Drop user plugins into ~/.config/dotz/plugins/ui/<id>/."
                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }

                Repeater {
                    model: PluginManager.uiPlugins
                    Rectangle {
                        id: pCard
                        required property var modelData
                        readonly property bool isActive: PluginManager.activeUiId === modelData.id
                        readonly property var pv: modelData.preview || ({})
                        width: parent.width
                        height: 82
                        color: isActive ? Qt.alpha(Theme.blue, 0.35) : Theme.surfaceDeep
                        border.color: isActive ? Theme.gold : Theme.gridLine
                        border.width: isActive ? 2 : 1.5

                        Row {
                            anchors.left: parent.left; anchors.leftMargin: 12
                            anchors.right: actBtn.left; anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12

                            // Live miniature swatch block representing the shell plugin
                            Rectangle {
                                width: 64; height: 50
                                color: pCard.pv.bg || "#161D3A"
                                border.color: "#1E1E1E"; border.width: 2
                                Rectangle {
                                    anchors.left: parent.left; anchors.right: parent.right
                                    anchors.top: pCard.modelData.barPosition === "bottom" ? undefined : parent.top
                                    anchors.bottom: pCard.modelData.barPosition === "bottom" ? parent.bottom : undefined
                                    height: 11
                                    color: pCard.pv.surface || "#111730"
                                }
                                Row {
                                    anchors.centerIn: parent; spacing: 3
                                    Rectangle { width: 10; height: 10; color: pCard.pv.accent || "#2149C9"; border.color: "#000000"; border.width: 1 }
                                    Rectangle { width: 10; height: 10; color: pCard.pv.gold || "#EBC846"; border.color: "#000000"; border.width: 1 }
                                }
                            }

                            Column {
                                width: Math.max(120, parent.width - 78)
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 3
                                Row {
                                    spacing: 8
                                    Text { text: pCard.modelData.name; color: pCard.isActive ? Theme.gold : Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true }
                                    Rectangle {
                                        width: posTxt.implicitWidth + 10; height: 16; anchors.verticalCenter: parent.verticalCenter
                                        color: Theme.tagFill; border.color: Theme.gridLine; border.width: 1
                                        Text { id: posTxt; anchors.centerIn: parent; text: String(pCard.modelData.barPosition || "top").toUpperCase() + " BAR"; color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 8; font.bold: true }
                                    }
                                    Text { text: "v" + pCard.modelData.version; color: Theme.uiTextDim; font.family: Theme.uiMonoFamily; font.pixelSize: 9; anchors.verticalCenter: parent.verticalCenter }
                                }
                                Text {
                                    width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                                    text: pCard.modelData.description
                                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                }
                            }
                        }

                        ManiaButton {
                            id: actBtn
                            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                            text: pCard.isActive ? "ACTIVE" : "ACTIVATE"
                            popOut: false
                            accent: pCard.isActive
                            quiet: !pCard.isActive
                            fontSize: 10; barHeight: 26; minWidth: 88; slant: 5; shadowSize: 1
                            onClicked: {
                                PluginManager.setUiPlugin(pCard.modelData.id)
                                tabRoot.host.flashSaved()
                            }
                        }
                    }
                }
            }

            // 1.5) AUTO-GENERATED DECLARATIVE SETTINGS FOR ACTIVE UI PLUGIN!
            SettingCard {
                readonly property var schema: (PluginManager.activeUi && Array.isArray(PluginManager.activeUi.settings)) ? PluginManager.activeUi.settings : []
                visible: schema.length > 0
                Text {
                    text: String((PluginManager.activeUi && PluginManager.activeUi.name) || "PLUGIN").toUpperCase() + " SETTINGS"
                    color: Theme.gold; font.family: Theme.displayFamily; font.pixelSize: 13
                }
                Text {
                    width: parent.width; wrapMode: Text.Wrap
                    text: "Generated automatically from this plugin's manifest.json — saved to config.json."
                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }

                Repeater {
                    model: parent.schema
                    Column {
                        id: sItem
                        required property var modelData
                        required property int index
                        readonly property string pid: PluginManager.activeUiId
                        readonly property var curVal: PluginManager.getSetting(pid, modelData.key, modelData.default)
                        width: parent.width
                        spacing: 6

                        Rectangle { visible: sItem.index > 0; width: parent.width; height: 1; color: Theme.gridLine }

                        SettingRow {
                            title: String(sItem.modelData.label || sItem.modelData.key)
                            desc: String(sItem.modelData.desc || "")

                            TogglePill {
                                visible: sItem.modelData.type === "bool"
                                checked: !!sItem.curVal
                                onToggled: {
                                    PluginManager.setSetting(sItem.pid, sItem.modelData.key, !sItem.curVal)
                                    tabRoot.host.flashSaved()
                                }
                            }

                            Stepper {
                                visible: sItem.modelData.type === "int"
                                value: Number(sItem.curVal)
                                minVal: Number(sItem.modelData.min !== undefined ? sItem.modelData.min : 0)
                                maxVal: Number(sItem.modelData.max !== undefined ? sItem.modelData.max : 100)
                                step: Number(sItem.modelData.step !== undefined ? sItem.modelData.step : 1)
                                suffix: String(sItem.modelData.suffix || "")
                                onStepped: (v) => {
                                    PluginManager.setSetting(sItem.pid, sItem.modelData.key, Math.round(v))
                                    tabRoot.host.flashSaved()
                                }
                            }

                            Row {
                                visible: sItem.modelData.type === "choice"
                                spacing: 5
                                Repeater {
                                    model: (sItem.modelData.options && Array.isArray(sItem.modelData.options)) ? sItem.modelData.options : []
                                    ManiaButton {
                                        required property string modelData
                                        text: modelData.toUpperCase()
                                        popOut: false
                                        accent: String(sItem.curVal) === modelData
                                        quiet: String(sItem.curVal) !== modelData
                                        fontSize: 9; barHeight: 22; minWidth: 58; slant: 4; shadowSize: 1
                                        onClicked: {
                                            PluginManager.setSetting(sItem.pid, sItem.modelData.key, modelData)
                                            tabRoot.host.flashSaved()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 1.75) LIVE BAR / DOCK WIDGET LAYOUT EDITOR (shared across ALL UI plugins!)
            SettingCard {
                Item {
                    width: parent.width; height: 22
                    Text {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        text: "DOCK / BAR WIDGET LAYOUT"
                        color: Theme.cyan; font.family: Theme.displayFamily; font.pixelSize: 13
                    }
                    ManiaButton {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: "RESET"
                        popOut: false; quiet: true; fontSize: 9; barHeight: 20; minWidth: 60; slant: 4; shadowSize: 1
                        onClicked: {
                            PluginManager.resetLayout()
                            tabRoot.host.flashSaved()
                        }
                    }
                }
                Text {
                    width: parent.width; wrapMode: Text.Wrap
                    text: "Toggle widgets live for " + String((PluginManager.activeUi && PluginManager.activeUi.name) || "active skin") + ". Overrides manifest.json inside config.json."
                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }
                Flow {
                    width: parent.width; spacing: 6
                    Repeater {
                        model: ["hub", "launcher", "settings", "workspaces", "media", "volume", "control", "notifications", "clock", "power"]
                        ManiaButton {
                            required property string modelData
                            readonly property var wMeta: BarWidgets.meta(modelData)
                            readonly property bool enabled: PluginManager.hasWidget(modelData)
                            text: (enabled ? "✓ " : "+ ") + String((wMeta && wMeta.label) || modelData).toUpperCase()
                            popOut: false
                            accent: enabled
                            quiet: !enabled
                            fontSize: 9; barHeight: 24; minWidth: 96; slant: 5; shadowSize: 1
                            onClicked: {
                                const defSec = (modelData === "hub" || modelData === "launcher" || modelData === "settings") ? "left"
                                    : (modelData === "workspaces" ? "center" : "right")
                                PluginManager.toggleWidget(modelData, defSec)
                                tabRoot.host.flashSaved()
                            }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                Repeater {
                    model: ["left", "center", "right"]
                    Row {
                        id: secRow
                        required property string modelData
                        readonly property var items: (PluginManager.activeLayout && Array.isArray(PluginManager.activeLayout[modelData]))
                            ? PluginManager.activeLayout[modelData]
                            : []
                        width: parent.width
                        spacing: 6

                        Text {
                            width: 54
                            anchors.verticalCenter: parent.verticalCenter
                            text: secRow.modelData.toUpperCase()
                            color: Theme.gold
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 9
                            font.bold: true
                        }
                        Flow {
                            width: Math.max(80, parent.width - 60)
                            spacing: 5
                            Text {
                                visible: secRow.items.length === 0
                                text: "(empty)"
                                color: Theme.textDim
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 9
                            }
                            Repeater {
                                model: secRow.items
                                Rectangle {
                                    id: wChip
                                    required property string modelData
                                    required property int index
                                    width: chipRow.implicitWidth + 10
                                    height: 22
                                    color: Theme.surfaceDeep
                                    border.color: Theme.gridLine
                                    border.width: 1
                                    Row {
                                        id: chipRow
                                        anchors.centerIn: parent
                                        spacing: 4
                                        Text {
                                            visible: wChip.index > 0
                                            text: "◀"
                                            color: Theme.cyan
                                            font.pixelSize: 9
                                            MouseArea {
                                                anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const arr = secRow.items.slice()
                                                    const tmp = arr[wChip.index - 1]
                                                    arr[wChip.index - 1] = arr[wChip.index]
                                                    arr[wChip.index] = tmp
                                                    PluginManager.setLayout(secRow.modelData, arr)
                                                    tabRoot.host.flashSaved()
                                                }
                                            }
                                        }
                                        Text {
                                            text: String(wChip.modelData).toUpperCase()
                                            color: Theme.white
                                            font.family: Theme.uiMonoFamily
                                            font.pixelSize: 9
                                            font.bold: true
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const order = ["left", "center", "right"]
                                                    const nextSec = order[(order.indexOf(secRow.modelData) + 1) % 3]
                                                    const srcArr = secRow.items.slice()
                                                    srcArr.splice(wChip.index, 1)
                                                    const dstArr = ((PluginManager.activeLayout && PluginManager.activeLayout[nextSec]) || []).slice()
                                                    dstArr.push(wChip.modelData)
                                                    PluginManager.setLayout(secRow.modelData, srcArr)
                                                    PluginManager.setLayout(nextSec, dstArr)
                                                    tabRoot.host.flashSaved()
                                                }
                                            }
                                        }
                                        Text {
                                            visible: wChip.index < secRow.items.length - 1
                                            text: "▶"
                                            color: Theme.cyan
                                            font.pixelSize: 9
                                            MouseArea {
                                                anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const arr = secRow.items.slice()
                                                    const tmp = arr[wChip.index + 1]
                                                    arr[wChip.index + 1] = arr[wChip.index]
                                                    arr[wChip.index] = tmp
                                                    PluginManager.setLayout(secRow.modelData, arr)
                                                    tabRoot.host.flashSaved()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 2) COLOR PALETTE PLUGINS
            SettingCard {
                Text { text: "COLOR PLUGINS (" + PluginManager.colorPlugins.length + ")"; color: Theme.cyan; font.family: Theme.displayFamily; font.pixelSize: 13 }
                Text {
                    visible: PluginManager.colorPlugins.length === 0
                    text: "Drop color plugins into ~/.config/dotz/plugins/colors/<id>/manifest.json"
                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }
                Flow {
                    width: parent.width; spacing: 8
                    Repeater {
                        model: PluginManager.colorPlugins
                        ManiaButton {
                            required property var modelData
                            text: modelData.name
                            popOut: false; quiet: true; fontSize: 10; barHeight: 24; minWidth: 110; slant: 5; shadowSize: 1
                            onClicked: {
                                PluginManager.setColorPlugin(modelData.id)
                                tabRoot.host.flashSaved()
                            }
                        }
                    }
                }
            }

            // 3) WIDGET PLUGINS
            SettingCard {
                Text { text: "WIDGET PLUGINS (" + PluginManager.widgetPlugins.length + ")"; color: Theme.green; font.family: Theme.displayFamily; font.pixelSize: 13 }
                Text {
                    visible: PluginManager.widgetPlugins.length === 0
                    text: "Ready for drop-in desktop widgets inside ~/.config/dotz/plugins/widgets/<id>/manifest.json (auto-registered into WidgetRegistry)."
                    width: parent.width; wrapMode: Text.Wrap
                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }
                Flow {
                    width: parent.width; spacing: 8
                    Repeater {
                        model: PluginManager.widgetPlugins
                        Slant {
                            required property var modelData
                            width: wtTxt.implicitWidth + 18; height: 24; slant: 5
                            fill: Qt.alpha(Theme.green, 0.2); borderColor: Theme.green; borderWidth: 1; shadowVisible: false
                            Text { id: wtTxt; anchors.centerIn: parent; text: modelData.name; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                        }
                    }
                }
            }
        }
    }
}
