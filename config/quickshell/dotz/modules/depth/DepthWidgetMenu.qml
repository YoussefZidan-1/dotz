import QtQuick
import qs.theme
import qs.components
import qs.services
import "../../utils/depthPresets.js" as Presets
import "../../utils/widgetRegistry.js" as WidgetRegistry

// Rich spring-animated WIDGET STUDIO with Sonic Mania category tabs:
//   ALL | CLOCKS | CAVA | MUSIC | SAVED
// Live miniature previews for every built-in preset (7 Clocks + 6 CAVA + 4 Music)
// plus user-saved custom widgets, active toggles, and a ⚙ Settings Knob on each!
Slant {
    id: menu

    property bool open: false
    property string activeTab: "all"   // "all", "clocks", "cava", "music", "saved"
    signal draggedTo(real nx, real ny)
    property bool headerDragging: false
    property real hdStartMX: 0
    property real hdStartMY: 0
    property real hdStartX: 0
    property real hdStartY: 0

    readonly property var pluginPresets: {
        const list = PluginManager.widgetPlugins || []
        const out = []
        for (let i = 0; i < list.length; i++) {
            const w = list[i]
            if (!w || !w.id) continue
            const defs = WidgetRegistry.defaultsFor(w.id)
            out.push(Object.assign({}, defs, {
                id: "plugin_" + w.id,
                category: "plugins",
                name: String(w.name || w.id),
                desc: String(w.description || "Drop-in widget plugin"),
                type: String(w.id)
            }))
        }
        return out
    }
    readonly property var allBuiltins: Presets.BUILTIN_PRESETS.concat(menu.pluginPresets)
    readonly property var filteredBuiltins: {
        if (activeTab === "saved") return []
        if (activeTab === "all") return menu.allBuiltins
        return menu.allBuiltins.filter(p => p.category === activeTab)
    }
    readonly property var filteredSaved: {
        const _v = Depth.presetsVersion
        if (activeTab !== "all" && activeTab !== "saved") return []
        return Depth.customPresets
    }
    readonly property int countClocks: Presets.BUILTIN_PRESETS.filter(p => p.category === "clocks").length
    readonly property int countCava: Presets.BUILTIN_PRESETS.filter(p => p.category === "cava").length
    readonly property int countMusic: Presets.BUILTIN_PRESETS.filter(p => p.category === "music").length
    readonly property int countPlugins: menu.pluginPresets.length

    width: 468
    height: 600
    slant: 12
    fill: Theme.surfaceDark
    borderColor: Theme.gold
    borderWidth: 3
    shadowVisible: true
    shadowColor: Theme.ink
    shadowX: 8
    shadowY: 8
    padLeft: 16
    padRight: 16
    padTop: 14
    padBottom: 14

    scale: open ? 1.0 : 0.90
    opacity: open ? 1.0 : 0.0
    visible: opacity > 0.01
    transformOrigin: Item.Left

    Behavior on scale { SpringAnimation { spring: 6.2; damping: 0.34; mass: 0.72 } }
    Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

    // Swallow clicks AND stray wheel events so scrolling inside never scales widgets!
    MouseArea {
        anchors.fill: parent
        onWheel: (w) => { w.accepted = true }
    }

    function previewScaleFor(p) {
        const t = p ? String(p.type || "full") : "full"
        if (t === "stacked") return 0.19
        if (t === "hour") return 0.17
        return WidgetRegistry.previewScaleFor(t)
    }

    function categoryColor(cat) {
        if (cat === "cava") return Theme.cyan
        if (cat === "music") return Theme.green
        if (cat === "plugins") return Theme.blue
        return Theme.gold
    }

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 10

        // Draggable header row with bold close X
        Item {
            width: parent.width
            height: 34

            MouseArea {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.rightMargin: 44
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                preventStealing: true
                cursorShape: menu.headerDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                onPressed: (m) => {
                    const pt = mapToItem(menu.parent, m.x, m.y)
                    menu.headerDragging = true
                    menu.hdStartMX = pt.x; menu.hdStartMY = pt.y
                    menu.hdStartX = menu.x; menu.hdStartY = menu.y
                }
                onPositionChanged: (m) => {
                    if (!menu.headerDragging) return
                    const pt = mapToItem(menu.parent, m.x, m.y)
                    menu.draggedTo(menu.hdStartX + (pt.x - menu.hdStartMX), menu.hdStartY + (pt.y - menu.hdStartMY))
                }
                onReleased: menu.headerDragging = false
                onCanceled: menu.headerDragging = false
            }

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12
                CutoutText {
                    text: "WIDGET STUDIO"
                    color: Theme.gold
                    outlineColor: Theme.ink
                    shadowColor: Theme.ink
                    outlineWidth: 2
                    shadowX: 1.5
                    shadowY: 2
                    shadowSteps: 1
                    font.family: Theme.titleFamily
                    font.pixelSize: 22
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: "Click to add"
                    color: Theme.white
                    opacity: 0.72
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 10
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            ManiaButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "X"
                danger: true
                fontSize: 11; barHeight: 24; popRoom: 5; minWidth: 32; slant: 6; shadowSize: 2
                onClicked: Depth.widgetMenuOpen = false
            }
        }

        // Authentic Sonic Mania slanted Category Tabs!
        Flow {
            width: parent.width
            spacing: 8

            Repeater {
                model: [
                    { id: "all",     label: "ALL (" + menu.allBuiltins.length + ")" },
                    { id: "clocks",  label: "CLOCKS (" + menu.countClocks + ")" },
                    { id: "cava",    label: "CAVA (" + menu.countCava + ")" },
                    { id: "music",   label: "MUSIC (" + menu.countMusic + ")" },
                    { id: "plugins", label: "PLUGINS (" + menu.countPlugins + ")" },
                    { id: "saved",   label: "SAVED (" + Depth.customPresets.length + ")" }
                ]
                ManiaButton {
                    required property var modelData
                    text: modelData.label
                    accent: menu.activeTab === modelData.id
                    quiet: menu.activeTab !== modelData.id
                    fontSize: 10
                    barHeight: 22
                    popRoom: 5
                    minWidth: 72
                    slant: 6
                    shadowSize: menu.activeTab === modelData.id ? 2 : 1
                    onClicked: {
                        menu.activeTab = modelData.id
                        catFlick.contentY = 0
                    }
                }
            }
        }

        // Scrollable catalog with auto-expanding ManiaScrollBar (fills left-side drawer height!)
        Item {
            width: parent.width
            height: Math.max(220, menu.height - 156)

            Flickable {
                id: catFlick
                anchors.fill: parent
                contentWidth: width
                contentHeight: innerCol.implicitHeight + 12
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: innerCol
                    width: catFlick.width - 10
                    spacing: 12

                // 1) ACTIVE WIDGETS (with category dot, ON/OFF, ⚙ Knob, Delete!)
                Text {
                    text: "ACTIVE ON DESKTOP (" + Depth.widgets.length + ")"
                    color: Theme.cyan
                    font.family: Theme.monoFamily
                    font.pixelSize: 10
                }
                Column {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: { const _v = Depth.widgetsVersion; return Depth.widgets }
                        Slant {
                            id: aRow
                            required property var modelData
                            readonly property bool sel: Depth.selectedWidgetId === modelData.id
                            readonly property bool on: !!modelData.enabled
                            readonly property string cat: WidgetRegistry.categoryFor(modelData ? modelData.type : "full")
                            width: parent.width
                            height: 36
                            slant: 7
                            fill: sel ? Theme.blue : (aM.containsMouse ? Theme.surfaceHover : Theme.ink)
                            borderColor: sel ? Theme.gold : Theme.gridLine
                            borderWidth: sel ? 2 : 1
                            shadowVisible: false
                            padLeft: 12
                            padRight: 10

                            MouseArea {
                                id: aM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Depth.selectedWidgetId = aRow.modelData.id
                            }

                            Item {
                                anchors.fill: parent
                                z: 2

                                Row {
                                    id: leftInfo
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8

                                    Rectangle {
                                        width: 10; height: 10; radius: 5
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: aRow.modelData.color || Theme.white
                                        border.color: Theme.ink; border.width: 1
                                    }
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: catLbl.implicitWidth + 10
                                        height: 18; radius: 3
                                        color: Qt.alpha(menu.categoryColor(aRow.cat), 0.22)
                                        border.color: menu.categoryColor(aRow.cat)
                                        border.width: 1
                                        Text {
                                            id: catLbl
                                            anchors.centerIn: parent
                                            text: aRow.cat.toUpperCase()
                                            color: menu.categoryColor(aRow.cat)
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 10
                                        }
                                    }
                                }

                                Text {
                                    anchors.left: leftInfo.right
                                    anchors.leftMargin: 8
                                    anchors.right: rightBtns.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: aRow.modelData.name
                                    elide: Text.ElideRight
                                    color: aRow.sel ? Theme.gold : (aRow.on ? Theme.white : Theme.textDim)
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 11
                                    font.bold: aRow.sel
                                    textFormat: Text.PlainText
                                }

                                Row {
                                    id: rightBtns
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6

                                    ManiaButton {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: aRow.on ? "ON" : "OFF"
                                        accent: aRow.on
                                        quiet: !aRow.on
                                        fontSize: 10; barHeight: 20; popRoom: 5; minWidth: 42; slant: 5; shadowSize: 1
                                        onClicked: Depth.toggleWidgetEnabled(aRow.modelData.id)
                                    }
                                    ManiaButton {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: ""
                                        iconKind: "gear"
                                        fontSize: 11; barHeight: 20; popRoom: 5; minWidth: 32; slant: 5; shadowSize: 1
                                        onClicked: Depth.openInspector(aRow.modelData.id)
                                    }
                                    ManiaButton {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "X"
                                        danger: true
                                        fontSize: 10; barHeight: 20; popRoom: 5; minWidth: 28; slant: 5; shadowSize: 1
                                        onClicked: Depth.removeWidget(aRow.modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }

                // 2) BUILT-IN PRESET PLUGINS (kept instantiated once -> 0ms instant tab switches!)
                Text {
                    visible: menu.filteredBuiltins.length > 0
                    text: (menu.activeTab === "all" ? "ALL PRESET PLUGINS" : (menu.activeTab.toUpperCase() + " PRESETS")) + " (" + menu.filteredBuiltins.length + ")"
                    color: menu.categoryColor(menu.activeTab)
                    font.family: Theme.monoFamily
                    font.pixelSize: 10
                }
                Flow {
                    visible: menu.activeTab !== "saved"
                    width: parent.width
                    spacing: 10

                    Repeater {
                        model: menu.allBuiltins
                        Rectangle {
                            id: card
                            required property var modelData
                            readonly property bool tabMatch: menu.activeTab === "all" || menu.activeTab === modelData.category
                            readonly property color catCol: menu.categoryColor(modelData.category)
                            visible: tabMatch
                            width: Math.floor((innerCol.width - 10) / 2)
                            height: 112
                            color: cM.containsMouse ? Theme.surfaceHover : Theme.surfaceDeep
                            border.color: cM.containsMouse ? Theme.gold : Theme.gridLine
                            border.width: cM.containsMouse ? 2.5 : 1.5
                            scale: cM.containsMouse ? 1.03 : 1.0
                            Behavior on scale { SpringAnimation { spring: 6.5; damping: 0.35 } }

                            // Lightweight lazy miniature preview (only instantiates when menu is open!)
                            Item {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 72
                                clip: true

                                Loader {
                                    anchors.centerIn: parent
                                    active: menu.visible && card.tabMatch
                                    asynchronous: true
                                    sourceComponent: DepthWidgetItem {
                                        widget: card.modelData
                                        previewMode: true
                                        uiScale: menu.previewScaleFor(card.modelData)
                                    }
                                }

                                // Tiny category tag top-right
                                Rectangle {
                                    anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4
                                    width: bTxt.implicitWidth + 10; height: 18; radius: 2
                                    color: Qt.alpha(Theme.ink, 0.78)
                                    border.color: card.catCol; border.width: 1
                                    Text {
                                        id: bTxt; anchors.centerIn: parent
                                        text: String(card.modelData.category || "clock").toUpperCase()
                                        color: card.catCol
                                        font.family: Theme.monoFamily; font.pixelSize: 10
                                    }
                                }
                            }

                            Rectangle {
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                height: 40
                                color: cM.containsMouse ? Theme.blue : Theme.ink
                                Column {
                                    anchors.left: parent.left; anchors.leftMargin: 8
                                    anchors.right: parent.right; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    Text {
                                        text: card.modelData.name
                                        elide: Text.ElideRight; width: parent.width
                                        color: cM.containsMouse ? Theme.gold : Theme.white
                                        font.family: Theme.displayFamily; font.pixelSize: 12
                                    }
                                    Text {
                                        text: card.modelData.desc
                                        elide: Text.ElideRight; width: parent.width
                                        color: Theme.textSub
                                        font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                    }
                                }
                            }

                            MouseArea {
                                id: cM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const added = Depth.addWidgetFromPreset(card.modelData)
                                    Depth.selectedWidgetId = added.id
                                }
                            }
                        }
                    }
                }

                // 3) USER-SAVED CUSTOM PRESETS
                Text {
                    visible: menu.activeTab === "saved" || menu.filteredSaved.length > 0
                    text: "YOUR SAVED WIDGETS (" + menu.filteredSaved.length + ")"
                    color: Theme.green
                    font.family: Theme.monoFamily
                    font.pixelSize: 10
                }
                Text {
                    visible: menu.activeTab === "saved" && menu.filteredSaved.length === 0
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: "No saved custom widgets yet. Open STYLE on any widget and click SAVE AS NEW."
                    color: Theme.textSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                }
                Grid {
                    visible: menu.filteredSaved.length > 0
                    width: parent.width
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 10

                    Repeater {
                        model: menu.filteredSaved
                        Rectangle {
                            id: uCard
                            required property var modelData
                            width: Math.floor((innerCol.width - 10) / 2)
                            height: 112
                            color: uM.containsMouse ? Theme.surfaceHover : Theme.surfaceDeep
                            border.color: uM.containsMouse ? Theme.green : Theme.gridLine
                            border.width: uM.containsMouse ? 2.5 : 1.5
                            scale: uM.containsMouse ? 1.03 : 1.0
                            Behavior on scale { SpringAnimation { spring: 6.5; damping: 0.35 } }

                            Item {
                                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                height: 72; clip: true
                                Loader {
                                    anchors.centerIn: parent
                                    active: menu.visible && (menu.activeTab === "all" || menu.activeTab === "saved")
                                    asynchronous: true
                                    sourceComponent: DepthWidgetItem {
                                        widget: uCard.modelData
                                        previewMode: true
                                        uiScale: menu.previewScaleFor(uCard.modelData)
                                    }
                                }
                            }

                            Rectangle {
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                height: 40
                                color: uM.containsMouse ? Theme.green : Theme.ink
                                Text {
                                    anchors.left: parent.left; anchors.leftMargin: 8
                                    anchors.right: parent.right; anchors.rightMargin: 32
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: uCard.modelData.name
                                    elide: Text.ElideRight
                                    color: Theme.white
                                    font.family: Theme.displayFamily; font.pixelSize: 12
                                }
                            }

                            MouseArea {
                                id: uM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: Depth.addWidgetFromPreset(uCard.modelData)
                            }

                            Rectangle {
                                z: 5; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 8
                                width: 20; height: 20; radius: 10
                                color: udM.containsMouse ? Theme.gold : Theme.red
                                border.color: Theme.ink; border.width: 1.5
                                Text { anchors.centerIn: parent; text: "X"; color: Theme.ink; font.family: Theme.displayFamily; font.pixelSize: 10 }
                                MouseArea {
                                    id: udM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: Depth.deleteCustomPreset(uCard.modelData.id)
                                }
                            }
                        }
                    }
                }
            }
            }

            ManiaScrollBar { flick: catFlick }
        }
    }
}
