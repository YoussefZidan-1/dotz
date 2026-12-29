import QtQuick
import qs.theme
import qs.components
import qs.services
import "../../utils/barWidgets.js" as BarWidgets

// Unified Desktop & Bar page:
//   1. Desktop Shell Style (UI Skins) + active skin settings
//   2. Bar / Dock Behavior + Visual Widget Layout (toggle, reorder, move sections) + Advanced sizing
//   3. Workspaces (with mini visual mockups)
//   4. Clock (live preview + swatch pills + Alarms shortcut)
//   5. Collapsed Extensions / Plugins drawer
Item {
    id: tabRoot
    required property var host
    width: parent ? parent.width : 600
    implicitHeight: innerSlide.height
    height: implicitHeight

    property bool showAdvBar: !!tabRoot.host.expandAdvanced
    property bool showExtensions: !!tabRoot.host.expandAdvanced

    readonly property var activeSkinSettings: (PluginManager.activeUi && Array.isArray(PluginManager.activeUi.settings))
        ? PluginManager.activeUi.settings
        : []

    function activeHasSetting(key) {
        for (let i = 0; i < activeSkinSettings.length; i++) {
            if (activeSkinSettings[i] && activeSkinSettings[i].key === key) return true
        }
        return false
    }

    ManiaSlideItem {
        id: innerSlide
        visible: true
        width: tabRoot.width
        height: dbCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: dbCol
            width: parent.width
            spacing: 14

            PageHeader {
                title: "Desktop & Bar"
                subtitle: "Choose your shell skin, bar widgets, workspace chips, and clock style."
                statusText: String((PluginManager.activeUi && PluginManager.activeUi.name) || PluginManager.activeUiId).toUpperCase()
                statusColor: Theme.cyan
            }

            // 1) DESKTOP SHELL STYLE (UI SKINS)
            SettingCard {
                title: "DESKTOP SHELL STYLE"
                subtitle: "Swap the entire shell layout and visual chrome live."
                titleColor: Theme.gold
                rowId: "skin_picker"
                highlighted: tabRoot.host.highlightRowId === "skin_picker"

                Grid {
                    width: parent.width
                    columns: width >= 560 ? 3 : 1
                    columnSpacing: 10
                    rowSpacing: 10
                    readonly property real cardW: Math.floor((width - (columns - 1) * columnSpacing) / columns)

                    Repeater {
                        model: PluginManager.uiPlugins
                        Rectangle {
                            id: uCard
                            required property var modelData
                            readonly property bool isActive: PluginManager.activeUiId === modelData.id
                            readonly property var pv: (modelData.preview && typeof modelData.preview === "object") ? modelData.preview : ({})
                            width: parent.cardW
                            height: 112
                            radius: Theme.radius > 0 ? 8 : 0
                            color: Theme.surfaceDeep
                            border.color: isActive ? Theme.gold : (uM.containsMouse ? Theme.cyan : Theme.gridLine)
                            border.width: isActive ? 2.5 : 1.5

                            // Mini bar preview in the skin's own preview palette
                            Rectangle {
                                id: skPrev
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 6
                                height: 42
                                radius: Theme.radius > 0 ? 4 : 0
                                color: uCard.pv.bg || Theme.canvas
                                border.color: Theme.ink; border.width: 1

                                Rectangle {
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.margins: 6
                                    y: uCard.modelData.barPosition === "bottom" ? (parent.height - 14) : 6
                                    height: 8
                                    color: uCard.pv.surface || Theme.surfaceDark
                                    Rectangle { x: 3; y: 2; width: 14; height: 4; color: uCard.pv.accent || Theme.blue }
                                    Rectangle { anchors.right: parent.right; anchors.rightMargin: 3; y: 2; width: 12; height: 4; color: uCard.pv.gold || Theme.gold }
                                }
                            }

                            Column {
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                anchors.leftMargin: 10; anchors.rightMargin: 10; anchors.bottomMargin: 8
                                spacing: 2
                                Row {
                                    width: parent.width; spacing: 6
                                    Text {
                                        width: parent.width - (uCard.isActive ? 54 : 0)
                                        elide: Text.ElideRight
                                        text: String(uCard.modelData.name || uCard.modelData.id)
                                        color: uCard.isActive ? Theme.gold : Theme.uiText
                                        font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                                    }
                                    Text {
                                        visible: uCard.isActive
                                        text: "ACTIVE"
                                        color: Theme.green; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                                    }
                                }
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    text: String(uCard.modelData.description || "")
                                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                }
                            }

                            MouseArea {
                                id: uM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    PluginManager.setUiPlugin(uCard.modelData.id)
                                    tabRoot.host.flashSaved()
                                }
                            }
                        }
                    }
                }

                // Optional orthogonal color suggestion (never auto-clobbers your active color theme!)
                Rectangle {
                    readonly property string recId: String((PluginManager.activeUi && PluginManager.activeUi.recommendedColorTheme) || "")
                    visible: recId.length > 0 && Theme.requested !== recId
                    width: parent.width
                    height: Math.max(38, recFlow.implicitHeight + 14)
                    radius: Theme.chromeIsSlanted ? 0 : 6
                    color: Theme.surfaceDeep
                    border.color: Theme.gridLine
                    border.width: 1

                    Flow {
                        id: recFlow
                        anchors.left: parent.left; anchors.leftMargin: 12
                        anchors.right: parent.right; anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        Text {
                            height: 24; verticalAlignment: Text.AlignVCenter
                            text: "Recommended palette for " + String((PluginManager.activeUi && PluginManager.activeUi.name) || "this skin") + ": " + parent.parent.recId
                            color: Theme.uiTextSub
                            font.family: Theme.uiMonoFamily; font.pixelSize: 11
                            textFormat: Text.PlainText
                        }
                        ManiaButton {
                            text: "Try Recommended Colors"
                            popOut: false; accent: true; fontSize: 10; barHeight: 24; hPadding: 10; minWidth: 150
                            slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                            onClicked: {
                                Config.setValues({ "theme.active": parent.parent.recId, "plugins.activeThemePath": "" })
                                if (ThemeEngine.enabled) ThemeEngine.applyNow(false)
                                tabRoot.host.flashSaved()
                            }
                        }
                    }
                }

                // Active skin manifest settings (auto-generated!)
                Column {
                    visible: tabRoot.activeSkinSettings.length > 0
                    width: parent.width
                    spacing: 8

                    Rectangle { width: parent.width; height: 1; color: Theme.gridLine }

                    Repeater {
                        model: tabRoot.activeSkinSettings
                        SettingRow {
                            id: sItem
                            required property var modelData
                            readonly property string pid: PluginManager.activeUiId
                            readonly property var curVal: PluginManager.getSetting(pid, modelData.key, modelData.default)
                            rowId: "skin_settings"
                            highlighted: tabRoot.host.highlightRowId === "skin_settings"
                            wrapControls: sItem.modelData.type === "choice"
                            title: String(modelData.label || modelData.key)
                            desc: String(modelData.desc || "")

                            TogglePill {
                                visible: sItem.modelData.type === "bool"
                                checked: !!sItem.curVal
                                onToggled: {
                                    const next = !sItem.curVal
                                    PluginManager.setSetting(sItem.pid, sItem.modelData.key, next)
                                    if (sItem.modelData.key === "autoHide") Config.setValue("bar.autoHide", next)
                                    tabRoot.host.flashSaved()
                                }
                            }
                            Stepper {
                                visible: sItem.modelData.type === "int" || sItem.modelData.type === "number"
                                value: Number(sItem.curVal !== undefined ? sItem.curVal : 0)
                                minVal: Number(sItem.modelData.min !== undefined ? sItem.modelData.min : 0)
                                maxVal: Number(sItem.modelData.max !== undefined ? sItem.modelData.max : 100)
                                step: Number(sItem.modelData.step !== undefined ? sItem.modelData.step : 1)
                                suffix: String(sItem.modelData.suffix || "")
                                onStepped: (v) => {
                                    PluginManager.setSetting(sItem.pid, sItem.modelData.key, Math.round(v))
                                    tabRoot.host.flashSaved()
                                }
                            }
                            Flow {
                                visible: sItem.modelData.type === "choice"
                                width: sItem.stacked ? Math.max(120, sItem.width - (sItem.highlighted ? 16 : 0)) : undefined
                                spacing: 5
                                Repeater {
                                    model: Array.isArray(sItem.modelData.options) ? sItem.modelData.options : []
                                    ManiaButton {
                                        required property string modelData
                                        text: modelData.toUpperCase()
                                        popOut: false
                                        accent: String(sItem.curVal) === modelData
                                        quiet: String(sItem.curVal) !== modelData
                                        fontSize: 10; barHeight: 22; hPadding: 10; minWidth: 54; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                                        onClicked: {
                                            PluginManager.setSetting(sItem.pid, sItem.modelData.key, modelData)
                                            tabRoot.host.flashSaved()
                                        }
                                    }
                                }
                            }
                            Row {
                                visible: sItem.modelData.type === "string" || sItem.modelData.type === "color"
                                spacing: 6
                                Rectangle {
                                    visible: sItem.modelData.type === "color"
                                    width: 24; height: 24
                                    radius: Theme.chromeIsSlanted ? 0 : 4
                                    color: /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(String(sItem.curVal || "")) ? String(sItem.curVal) : Theme.surfaceHover
                                    border.color: Theme.ink; border.width: 1.5
                                }
                                Rectangle {
                                    width: sItem.modelData.type === "color" ? 96 : 160
                                    height: 24
                                    radius: Theme.chromeIsSlanted ? 0 : 4
                                    color: Theme.surfaceDeep
                                    border.color: sTextIn.activeFocus ? Theme.gold : Theme.gridLine
                                    border.width: 1.5
                                    TextInput {
                                        id: sTextIn
                                        anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                                        verticalAlignment: Text.AlignVCenter
                                        color: Theme.uiText
                                        font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                        text: String(sItem.curVal !== undefined ? sItem.curVal : "")
                                        onAccepted: {
                                            const v = text.trim()
                                            if (sItem.modelData.type === "color" && v && !/^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(v)) return
                                            PluginManager.setSetting(sItem.pid, sItem.modelData.key, v)
                                            tabRoot.host.flashSaved()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 2) BAR / DOCK LAYOUT & BEHAVIOR
            SettingCard {
                title: "BAR / DOCK LAYOUT & BEHAVIOR"
                titleColor: Theme.cyan
                rowId: "bar_section"
                highlighted: tabRoot.host.highlightRowId === "bar_section"

                SettingRow {
                    rowId: "bar_autohide"
                    highlighted: tabRoot.host.highlightRowId === "bar_autohide"
                    title: "Auto-Hide When Idle"
                    desc: "Slide the bar or hotbar away when idle and reveal on edge hover."
                    TogglePill {
                        checked: !!Config.get("bar.autoHide", false)
                        onToggled: {
                            const next = !Config.get("bar.autoHide", false)
                            Config.setValue("bar.autoHide", next)
                            if (tabRoot.activeHasSetting("autoHide")) {
                                PluginManager.setSetting(PluginManager.activeUiId, "autoHide", next)
                            }
                            tabRoot.host.flashSaved()
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    rowId: "bar_media"
                    highlighted: tabRoot.host.highlightRowId === "bar_media"
                    title: "Show Music Player Chip"
                    desc: "Keep the compact Now Playing chip visible even when no player is active."
                    TogglePill {
                        checked: Config.barAlwaysShowMedia
                        onToggled: {
                            const next = !Config.barAlwaysShowMedia
                            Config.setValue("bar.alwaysShowMedia", next)
                            if (tabRoot.activeHasSetting("showMediaWidget")) {
                                PluginManager.setSetting(PluginManager.activeUiId, "showMediaWidget", next)
                            }
                            tabRoot.host.flashSaved()
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }

                // Interactive Bar Widget Strip
                Column {
                    width: parent.width
                    spacing: 8
                    Item {
                        width: parent.width
                        height: Math.max(26, wlTitle.implicitHeight + 4, wlResetBtn.implicitHeight)
                        Text {
                            id: wlTitle
                            anchors.left: parent.left
                            anchors.right: wlResetBtn.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            wrapMode: Text.Wrap
                            text: "Widget Layout (click to toggle; ◀/▶ reorders; click name to move)"
                            color: tabRoot.host.highlightRowId === "bar_layout" ? Theme.gold : Theme.uiTextSub
                            font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true
                        }
                        ManiaButton {
                            id: wlResetBtn
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            text: "Reset"
                            popOut: false; quiet: true; fontSize: 10; barHeight: 22; hPadding: 10; minWidth: 58; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                            onClicked: { PluginManager.resetLayout(); tabRoot.host.flashSaved() }
                        }
                    }

                    Flow {
                        width: parent.width; spacing: 6
                        Repeater {
                            model: BarWidgets.allIds().filter(id => id !== "separator")
                            ManiaButton {
                                required property string modelData
                                readonly property var wMeta: BarWidgets.meta(modelData)
                                readonly property bool on: PluginManager.hasWidget(modelData)
                                text: (on ? "✓ " : "+ ") + String((wMeta && wMeta.label) || modelData)
                                popOut: false; accent: on; quiet: !on
                                fontSize: 10; barHeight: 24; hPadding: 10; minWidth: 78; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                                onClicked: {
                                    const defSec = (modelData === "hub" || modelData === "launcher" || modelData === "settings") ? "left"
                                        : (modelData === "workspaces" ? "center" : "right")
                                    PluginManager.toggleWidget(modelData, defSec)
                                    tabRoot.host.flashSaved()
                                }
                            }
                        }
                    }

                    Repeater {
                        model: ["left", "center", "right"]
                        Row {
                            id: secRow
                            required property string modelData
                            readonly property var items: (PluginManager.activeLayout && Array.isArray(PluginManager.activeLayout[modelData]))
                                ? PluginManager.activeLayout[modelData] : []
                            width: parent.width; spacing: 6
                            Text {
                                width: 58; anchors.verticalCenter: parent.verticalCenter
                                text: secRow.modelData.toUpperCase()
                                color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                            }
                            Flow {
                                width: Math.max(80, parent.width - 64); spacing: 5
                                Text {
                                    visible: secRow.items.length === 0
                                    text: "(empty)"; color: Theme.uiTextDim; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                }
                                Repeater {
                                    model: secRow.items
                                    Rectangle {
                                        id: wChip
                                        required property string modelData
                                        required property int index
                                        width: chipRow.implicitWidth + 12; height: 22
                                        radius: Theme.chromeIsSlanted ? 0 : 4
                                        color: Theme.surfaceDeep; border.color: Theme.gridLine; border.width: 1
                                        Row {
                                            id: chipRow; anchors.centerIn: parent; spacing: 5
                                            Text {
                                                visible: wChip.index > 0; text: "◀"; color: Theme.cyan; font.pixelSize: 10
                                                MouseArea {
                                                    anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        const arr = secRow.items.slice()
                                                        const tmp = arr[wChip.index - 1]; arr[wChip.index - 1] = arr[wChip.index]; arr[wChip.index] = tmp
                                                        PluginManager.setLayout(secRow.modelData, arr); tabRoot.host.flashSaved()
                                                    }
                                                }
                                            }
                                            Text {
                                                text: String(wChip.modelData).toUpperCase()
                                                color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        const order = ["left", "center", "right"]
                                                        const nextSec = order[(order.indexOf(secRow.modelData) + 1) % 3]
                                                        PluginManager.moveWidget(secRow.modelData, wChip.index, nextSec)
                                                        tabRoot.host.flashSaved()
                                                    }
                                                }
                                            }
                                            Text {
                                                visible: wChip.index < secRow.items.length - 1; text: "▶"; color: Theme.cyan; font.pixelSize: 10
                                                MouseArea {
                                                    anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        const arr = secRow.items.slice()
                                                        const tmp = arr[wChip.index + 1]; arr[wChip.index + 1] = arr[wChip.index]; arr[wChip.index] = tmp
                                                        PluginManager.setLayout(secRow.modelData, arr); tabRoot.host.flashSaved()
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
            }

            // Collapsed Advanced Bar Sizing
            SettingCard {
                title: "Advanced Bar Sizing"
                titleColor: Theme.uiTextSub
                collapsible: true
                expanded: tabRoot.showAdvBar
                onExpandedChanged: tabRoot.showAdvBar = expanded
                SettingRow {
                    rowId: "bar_reserve"
                    highlighted: tabRoot.host.highlightRowId === "bar_reserve"
                    title: "Bar Height (Reserve Zone)"
                    desc: "Space reserved so maximized windows do not slide behind the bar."
                    modified: Number(Config.barReserveHeight) !== 74
                    onResetRequested: tabRoot.host.setCfg("bar.reserveHeight", 74)
                    Stepper {
                        value: Config.barReserveHeight; minVal: 48; maxVal: 120; step: 2; suffix: " px"
                        onStepped: (v) => tabRoot.host.setCfg("bar.reserveHeight", Math.round(v))
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    rowId: "bar_compact_media"
                    highlighted: tabRoot.host.highlightRowId === "bar_compact_media"
                    title: "Compact Media Width"
                    desc: "Collapse bar media title below this width."
                    modified: Number(Config.barCompactMediaWidth) !== 1020
                    onResetRequested: tabRoot.host.setCfg("bar.compactMediaWidth", 1020)
                    Stepper {
                        value: Config.barCompactMediaWidth; minVal: 640; maxVal: 1400; step: 20; suffix: " px"
                        onStepped: (v) => tabRoot.host.setCfg("bar.compactMediaWidth", Math.round(v))
                    }
                }
            }

            // 3) WORKSPACES (with mini visual mockups!)
            SettingCard {
                title: "WORKSPACES"
                subtitle: "Choose how workspace chips look on the bar."
                titleColor: Theme.cyan

                Grid {
                    width: parent.width
                    columns: width >= 480 ? 4 : 2
                    columnSpacing: 10; rowSpacing: 10
                    readonly property real wsW: Math.floor((width - (columns - 1) * columnSpacing) / columns)

                    Repeater {
                        model: [
                            { id: "number",     lbl: "Number", mock: "1" },
                            { id: "icon",       lbl: "Icon",   mock: "◉" },
                            { id: "halfIcon",   lbl: "Split",  mock: "1│◉" },
                            { id: "numberIcon", lbl: "Both",   mock: "1 ◉" }
                        ]
                        Rectangle {
                            id: wsCard
                            required property var modelData
                            readonly property bool sel: Config.barWorkspaceStyle === modelData.id
                            width: parent.wsW; height: 64
                            radius: Theme.chromeIsSlanted ? 0 : 6
                            color: sel ? Qt.alpha(Theme.blue, 0.36) : Theme.surfaceDeep
                            border.color: sel ? Theme.gold : (wsM.containsMouse ? Theme.cyan : Theme.gridLine)
                            border.width: sel ? 2 : 1.5
                            Column {
                                anchors.centerIn: parent; spacing: 4
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 52; height: 24; color: Theme.ink; border.color: wsCard.sel ? Theme.gold : Theme.gridLine; border.width: 1
                                    Text { anchors.centerIn: parent; text: wsCard.modelData.mock; color: wsCard.sel ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: wsCard.modelData.lbl; color: wsCard.sel ? Theme.gold : Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                            }
                            MouseArea {
                                id: wsM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: tabRoot.host.setCfg("bar.workspaceStyle", wsCard.modelData.id)
                            }
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    rowId: "workspace_title"
                    highlighted: tabRoot.host.highlightRowId === "workspace_title"
                    title: "Expand Active Window Title"
                    desc: "Smoothly grows the focused workspace chip without overlapping the clock."
                    TogglePill {
                        checked: Config.barWorkspaceShowTitle
                        onToggled: tabRoot.host.setCfg("bar.workspaceShowTitle", !Config.barWorkspaceShowTitle)
                    }
                }
                SettingRow {
                    visible: Config.barWorkspaceShowTitle
                    rowId: "workspace_title_w"
                    highlighted: tabRoot.host.highlightRowId === "workspace_title_w"
                    title: "Max Title Width"
                    desc: "Maximum extra width allocated to the active window title."
                    Stepper {
                        value: Config.barWorkspaceTitleMaxWidth; step: 10; minVal: 80; maxVal: 280; suffix: " px"
                        onStepped: (v) => tabRoot.host.setCfg("bar.workspaceTitleMaxWidth", Math.round(v))
                    }
                }
            }

            // 4) CLOCK (live preview + swatch pills!)
            SettingCard {
                title: "CLOCK"
                titleColor: Theme.gold
                rowId: "clock_section"
                highlighted: tabRoot.host.highlightRowId === "clock_section"

                Rectangle {
                    width: parent.width; height: 58
                    radius: Theme.chromeIsSlanted ? 0 : 6
                    color: Theme.blue; border.color: Theme.gold; border.width: 2
                    Row {
                        anchors.centerIn: parent; spacing: 8
                        Text {
                            text: Time.time
                            color: Time.heroTop
                            style: Text.Outline; styleColor: Theme.ink
                            font.family: Theme.displayFamily; font.pixelSize: 32; font.bold: true
                        }
                        Text {
                            visible: Time.showSec || Time.ampm.length > 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: (Time.showSec && Time.ampm.length > 0) ? (Time.seconds + " " + Time.ampm) : (Time.showSec ? Time.seconds : Time.ampm)
                            color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 15; font.bold: true
                        }
                    }
                }

                SettingRow {
                    title: "24-Hour Format"
                    desc: "Synced live across Bar, Hub Clock, and Depth Wallpaper."
                    TogglePill { checked: Time.use24h; onToggled: { Time.toggle24h(); tabRoot.host.flashSaved() } }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    rowId: "clock_seconds"
                    highlighted: tabRoot.host.highlightRowId === "clock_seconds"
                    title: "Show Seconds"
                    desc: "Display ticking seconds beside the clock."
                    TogglePill { checked: Time.showSec; onToggled: { Time.toggleSec(); tabRoot.host.flashSaved() } }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    rowId: "clock_style"
                    highlighted: tabRoot.host.highlightRowId === "clock_style"
                    title: "Clock Color Style"
                    desc: "Pick Gold, Cyan, or Retro clock gradient."
                    Row {
                        spacing: 6
                        Repeater {
                            model: [
                                { idx: 0, lbl: "Gold",  col: Theme.gold },
                                { idx: 1, lbl: "Cyan",  col: Theme.cyan },
                                { idx: 2, lbl: "Retro", col: Theme.red }
                            ]
                            Rectangle {
                                required property var modelData
                                readonly property bool sel: Time.styleIdx === modelData.idx
                                width: 64; height: 26
                                radius: Theme.chromeIsSlanted ? 0 : 5
                                color: sel ? Qt.alpha(modelData.col, 0.25) : Theme.surfaceDeep
                                border.color: sel ? modelData.col : Theme.gridLine; border.width: sel ? 2 : 1
                                Row {
                                    anchors.centerIn: parent; spacing: 5
                                    Rectangle { width: 8; height: 8; radius: 4; color: modelData.col; anchors.verticalCenter: parent.verticalCenter }
                                    Text { text: modelData.lbl; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: sel }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Time.setStyle(modelData.idx)
                                        tabRoot.host.flashSaved()
                                    }
                                }
                            }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    rowId: "clock_alarms"
                    highlighted: tabRoot.host.highlightRowId === "clock_alarms"
                    title: "Alarms & Stopwatch"
                    desc: "Manage persistent alarms directly inside the Hub."
                    ManiaButton {
                        text: "Open Clocks"
                        popOut: false; quiet: true; fontSize: 11; barHeight: 26; minWidth: 108; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
                        onClicked: { ShellState.settingsOpen = false; ShellState.openDashboardTab("clock") }
                    }
                }
            }

            // 5) Collapsed Extensions / Plugins Drawer
            SettingCard {
                title: "Manage Extensions & Plugins"
                subtitle: "Color plugins: " + PluginManager.colorPlugins.length + "  ·  Widget plugins: " + PluginManager.widgetPlugins.length
                titleColor: Theme.uiTextSub
                collapsible: true
                expanded: tabRoot.showExtensions
                onExpandedChanged: tabRoot.showExtensions = expanded
                rowId: "extensions_drawer"
                highlighted: tabRoot.host.highlightRowId === "extensions_drawer"

                Flow {
                    width: parent.width
                    spacing: 10
                    ManiaButton {
                        text: "Rescan Plugins"
                        popOut: false; quiet: true; fontSize: 10; barHeight: 24; hPadding: 10; minWidth: 104; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                        onClicked: { PluginManager.refresh(); tabRoot.host.flashSaved() }
                    }
                    Text {
                        height: 24
                        verticalAlignment: Text.AlignVCenter
                        text: "Folder: ~/.config/dotz/plugins/"
                        color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                    }
                }

                Flow {
                    visible: PluginManager.colorPlugins.length > 0
                    width: parent.width; spacing: 6
                    Repeater {
                        model: PluginManager.colorPlugins
                        ManiaButton {
                            required property var modelData
                            text: modelData.name
                            popOut: false; quiet: true; fontSize: 10; barHeight: 24; minWidth: 100; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                            onClicked: { PluginManager.setColorPlugin(modelData.id); tabRoot.host.flashSaved() }
                        }
                    }
                }

                Flow {
                    visible: PluginManager.widgetPlugins.length > 0
                    width: parent.width; spacing: 6
                    Repeater {
                        model: PluginManager.widgetPlugins
                        Rectangle {
                            required property var modelData
                            width: wtLbl.implicitWidth + 16; height: 22
                            color: Qt.alpha(Theme.green, 0.18); border.color: Theme.green; border.width: 1
                            Text { id: wtLbl; anchors.centerIn: parent; text: modelData.name; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                        }
                    }
                }

                Column {
                    visible: Array.isArray(PluginManager.scanErrors) && PluginManager.scanErrors.length > 0
                    width: parent.width
                    spacing: 4
                    Text {
                        text: "MANIFEST ERRORS (" + PluginManager.scanErrors.length + ")"
                        color: Theme.red
                        font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                    }
                    Repeater {
                        model: Array.isArray(PluginManager.scanErrors) ? PluginManager.scanErrors : []
                        Rectangle {
                            required property string modelData
                            width: parent.width
                            height: Math.max(24, errTxt.implicitHeight + 8)
                            color: Qt.alpha(Theme.red, 0.12)
                            border.color: Theme.red
                            border.width: 1
                            Text {
                                id: errTxt
                                anchors.left: parent.left; anchors.leftMargin: 8
                                anchors.right: parent.right; anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                wrapMode: Text.Wrap
                                text: modelData
                                color: Theme.uiText
                                font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }
            }
        }
    }
}
