import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import "settings"
import "../utils/settingsRegistry.js" as SettingsRegistry

// Redesigned, chrome-adaptive, zero-hardcode dotz Settings application.
// - 4 calm sidebar groups / 9 pages driven by utils/settingsRegistry.js
// - Responsive rail (< 920px collapses to 64px icons) down to 780x520
// - Unified Ctrl+F search with keyword matching, Up/Down/Enter nav & jump-to-row pulse
// - Strict lazy tab Loaders + calm GPU rings + preview cache release on close
FloatingWindow {
    id: win

    title: "dotz Settings"
    readonly property int availW: Math.max(780, (Quickshell.screens[0] ? Quickshell.screens[0].width : 1280) - 32)
    readonly property int availH: Math.max(460, (Quickshell.screens[0] ? Quickshell.screens[0].height : 720) - Config.barReserveHeight - 24)
    property bool _sizeArmed: false
    implicitWidth: Math.max(780, Math.min(availW, Math.round(Number(Config.get("settings.windowWidth", 1060)) || 1060)))
    implicitHeight: Math.max(460, Math.min(availH, Math.round(Number(Config.get("settings.windowHeight", 660)) || 660)))
    minimumSize: Qt.size(780, Math.min(520, availH))
    color: Theme.canvas
    visible: ShellState.settingsOpen

    readonly property bool compactRail: win.width < 920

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
            if (ShellState.settingsSectionExplicit) {
                const resolved = SettingsRegistry.resolveSection(ShellState.settingsSection)
                ShellState.settingsSection = resolved
                if (ShellState.settingsTargetRow.length > 0) {
                    win.triggerHighlight(ShellState.settingsTargetRow, ShellState.settingsExpandAdvanced)
                }
            } else {
                const savedSec = SettingsRegistry.resolveSection(String(Config.get("settings.lastSection", "home")))
                ShellState.settingsSection = savedSec
            }
            ShellState.settingsSectionExplicit = false
            ShellState.settingsTargetRow = ""
            ShellState.settingsExpandAdvanced = false
            const savedFilt = String(Config.get("settings.themeFilter", "all"))
            if (savedFilt === "all" || savedFilt === "dark" || savedFilt === "light" || savedFilt === "custom")
                win.themeFilter = savedFilt
        } else {
            win._sizeArmed = false
            win.clearSearch()
            if (typeof ThemeEngine.releasePreviewCaches === "function") ThemeEngine.releasePreviewCaches()
            if (ShellState.settingsOpen) ShellState.settingsOpen = false
        }
    }

    property int pageToken: 0
    property var wallpaperList: []
    property string themeFilter: "all"       // "all" | "dark" | "light" | "custom"
    onThemeFilterChanged: if (win.visible) Config.setValue("settings.themeFilter", win.themeFilter)
    property string searchQuery: ""
    property int searchIdx: 0
    property bool savedFlash: false
    property string highlightRowId: ""
    property bool expandAdvanced: false

    readonly property string activeThemeId: Theme.requested
    readonly property string shellWallDir: Qt.resolvedUrl("../wallpapers/").toString().replace(/^file:\/\//, "")
    readonly property string userWallDir: (Quickshell.env("HOME") || "") + "/Wallpapers"

    readonly property var navGroups: SettingsRegistry.navGroups()
    readonly property var navItems: SettingsRegistry.navItems()
    readonly property var themeCatalog: Theme.catalog
    readonly property var activePluginSettings: (PluginManager.activeUi && Array.isArray(PluginManager.activeUi.settings))
        ? PluginManager.activeUi.settings
        : []
    readonly property var searchIndex: SettingsRegistry.searchIndex(win.themeCatalog.length, win.activePluginSettings)

    readonly property var filteredThemes: {
        const q = win.searchQuery.trim().toLowerCase()
        return win.themeCatalog.filter(t => {
            if (win.themeFilter === "dark" && t.kind !== "dark") return false
            if (win.themeFilter === "light" && t.kind !== "light") return false
            if (!q) return true
            return String(t.name || "").toLowerCase().includes(q)
                || String(t.id || "").toLowerCase().includes(q)
                || String(t.desc || "").toLowerCase().includes(q)
                || String(t.kind || "").toLowerCase().includes(q)
        })
    }

    readonly property var globalMatches: {
        const q = win.searchQuery.trim().toLowerCase()
        if (!q) return []
        const terms = q.split(/\s+/).filter(s => s.length > 0)
        const out = []
        for (let i = 0; i < win.searchIndex.length; i++) {
            const it = win.searchIndex[i]
            const kw = Array.isArray(it.keywords) ? it.keywords.join(" ") : ""
            const hay = (String(it.title || "") + " " + String(it.desc || "") + " " + String(it.section || "") + " " + kw).toLowerCase()
            let ok = true
            for (let t = 0; t < terms.length; t++) {
                if (hay.indexOf(terms[t]) < 0) { ok = false; break }
            }
            if (ok) out.push(it)
            if (out.length >= 16) break
        }
        return out
    }

    onSearchIdxChanged: {
        if (searchDrop.visible && win.globalMatches.length > 0) {
            dropList.positionViewAtIndex(win.searchIdx, ListView.Contain)
        }
    }
    onGlobalMatchesChanged: win.searchIdx = 0

    readonly property int themeCols: contentCol.width >= 690 ? 3 : 2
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
        win.searchIdx = 0
        if (searchInput.text.length > 0) searchInput.text = ""
    }

    function findHighlightedItem(node, targetId) {
        if (!node || !node.visible) return null
        if (node.rowId === targetId && node.highlighted === true) return node
        const kids = node.children
        if (!kids) return null
        for (let i = 0; i < kids.length; i++) {
            const hit = win.findHighlightedItem(kids[i], targetId)
            if (hit) return hit
        }
        return null
    }

    function triggerHighlight(rowId, expandAdv) {
        if (expandAdv) win.expandAdvanced = true
        win.highlightRowId = String(rowId || "")
        if (win.highlightRowId.length > 0) {
            highlightTimer.restart()
            scrollToHighlightTimer.restart()
        }
    }

    Timer {
        id: scrollToHighlightTimer
        interval: 60
        onTriggered: {
            if (!win.highlightRowId) return
            const target = win.findHighlightedItem(contentCol, win.highlightRowId)
            if (!target) return
            const pt = target.mapToItem(contentCol, 0, 0)
            const maxY = Math.max(0, flick.contentHeight - flick.height)
            flick.contentY = Math.max(0, Math.min(maxY, pt.y - 24))
        }
    }

    function jumpToResult(it) {
        if (!it) return
        const targetSec = SettingsRegistry.resolveSection(it.section)
        win.clearSearch()
        win.expandAdvanced = !!it.advanced
        if (ShellState.settingsSection !== targetSec) {
            ShellState.settingsSection = targetSec
            Config.setValue("settings.lastSection", targetSec)
            win.pageToken++
            if (targetSec === "wallpaper") win.scanWallpapers()
            if (targetSec === "themes") Theme.refreshCatalog()
        }
        flick.contentY = 0
        win.triggerHighlight(it.rowId || "", !!it.advanced)
        keyScope.forceActiveFocus()
    }

    function switchSection(id) {
        const target = SettingsRegistry.resolveSection(id)
        win.clearSearch()
        win.expandAdvanced = false
        win.highlightRowId = ""
        if (ShellState.settingsSection === target) {
            flick.contentY = 0
            return
        }
        ShellState.settingsSection = target
        Config.setValue("settings.lastSection", target)
        flick.contentY = 0
        win.pageToken++
        if (target === "wallpaper") win.scanWallpapers()
        if (target === "themes") Theme.refreshCatalog()
    }

    function scanWallpapers() {
        if (wallScan.running) return
        wallScan.running = true
    }

    Component.onCompleted: {
        armSizeTimer.restart()
        const savedSec = SettingsRegistry.resolveSection(String(Config.get("settings.lastSection", "home")))
        ShellState.settingsSection = savedSec
        const savedFilt = String(Config.get("settings.themeFilter", "all"))
        if (savedFilt === "all" || savedFilt === "dark" || savedFilt === "light" || savedFilt === "custom")
            win.themeFilter = savedFilt
    }

    Timer {
        id: savedTimer
        interval: 1200
        onTriggered: win.savedFlash = false
    }

    Timer {
        id: highlightTimer
        interval: 1850
        onTriggered: win.highlightRowId = ""
    }

    Process {
        id: wallScan
        command: [
            "sh", "-c",
            "for d in \"$1\" \"$2\"; do " +
            "[ -d \"$d\" ] && find \"$d\" -maxdepth 2 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) ! -iname '*.fg.png' ! -iname '*_fg.png' ! -iname '*-fg.png'; " +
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
            showRings: !Config.reducedMotion
            animActive: win.visible
            padding: 14
            borderWidth: 0
            showShadow: false

            // Zone-Warp ribbon sweep on theme switch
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
                    from: 0.0; to: 1.0; duration: 480
                    easing.type: Easing.OutExpo
                }

                Item {
                    readonly property real bandW: 260
                    x: -bandW - 180 + (themeSweep.width + bandW + 380) * themeSweep.prog
                    y: -60; width: bandW; height: themeSweep.height + 120
                    rotation: 16
                    opacity: Math.sin(themeSweep.prog * Math.PI) * 0.36
                    Rectangle { x: 0;   width: 44; height: parent.height; color: Theme.blue }
                    Rectangle { x: 52;  width: 68; height: parent.height; color: Theme.gold }
                    Rectangle { x: 128; width: 42; height: parent.height; color: Theme.cyan }
                    Rectangle { x: 178; width: 28; height: parent.height; color: Theme.red }
                }
            }

            // ==================== GROUPED RESPONSIVE SIDEBAR ====================
            Item {
                id: sidebar
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: win.compactRail ? 64 : 220
                Behavior on width { enabled: !Config.reducedMotion; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                Rectangle {
                    visible: Theme.chromeHasHardShadow
                    anchors.fill: sideFace
                    anchors.leftMargin: 4
                    anchors.topMargin: 4
                    anchors.rightMargin: -4
                    anchors.bottomMargin: -4
                    color: Theme.ink
                }

                Rectangle {
                    id: sideFace
                    anchors.fill: parent
                    radius: Theme.chromeIsSlanted ? 0 : 10
                    color: Theme.surfaceNav
                    border.color: Theme.ink
                    border.width: Theme.chromeIsSlanted ? 3 : 1.5
                    Behavior on color { enabled: !Config.reducedMotion; ColorAnimation { duration: 220; easing.type: Easing.OutCubic } }
                }

                Flickable {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: sideFooter.top
                    anchors.margins: win.compactRail ? 8 : 10
                    anchors.bottomMargin: 6
                    contentHeight: navCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: navCol
                        width: parent.width
                        spacing: 4

                        Item {
                            visible: !win.compactRail
                            width: parent.width
                            height: Theme.chromeHeaderStyle === "ribbon" ? 42 : 28

                            ManiaHeader {
                                visible: Theme.chromeHeaderStyle === "ribbon"
                                anchors.centerIn: parent
                                width: parent.width
                                text: "SETTINGS"
                                fontSize: 21
                                ribbonHeight: 28
                                pointSize: 16
                                trimThickness: 4
                                sidePadding: 14
                                toothCount: 4
                                minRibbonWidth: 140
                            }

                            Text {
                                visible: Theme.chromeHeaderStyle !== "ribbon"
                                anchors.verticalCenter: parent.verticalCenter
                                leftPadding: 6
                                text: "DOTZ SETTINGS"
                                color: Theme.gold
                                font.family: Theme.displayFamily
                                font.pixelSize: 16
                                font.bold: true
                                elide: Text.ElideRight
                            }
                        }

                        Repeater {
                            model: win.navGroups
                            Column {
                                id: grpCol
                                required property var modelData
                                width: navCol.width
                                spacing: 4
                                topPadding: 6

                                Text {
                                    visible: !win.compactRail
                                    leftPadding: 8
                                    bottomPadding: 2
                                    text: grpCol.modelData.label
                                    color: Theme.uiTextDim
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                Repeater {
                                    model: grpCol.modelData.items
                                    Item {
                                        id: navWrap
                                        required property var modelData
                                        readonly property bool active: ShellState.settingsSection === modelData.id
                                        width: grpCol.width
                                        height: 35

                                        Slant {
                                            id: navBtn
                                            anchors.fill: parent
                                            x: (navWrap.active || navM.containsMouse) && Theme.chromeIsSlanted ? 4 : 0
                                            slant: Theme.chromeIsSlanted ? 8 : 0
                                            fill: navWrap.active ? Theme.blue : (navM.containsMouse ? Theme.surfaceHover : "transparent")
                                            borderColor: navWrap.active ? Theme.gold : (navM.containsMouse && Theme.chromeIsSlanted ? Theme.gridLine : "transparent")
                                            borderWidth: navWrap.active ? 2 : (navM.containsMouse && Theme.chromeIsSlanted ? 1.5 : 0)
                                            shadowVisible: navWrap.active && Theme.chromeHasHardShadow
                                            shadowColor: Theme.ink
                                            shadowX: 3
                                            shadowY: 3
                                            padLeft: Theme.chromeIsSlanted ? 10 : 8
                                            padRight: Theme.chromeIsSlanted ? 10 : 8
                                            Behavior on x {
                                                enabled: !Config.reducedMotion
                                                SpringAnimation { spring: 6.2; damping: 0.42 }
                                            }

                                            Row {
                                                anchors.centerIn: win.compactRail ? parent : undefined
                                                anchors.left: win.compactRail ? undefined : parent.left
                                                anchors.leftMargin: win.compactRail ? 0 : 2
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 9

                                                PixelIcon {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    kind: navWrap.modelData.icon
                                                    size: 16
                                                    color: navWrap.active ? Theme.gold : Theme.uiText
                                                    accentColor: navWrap.active ? Theme.goldDeep : Theme.cyanDeep
                                                }
                                                Text {
                                                    visible: !win.compactRail
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: navWrap.modelData.label
                                                    color: navWrap.active ? Theme.gold : Theme.uiText
                                                    font.family: Theme.uiMonoFamily
                                                    font.pixelSize: 12
                                                    font.bold: navWrap.active
                                                    elide: Text.ElideRight
                                                    width: Math.max(40, navBtn.width - (navWrap.modelData.id === "themes" ? 72 : 48))
                                                }
                                            }

                                            Text {
                                                visible: !win.compactRail && navWrap.modelData.id === "themes"
                                                anchors.right: parent.right
                                                anchors.rightMargin: 2
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: String(win.themeCatalog.length)
                                                color: navWrap.active ? Theme.gold : Theme.uiTextSub
                                                font.family: Theme.uiMonoFamily
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                        }

                                        MouseArea {
                                            id: navM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.switchSection(navWrap.modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Bottom-pinned sidebar footer
                Column {
                    id: sideFooter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: win.compactRail ? 8 : 10
                    spacing: 7

                    Rectangle { width: parent.width; height: 1; color: Theme.gridLine }

                    Slant {
                        visible: !win.compactRail
                        width: parent.width
                        height: 32
                        slant: Theme.chromeIsSlanted ? 6 : 0
                        fill: Theme.surfaceDeep
                        borderColor: Theme.chromeIsSlanted ? Theme.ink : Theme.gridLine
                        borderWidth: Theme.chromeIsSlanted ? 1.5 : 1
                        shadowVisible: Theme.chromeHasHardShadow
                        shadowColor: Theme.ink
                        shadowX: 2
                        shadowY: 2
                        padLeft: 10
                        padRight: 10
                        Row {
                            anchors.fill: parent; spacing: 6
                            Row {
                                anchors.verticalCenter: parent.verticalCenter; spacing: 2
                                Rectangle { width: 7; height: 14; color: Theme.canvas; border.color: Theme.ink; border.width: 1 }
                                Rectangle { width: 7; height: 14; color: Theme.blue; border.color: Theme.ink; border.width: 1 }
                                Rectangle { width: 7; height: 14; color: Theme.gold; border.color: Theme.ink; border.width: 1 }
                                Rectangle { width: 7; height: 14; color: Theme.cyan; border.color: Theme.ink; border.width: 1 }
                            }
                            Text {
                                width: Math.max(40, parent.width - 44)
                                anchors.verticalCenter: parent.verticalCenter
                                text: Theme.name
                                elide: Text.ElideRight
                                color: Theme.gold
                                font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                            }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: win.switchSection("themes")
                        }
                    }

                    ManiaButton {
                        width: parent.width
                        text: win.compactRail ? "" : "Edit Desktop"
                        iconKind: "gear"
                        accent: true
                        popOut: false
                        fontSize: 11; barHeight: 26; hPadding: win.compactRail ? 6 : 10; minWidth: 40; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
                        onClicked: {
                            if (!Depth.enabled) Depth.toggle()
                            ShellState.settingsOpen = false
                            Depth.enterEditMode()
                        }
                    }

                    Text {
                        visible: !win.compactRail
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: "Ctrl+F to search"
                        color: Theme.uiTextSub
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 10
                    }
                }
            }

            // ==================== TOP SEARCH & STATUS BAR ====================
            Slant {
                id: topBar
                z: 40
                anchors.left: sidebar.right
                anchors.leftMargin: 16
                anchors.right: parent.right
                anchors.top: parent.top
                height: 42
                slant: Theme.chromeIsSlanted ? 8 : 0
                fill: Theme.surfaceDark
                borderColor: searchInput.activeFocus ? Theme.gold : Theme.ink
                borderWidth: Theme.chromeIsSlanted ? 2.5 : 1.5
                shadowVisible: Theme.chromeHasHardShadow
                shadowColor: Theme.ink
                shadowX: 4
                shadowY: 4
                padLeft: Theme.chromeIsSlanted ? 12 : 4
                padRight: Theme.chromeIsSlanted ? 12 : 4

                Row {
                    anchors.left: parent.left; anchors.leftMargin: 6
                    anchors.right: savedBadge.left; anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "⌕"
                        color: Theme.gold
                        font.pixelSize: 14
                    }

                    Item {
                        width: Math.max(80, parent.width - (win.searchQuery.length > 0 ? 64 : 30))
                        height: 28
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
                            Keys.onDownPressed: (ev) => {
                                if (win.globalMatches.length > 0) {
                                    win.searchIdx = (win.searchIdx + 1) % win.globalMatches.length
                                    ev.accepted = true
                                }
                            }
                            Keys.onUpPressed: (ev) => {
                                if (win.globalMatches.length > 0) {
                                    win.searchIdx = (win.searchIdx - 1 + win.globalMatches.length) % win.globalMatches.length
                                    ev.accepted = true
                                }
                            }
                            Keys.onReturnPressed: (ev) => {
                                if (win.globalMatches.length > 0 && win.searchIdx >= 0 && win.searchIdx < win.globalMatches.length) {
                                    win.jumpToResult(win.globalMatches[win.searchIdx])
                                    ev.accepted = true
                                }
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: searchInput.text.length === 0
                            text: "Search any setting, theme, or shortcut (Ctrl+F)..."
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
                        radius: Theme.chromeIsSlanted ? 0 : 4
                        color: clrM.containsMouse ? Theme.red : Theme.tagFill
                        border.color: Theme.ink; border.width: 1
                        Text { anchors.centerIn: parent; text: "×"; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                        MouseArea {
                            id: clrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { win.clearSearch(); keyScope.forceActiveFocus() }
                        }
                    }
                }

                Rectangle {
                    id: savedBadge
                    anchors.right: parent.right; anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: svTxt.implicitWidth + 14; height: 22
                    radius: Theme.chromeIsSlanted ? 0 : 4
                    color: win.savedFlash ? Theme.green : Theme.surfaceDeep
                    border.color: win.savedFlash ? Theme.gold : Theme.gridLine
                    border.width: 1
                    Behavior on color { enabled: !Config.reducedMotion; ColorAnimation { duration: 150 } }
                    Text {
                        id: svTxt; anchors.centerIn: parent
                        text: win.savedFlash ? "SAVED!" : "AUTO-SAVE"
                        color: win.savedFlash ? Theme.white : Theme.uiTextSub
                        font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                    }
                }
            }

            // Dismiss search dropdown on outside click (below topBar/searchDrop)
            MouseArea {
                visible: searchDrop.visible
                z: 42
                anchors.fill: parent
                onClicked: {
                    win.clearSearch()
                    keyScope.forceActiveFocus()
                }
            }

            // ==================== UNIFIED FLOATING SEARCH DROPDOWN ====================
            Rectangle {
                id: searchDrop
                z: 45
                visible: win.searchQuery.trim().length > 0
                anchors.left: topBar.left
                anchors.right: topBar.right
                anchors.top: topBar.bottom
                anchors.topMargin: 4
                height: Math.min(360, dropList.contentHeight + 16)
                radius: Theme.chromeIsSlanted ? 0 : 8
                color: Theme.surfaceDark
                border.color: Theme.gold
                border.width: 2
                clip: true

                Text {
                    visible: win.globalMatches.length === 0
                    anchors.centerIn: parent
                    text: "No matching settings. Try \"24h\", \"blur\", \"minecraft\", \"cursor\", \"ocr\", or \"battery\"."
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                }

                ListView {
                    id: dropList
                    anchors.fill: parent
                    anchors.margins: 8
                    clip: true
                    spacing: 4
                    model: win.globalMatches
                    currentIndex: win.searchIdx
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        id: sRow
                        required property var modelData
                        required property int index
                        readonly property bool isSel: index === win.searchIdx || sRowM.containsMouse
                        width: dropList.width
                        height: 44
                        radius: Theme.chromeIsSlanted ? 0 : 5
                        color: isSel ? Theme.surfaceHover : Theme.surfaceDeep
                        border.color: isSel ? Theme.gold : Theme.gridLine
                        border.width: 1

                        Row {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                            Column {
                                width: Math.max(80, parent.width - 134)
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    text: sRow.modelData.title
                                    color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                                    textFormat: Text.PlainText
                                }
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    text: sRow.modelData.desc
                                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                    textFormat: Text.PlainText
                                }
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 112; height: 20
                                radius: Theme.chromeIsSlanted ? 0 : 4
                                color: Theme.blue; border.color: Theme.ink; border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: SettingsRegistry.sectionMeta(sRow.modelData.section).label
                                    color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                                }
                            }
                        }

                        MouseArea {
                            id: sRowM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onEntered: win.searchIdx = sRow.index
                            onClicked: win.jumpToResult(sRow.modelData)
                        }
                    }
                }
            }

            // ==================== RIGHT SCROLLABLE CONTENT PANE ====================
            Flickable {
                id: flick
                anchors.left: sidebar.right
                anchors.leftMargin: 16
                anchors.right: parent.right
                anchors.top: topBar.bottom
                anchors.topMargin: 12
                anchors.bottom: parent.bottom
                contentWidth: width
                contentHeight: contentCol.implicitHeight + 36
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: contentCol
                    width: Math.min(860, Math.max(240, flick.width - 14))
                    x: Math.max(0, Math.floor((flick.width - 14 - width) / 2))
                    spacing: 14

                    Loader {
                        width: contentCol.width; visible: active
                        active: ShellState.settingsSection === "home"
                        sourceComponent: HomeTab { host: win }
                    }
                    Loader {
                        width: contentCol.width; visible: active
                        active: ShellState.settingsSection === "themes"
                        sourceComponent: ThemesTab { host: win }
                    }
                    Loader {
                        width: contentCol.width; visible: active
                        active: ShellState.settingsSection === "desktop_bar"
                        sourceComponent: DesktopBarTab { host: win }
                    }
                    Loader {
                        width: contentCol.width; visible: active
                        active: ShellState.settingsSection === "wallpaper"
                        sourceComponent: WallpaperTab { host: win }
                    }
                    Loader {
                        width: contentCol.width; visible: active
                        active: ShellState.settingsSection === "system_apps"
                        sourceComponent: ThemeEngineTab { host: win }
                    }
                    Loader {
                        width: contentCol.width; visible: active
                        active: ShellState.settingsSection === "launcher"
                        sourceComponent: SpotlightTab { host: win }
                    }
                    Loader {
                        width: contentCol.width; visible: active
                        active: ShellState.settingsSection === "notifications"
                        sourceComponent: AlertsTab { host: win }
                    }
                    Loader {
                        width: contentCol.width; visible: active
                        active: ShellState.settingsSection === "performance"
                        sourceComponent: PerformanceTab { host: win }
                    }
                    Loader {
                        width: contentCol.width; visible: active
                        active: ShellState.settingsSection === "shortcuts"
                        sourceComponent: ShortcutsTab { host: win }
                    }
                }
            }

            ManiaScrollBar { flick: flick }
        }
    }
}
