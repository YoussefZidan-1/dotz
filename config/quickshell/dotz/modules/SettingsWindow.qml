import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import "settings"
import "../utils/settingsRegistry.js" as SettingsRegistry

// Floating, movable, resizable Sonic Mania Settings App.
// Features:
//   - Dedicated THEMES gallery with 21 color-only palettes, live mini-UI swatches,
//     Dark/Light filters, search, Random button & instant zero-restart hot reload.
//   - Global live search (Ctrl+F) jumping straight to any setting across all tabs.
//   - Clean anchored sidebar, auto-scroll-to-top on tab switch, subtle SAVED pulse,
//     10px+ font floor, calm 6px card slants & Escape to clear/close.
FloatingWindow {
    id: win

    title: "dotz Settings"
    readonly property int availW: Math.max(780, (Quickshell.screens[0] ? Quickshell.screens[0].width : 1280) - 32)
    readonly property int availH: Math.max(460, (Quickshell.screens[0] ? Quickshell.screens[0].height : 720) - Config.barReserveHeight - 24)
    property bool _sizeArmed: false
    implicitWidth: Math.max(780, Math.min(availW, Math.round(Number(Config.get("settings.windowWidth", 1040)) || 1040)))
    implicitHeight: Math.max(460, Math.min(availH, Math.round(Number(Config.get("settings.windowHeight", 620)) || 620)))
    minimumSize: Qt.size(780, Math.min(520, availH))
    color: Theme.canvas
    visible: ShellState.settingsOpen

    onWidthChanged: if (win.visible && win._sizeArmed && win.width >= 780) sizeSaveTimer.restart()
    onHeightChanged: if (win.visible && win._sizeArmed && win.height >= 460) sizeSaveTimer.restart()

    Timer {
        id: armSizeTimer
        interval: 400
        onTriggered: win._sizeArmed = true
    }

    Timer {
        id: sizeSaveTimer
        interval: 350
        onTriggered: {
            const w = Math.max(780, Math.min(win.availW, Math.round(win.width)))
            const h = Math.max(460, Math.min(win.availH, Math.round(win.height)))
            if (Number(Config.get("settings.windowWidth", 0)) !== w) Config.setValue("settings.windowWidth", w)
            if (Number(Config.get("settings.windowHeight", 0)) !== h) Config.setValue("settings.windowHeight", h)
        }
    }

    onVisibleChanged: {
        if (visible) {
            win._sizeArmed = false
            armSizeTimer.restart()
            win.pageToken++
            win.scanWallpapers()
            if (!ShellState.settingsSectionExplicit) {
                const savedSec = String(Config.get("settings.lastSection", ""))
                if (savedSec && win.navItems.some(n => n.id === savedSec))
                    ShellState.settingsSection = savedSec
                else if (!win.navItems.some(n => n.id === ShellState.settingsSection))
                    ShellState.settingsSection = "themes"
            }
            ShellState.settingsSectionExplicit = false
            const savedFilt = String(Config.get("settings.themeFilter", "all"))
            if (savedFilt === "all" || savedFilt === "dark" || savedFilt === "light")
                win.themeFilter = savedFilt
        } else if (ShellState.settingsOpen) {
            win._sizeArmed = false
            ShellState.settingsOpen = false
        }
    }

    property int pageToken: 0
    property var wallpaperList: []
    property string themeFilter: "all"       // "all" | "dark" | "light"
    onThemeFilterChanged: if (win.visible) Config.setValue("settings.themeFilter", win.themeFilter)
    property string searchQuery: ""
    property bool savedFlash: false

    readonly property string activeThemeId: Config.activeTheme === "" ? "mania" : Config.activeTheme
    readonly property string shellWallDir: Qt.resolvedUrl("../wallpapers/").toString().replace(/^file:\/\//, "")
    readonly property string userWallDir: (Quickshell.env("HOME") || "") + "/Wallpapers"

    readonly property var navItems: SettingsRegistry.navItems()

    // Dynamic theme catalog auto-discovered from theme/themes/ and ~/.config/dotz/themes/
    readonly property var themeCatalog: Theme.catalog

    // Quick search index covering every setting across all 7 tabs
    readonly property var searchIndex: SettingsRegistry.searchIndex(win.themeCatalog.length)

    readonly property var filteredThemes: {
        const q = win.searchQuery.trim().toLowerCase()
        return win.themeCatalog.filter(t => {
            if (win.themeFilter !== "all" && t.kind !== win.themeFilter) return false
            if (!q) return true
            return t.name.toLowerCase().includes(q)
                || t.id.toLowerCase().includes(q)
                || t.desc.toLowerCase().includes(q)
                || t.kind.toLowerCase().includes(q)
        })
    }

    readonly property var globalMatches: {
        const q = win.searchQuery.trim().toLowerCase()
        if (!q) return []
        const out = []
        for (let i = 0; i < win.searchIndex.length; i++) {
            const it = win.searchIndex[i]
            if (it.title.toLowerCase().includes(q) || it.desc.toLowerCase().includes(q) || it.section.toLowerCase().includes(q))
                out.push(it)
        }
        return out
    }

    readonly property int themeCols: flick.width >= 690 ? 3 : 2
    readonly property int darkCount: themeCatalog.filter(t => t.kind === "dark").length
    readonly property int lightCount: themeCatalog.filter(t => t.kind === "light").length

    function flashSaved() {
        win.savedFlash = true
        savedTimer.restart()
    }

    function applyTheme(id) {
        Config.setValue("theme.active", id)
        win.flashSaved()
    }

    function applyRandomTheme() {
        const pool = win.themeCatalog.filter(t => t.id !== win.activeThemeId)
        if (pool.length === 0) return
        const pick = pool[Math.floor(Math.random() * pool.length)]
        win.applyTheme(pick.id)
    }

    function setCfg(key, val) {
        Config.setValue(key, val)
        win.flashSaved()
    }

    function clearSearch() {
        win.searchQuery = ""
        if (searchInput.text.length > 0) searchInput.text = ""
    }

    function switchSection(id) {
        win.clearSearch()
        if (ShellState.settingsSection === id) {
            flick.contentY = 0
            return
        }
        ShellState.settingsSection = id
        Config.setValue("settings.lastSection", id)
        flick.contentY = 0
        win.pageToken++
        if (id === "depth") win.scanWallpapers()
        if (id === "themes") Theme.refreshCatalog()
    }

    function scanWallpapers() {
        if (wallScan.running) return
        wallScan.running = true
    }

    Component.onCompleted: {
        armSizeTimer.restart()
        const savedSec = String(Config.get("settings.lastSection", ""))
        if (savedSec && win.navItems.some(n => n.id === savedSec))
            ShellState.settingsSection = savedSec
        const savedFilt = String(Config.get("settings.themeFilter", "all"))
        if (savedFilt === "all" || savedFilt === "dark" || savedFilt === "light")
            win.themeFilter = savedFilt
    }

    Timer {
        id: savedTimer
        interval: 1200
        onTriggered: win.savedFlash = false
    }

    Process {
        id: wallScan
        command: [
            "sh", "-c",
            "for d in \"$1\" \"$2\"; do " +
            "[ -d \"$d\" ] && find \"$d\" -maxdepth 1 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) ! -iname '*.fg.png' ! -iname '*_fg.png' ! -iname '*-fg.png'; " +
            "done | sort -u",
            "sh", win.shellWallDir, win.userWallDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                win.wallpaperList = (this.text || "").split("\n").map(s => s.trim()).filter(s => s.length > 0)
            }
        }
    }


    // ==================== ROOT LAYOUT ====================
    Item {
        id: keyScope
        anchors.fill: parent
        focus: true

        Keys.onPressed: (ev) => {
            if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_F) {
                searchInput.forceActiveFocus()
                searchInput.selectAll()
                ev.accepted = true
            } else if (ev.key === Qt.Key_Escape) {
                if (win.searchQuery.length > 0) {
                    win.clearSearch()
                    keyScope.forceActiveFocus()
                } else {
                    ShellState.settingsOpen = false
                }
                ev.accepted = true
            }
        }

        PanelFrame {
            anchors.fill: parent
            showRings: true
            animActive: win.visible
            padding: 16
            borderWidth: 0
            showShadow: false

            // Sonic Mania Zone-Warp ribbon sweep when switching themes!
            Item {
                id: themeSweep
                anchors.fill: parent
                z: 99
                clip: true
                visible: sweepAnim.running
                property real prog: 0

                Connections {
                    target: Theme
                    function onTransitionTokenChanged() {
                        if (!win.visible || Config.reducedMotion) return
                        sweepAnim.restart()
                    }
                }

                NumberAnimation {
                    id: sweepAnim
                    target: themeSweep
                    property: "prog"
                    from: 0.0
                    to: 1.0
                    duration: 500
                    easing.type: Easing.OutExpo
                }

                Item {
                    readonly property real bandW: 260
                    x: -bandW - 180 + (themeSweep.width + bandW + 380) * themeSweep.prog
                    y: -60
                    width: bandW
                    height: themeSweep.height + 120
                    rotation: 16
                    opacity: Math.sin(themeSweep.prog * Math.PI) * 0.42

                    Rectangle { x: 0;   width: 44;  height: parent.height; color: Theme.blue }
                    Rectangle { x: 52;  width: 68;  height: parent.height; color: Theme.gold }
                    Rectangle { x: 128; width: 42;  height: parent.height; color: Theme.cyan }
                    Rectangle { x: 178; width: 28;  height: parent.height; color: Theme.red }
                }
            }

        // Left anchored sidebar
            Rectangle {
                id: sidebar
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 222
                color: Theme.surfaceNav
                border.color: Theme.ink
                border.width: 3
                Behavior on color { enabled: !Config.reducedMotion; ColorAnimation { duration: 220; easing.type: Easing.OutCubic } }

                // Header + navigation list
                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: sideFooter.top
                    anchors.margins: 12
                    anchors.bottomMargin: 8
                    spacing: 7

                    ManiaHeader {
                        width: parent.width
                        text: "SETTINGS"
                        ribbonHeight: 36
                        pointSize: 18
                        sidePadding: 20
                        minRibbonWidth: 140
                        maxRibbonWidth: parent.width
                        fontSize: 20
                    }

                    Item { width: 1; height: 4 }

                    Repeater {
                        model: win.navItems
                        Slant {
                            id: navBtn
                            required property var modelData
                            readonly property bool active: ShellState.settingsSection === modelData.id
                            width: parent.width
                            height: 38
                            slant: 6
                            fill: active ? Theme.blue : (navM.containsMouse ? Theme.surfaceHover : "transparent")
                            borderColor: active ? Theme.gold : "transparent"
                            borderWidth: active ? 2 : 0
                            shadowVisible: active
                            shadowColor: Theme.crimson
                            shadowX: 3
                            shadowY: 3
                            padLeft: 10
                            padRight: 8

                            Row {
                                anchors.fill: parent
                                spacing: 9
                                PixelIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    kind: navBtn.modelData.icon
                                    size: 18
                                    color: navBtn.active ? Theme.gold : Theme.uiText
                                    accentColor: navBtn.active ? Theme.goldDeep : Theme.cyanDeep
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: navBtn.modelData.label
                                    color: navBtn.active ? Theme.gold : Theme.uiText
                                    font.family: Theme.displayFamily
                                    font.pixelSize: 13
                                }
                            }

                            Text {
                                visible: navBtn.modelData.id === "themes"
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: String(win.themeCatalog.length)
                                color: navBtn.active ? Theme.gold : Theme.textSub
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 10
                                font.bold: true
                            }

                            MouseArea {
                                id: navM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.switchSection(navBtn.modelData.id)
                            }
                        }
                    }
                }

                // Clean bottom-pinned footer (zero fragile height math!)
                Column {
                    id: sideFooter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 12
                    spacing: 8

                    Rectangle { width: parent.width; height: 1; color: Theme.gridLine }

                    // Active theme mini swatch badge
                    Rectangle {
                        width: parent.width
                        height: 36
                        color: Theme.surfaceDeep
                        border.color: Theme.gridLine
                        border.width: 1.5
                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 9
                            spacing: 6
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 3
                                Rectangle { width: 8; height: 16; color: Theme.canvas; border.color: Theme.ink; border.width: 1 }
                                Rectangle { width: 8; height: 16; color: Theme.blue; border.color: Theme.ink; border.width: 1 }
                                Rectangle { width: 8; height: 16; color: Theme.gold; border.color: Theme.ink; border.width: 1 }
                                Rectangle { width: 8; height: 16; color: Theme.cyan; border.color: Theme.ink; border.width: 1 }
                            }
                            Text {
                                width: Math.max(40, parent.width - 52)
                                anchors.verticalCenter: parent.verticalCenter
                                text: Theme.name.toUpperCase()
                                elide: Text.ElideRight
                                color: Theme.gold
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.switchSection("themes")
                        }
                    }

                    ManiaButton {
                        width: parent.width
                        text: "EDIT MODE"
                        iconKind: "gear"
                        accent: true
                        fontSize: 11
                        barHeight: 28
                        popRoom: 6
                        slant: 6
                        shadowSize: 2
                        onClicked: {
                            if (!Depth.enabled) Depth.toggle()
                            ShellState.settingsOpen = false
                            Depth.enterEditMode()
                        }
                    }

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: "SUPER + SHIFT + E  •  CTRL+F"
                        color: Theme.uiTextSub
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 10
                    }
                }
            }

            // ==================== TOP SEARCH & STATUS BAR ====================
            Rectangle {
                id: topBar
                anchors.left: sidebar.right
                anchors.leftMargin: 18
                anchors.right: parent.right
                anchors.top: parent.top
                height: 42
                color: Theme.surfaceDark
                border.color: searchInput.activeFocus ? Theme.gold : Theme.ink
                border.width: 2

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.right: savedBadge.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: ">"
                        color: Theme.gold
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 14
                        font.bold: true
                    }

                    Item {
                        width: Math.max(120, parent.width - 54)
                        height: 30
                        anchors.verticalCenter: parent.verticalCenter

                        TextInput {
                            id: searchInput
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            color: Theme.uiText
                            selectionColor: Theme.blue
                            selectedTextColor: Theme.gold
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 12
                            onTextChanged: win.searchQuery = text
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: searchInput.text.length === 0
                            text: ShellState.settingsSection === "themes"
                                ? "Search " + win.themeCatalog.length + " color themes (e.g. mania, tokyo, mocha, light)..."
                                : "Search settings or jump to any tab (Ctrl+F)..."
                            color: Theme.textPlaceholder
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            width: parent.width
                        }
                    }

                    Rectangle {
                        visible: win.searchQuery.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22; height: 22
                        color: clrM.containsMouse ? Theme.red : Theme.tagFill
                        border.color: Theme.ink; border.width: 1
                        Text { anchors.centerIn: parent; text: "X"; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                        MouseArea {
                            id: clrM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { win.clearSearch(); keyScope.forceActiveFocus() }
                        }
                    }
                }

                Rectangle {
                    id: savedBadge
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: svTxt.implicitWidth + 16
                    height: 24
                    color: win.savedFlash ? Theme.green : Theme.surfaceDeep
                    border.color: win.savedFlash ? Theme.gold : Theme.gridLine
                    border.width: 1.5
                    Behavior on color { enabled: !Config.reducedMotion; ColorAnimation { duration: 150 } }
                    Text {
                        id: svTxt
                        anchors.centerIn: parent
                        text: win.savedFlash ? "SAVED!" : "AUTO-SAVE"
                        color: win.savedFlash ? Theme.white : Theme.uiTextSub
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
            }

            // ==================== RIGHT SCROLLABLE CONTENT PANE ====================
            Flickable {
                id: flick
                anchors.left: sidebar.right
                anchors.leftMargin: 18
                anchors.right: parent.right
                anchors.top: topBar.bottom
                anchors.topMargin: 14
                anchors.bottom: parent.bottom
                contentWidth: width
                contentHeight: contentCol.implicitHeight + 36
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: contentCol
                    width: flick.width - 12
                    spacing: 14

                    // -------- GLOBAL SEARCH JUMP RESULTS (outside Themes tab) --------
                    SettingCard {
                        visible: win.searchQuery.trim().length > 0 && ShellState.settingsSection !== "themes"
                        Text {
                            text: "SEARCH RESULTS (" + win.globalMatches.length + ")"
                            color: Theme.gold
                            font.family: Theme.displayFamily
                            font.pixelSize: 13
                        }
                        Text {
                            visible: win.globalMatches.length === 0
                            text: "No matching settings found. Try \"theme\", \"clock\", \"motion\", \"emoji\", or \"fps\"."
                            color: Theme.textSub
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 11
                        }
                        Repeater {
                            model: win.globalMatches
                            Rectangle {
                                id: sRow
                                required property var modelData
                                width: parent.width
                                height: 46
                                color: sRowM.containsMouse ? Theme.surfaceHover : Theme.surfaceDeep
                                border.color: sRowM.containsMouse ? Theme.gold : Theme.gridLine
                                border.width: 1.5
                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12; anchors.rightMargin: 12
                                    spacing: 10
                                    Column {
                                        width: parent.width - 102
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Text {
                                            text: sRow.modelData.title
                                            color: Theme.gold
                                            font.family: Theme.uiMonoFamily
                                            font.pixelSize: 12; font.bold: true
                                        }
                                        Text {
                                            width: parent.width; elide: Text.ElideRight
                                            text: sRow.modelData.desc
                                            color: Theme.textSub
                                            font.family: Theme.uiMonoFamily
                                            font.pixelSize: 10
                                        }
                                    }
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 86; height: 22
                                        color: Theme.blue
                                        border.color: Theme.ink; border.width: 1
                                        Text {
                                            anchors.centerIn: parent
                                            text: sRow.modelData.section.toUpperCase()
                                            color: Theme.white
                                            font.family: Theme.uiMonoFamily
                                            font.pixelSize: 10; font.bold: true
                                        }
                                    }
                                }
                                MouseArea {
                                    id: sRowM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.switchSection(sRow.modelData.section)
                                }
                            }
                        }
                    }


                    Loader {
                        width: contentCol.width
                        visible: active
                        active: ShellState.settingsSection === "themes"
                        sourceComponent: ThemesTab { host: win }
                    }
                    Loader {
                        width: contentCol.width
                        visible: active
                        active: ShellState.settingsSection === "themeengine"
                        sourceComponent: ThemeEngineTab { host: win }
                    }
                    Loader {
                        width: contentCol.width
                        visible: active
                        active: ShellState.settingsSection === "plugins"
                        sourceComponent: PluginsTab { host: win }
                    }
                    Loader {
                        width: contentCol.width
                        visible: active
                        active: ShellState.settingsSection === "appearance"
                        sourceComponent: AppearanceTab { host: win }
                    }
                    Loader {
                        width: contentCol.width
                        visible: active
                        active: ShellState.settingsSection === "clock"
                        sourceComponent: ClockTab { host: win }
                    }
                    Loader {
                        width: contentCol.width
                        visible: active
                        active: ShellState.settingsSection === "depth"
                        sourceComponent: DepthTab { host: win }
                    }
                    Loader {
                        width: contentCol.width
                        visible: active
                        active: ShellState.settingsSection === "spotlight"
                        sourceComponent: SpotlightTab { host: win }
                    }
                    Loader {
                        width: contentCol.width
                        visible: active
                        active: ShellState.settingsSection === "alerts"
                        sourceComponent: AlertsTab { host: win }
                    }
                    Loader {
                        width: contentCol.width
                        visible: active
                        active: ShellState.settingsSection === "performance"
                        sourceComponent: PerformanceTab { host: win }
                    }
                }
            }

            ManiaScrollBar { flick: flick }
        }
    }
}
