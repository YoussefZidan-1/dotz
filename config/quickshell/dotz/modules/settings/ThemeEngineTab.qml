import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

// Calm, chrome-adaptive System Apps page wrapping native `dotz-theme`.
// Syncs Hyprland, GTK, Qt, KDE, Kvantum, cursors, terminals, shell tools,
// editors, Electron, browsers, Zed, and Flatpak.
Item {
    id: tabRoot
    required property var host
    width: parent ? parent.width : 600
    implicitHeight: innerSlide.height
    height: implicitHeight

    property string previewTab: "terminal"   // "terminal" | "ui" | "code"
    property bool schedOpen: false
    property bool targetsOpen: false
    property bool doctorOpen: false

    readonly property var themeIds: Theme.catalog.map(t => t.id)
    readonly property var accentSwatches: ["#2149C9", "#EBC846", "#28D8FF", "#D93E32", "#28AD5C", "#BB9AF7", "#FF9E64", "#F7768E"]
    readonly property var targetItems: [
        { k: "syncHyprland",   l: "Hyprland",          d: "Borders, rounding & gaps" },
        { k: "syncCursors",    l: "Cursors / XWayland", d: "Pointer pack & size" },
        { k: "syncGtk",        l: "GTK 2/3/4",         d: "CSS & dotz-gtk wrapper" },
        { k: "syncQt",         l: "Qt 5/6",            d: "qtct palettes & icons" },
        { k: "syncKde",        l: "KDE / Dolphin",     d: "Color scheme file" },
        { k: "syncKvantum",    l: "Kvantum SVG",       d: "Parameterized theme" },
        { k: "syncTerminals",  l: "Terminals",         d: "Kitty, Foot, Alacritty" },
        { k: "syncShellTools", l: "Shell Tools",       d: "Starship, bat, eza, btop" },
        { k: "syncEditors",    l: "Terminal Editors",  d: "Neovim, Yazi, lazygit" },
        { k: "syncElectron",   l: "Discord / Electron", d: "Vesktop & Electron apps" },
        { k: "syncBrowsers",   l: "Browsers",          d: "Zen / Firefox CSS" },
        { k: "syncZed",        l: "Zed Editor",        d: "Generated Zed theme" },
        { k: "syncFlatpak",    l: "Flatpak",           d: "Native theme overrides" }
    ]

    function buildDoctorGroups() {
        const d = ThemeEngine.doctor || ({})
        const groups = [
            {
                label: "Tools",
                items: [
                    { l: "gsettings",       ok: !!d.hasGsettings },
                    { l: "hyprctl",         ok: !!d.hasHyprctl },
                    { l: "xsettingsd",      ok: !!d.hasXsettingsd },
                    { l: "xsettingsd live", ok: !!d.xsettingsdRunning },
                    { l: "xrdb",            ok: !!d.hasXrdb },
                    { l: "kvantum",         ok: !!d.hasKvantum },
                    { l: "flatpak",         ok: !!d.hasFlatpak }
                ]
            },
            {
                label: "Synced Files",
                items: [
                    { l: "XCursor cfg",     ok: !!d.xcursorSynced },
                    { l: "GTK3/4 CSS",      ok: !!d.gtk3Synced && !!d.gtk4Synced },
                    { l: "dotz-gtk",        ok: !!d.gtkWrapper },
                    { l: "Qt6 palette",     ok: !!d.qt6Synced },
                    { l: "KDE colors",      ok: !!d.kdeSynced },
                    { l: "Kvantum cfg",     ok: !!d.kvantumSynced },
                    { l: "Kvantum SVG",     ok: !!d.kvantumSvg },
                    { l: "Colloid base",    ok: !!d.kvantumColloid },
                    { l: "Zsh theme",       ok: !!d.zshSynced },
                    { l: "Starship",        ok: !!d.starshipSynced },
                    { l: "eza YAML",        ok: !!d.ezaSynced },
                    { l: "bat tmTheme",     ok: !!d.batSynced },
                    { l: "Neovim",          ok: !!d.nvimSynced },
                    { l: "Yazi",            ok: !!d.yaziSynced },
                    { l: "lazygit",         ok: !!d.lazygitSynced },
                    { l: "Snapshot",        ok: !!d.hasSnapshot }
                ]
            },
            {
                label: "App Wiring",
                items: [
                    { l: "Zsh wired",       ok: !!d.zshWired },
                    { l: "Alacritty wired", ok: !!d.alacrittyWired },
                    { l: "Foot wired",      ok: !!d.footWired },
                    { l: "btop wired",      ok: !!d.btopWired },
                    { l: "tmux wired",      ok: !!d.tmuxWired },
                    { l: "Rofi wired",      ok: !!d.rofiWired },
                    { l: "Browser CSS",     ok: !!d.userChromeWired }
                ]
            }
        ]
        let okCount = 0
        let total = 0
        for (let g = 0; g < groups.length; g++) {
            const arr = groups[g].items
            arr.sort((a, b) => (a.ok === b.ok) ? a.l.localeCompare(b.l) : (a.ok ? 1 : -1))
            for (let i = 0; i < arr.length; i++) {
                total++
                if (arr[i].ok) okCount++
            }
        }
        return { groups: groups, okCount: okCount, total: total }
    }

    readonly property var doctorSummary: tabRoot.buildDoctorGroups()
    property bool _discoveryRanOnce: false

    function syncExpandedFromHost() {
        const rid = tabRoot.host.highlightRowId
        if (rid === "sys_schedule") tabRoot.schedOpen = true
        if (rid === "sys_targets" || (tabRoot.host.expandAdvanced && rid === "sys_targets")) tabRoot.targetsOpen = true
        if (rid === "sys_doctor" || (tabRoot.host.expandAdvanced && rid === "sys_doctor")) tabRoot.doctorOpen = true
    }

    Component.onCompleted: {
        if (!tabRoot._discoveryRanOnce) {
            tabRoot._discoveryRanOnce = true
            ThemeEngine.refreshDiscovery()
        }
        syncExpandedFromHost()
    }

    Connections {
        target: tabRoot.host
        function onHighlightRowIdChanged() { tabRoot.syncExpandedFromHost() }
    }

    ManiaSlideItem {
        id: innerSlide
        visible: true
        width: tabRoot.width
        height: teCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: teCol
            width: parent.width
            spacing: 14

            PageHeader {
                title: "System Apps"
                subtitle: "Keep Hyprland, GTK, Qt, terminals, cursors, and editors matched to your dotz theme."
                statusText: ThemeEngine.applying ? "SYNCING..." : (ThemeEngine.enabled ? "SYNC ON" : "DOTZ ONLY")
                statusColor: ThemeEngine.applying ? Theme.gold : (ThemeEngine.enabled ? Theme.green : Theme.uiTextSub)

                ManiaButton {
                    text: "Backup"
                    popOut: false; quiet: true; fontSize: 10; barHeight: 26; hPadding: 10; minWidth: 64
                    slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                    onClicked: { ThemeEngine.takeSnapshot(); tabRoot.host.flashSaved() }
                }
                ConfirmButton {
                    visible: !!(ThemeEngine.doctor && ThemeEngine.doctor.hasSnapshot)
                    text: "Restore"
                    confirmText: "Confirm Restore"
                    barHeight: 26; minWidth: 68; fontSize: 10
                    onConfirmed: { ThemeEngine.rollbackSnapshot(); tabRoot.host.flashSaved() }
                }
                ManiaButton {
                    text: "Apply Now"
                    popOut: false; accent: true; fontSize: 10; barHeight: 26; hPadding: 12; minWidth: 84
                    slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                    onClicked: { ThemeEngine.applyNow(true); tabRoot.host.flashSaved() }
                }
            }

            // 1) MASTER SYNC + COMPACT LIVE PREVIEW
            SettingCard {
                rowId: "sys_sync"
                highlighted: tabRoot.host.highlightRowId === "sys_sync"

                SettingRow {
                    title: "Sync Theme to Other Apps"
                    desc: ThemeEngine.applying
                        ? "Updating desktop toolkits..."
                        : (ThemeEngine.lastApplyMs > 0
                            ? ("Synced " + ThemeEngine.lastTargets + " app groups in " + ThemeEngine.lastApplyMs.toFixed(1) + " ms.")
                            : ("Status: " + ThemeEngine.lastStatus))
                    TogglePill {
                        checked: ThemeEngine.enabled
                        onToggled: {
                            ThemeEngine.setProp("enabled", !ThemeEngine.enabled, false)
                            if (ThemeEngine.enabled) ThemeEngine.applyNow(true)
                            tabRoot.host.flashSaved()
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }

                Item {
                    width: parent.width
                    height: Math.max(prevBtnsFlow.implicitHeight, prevBadgesFlow.implicitHeight)
                        + (width < 580 ? Math.min(prevBtnsFlow.implicitHeight, prevBadgesFlow.implicitHeight) + 8 : 0)

                    readonly property bool stackPrev: width < 580

                    Flow {
                        id: prevBtnsFlow
                        anchors.left: parent.left
                        y: parent.stackPrev ? 0 : Math.round((parent.height - implicitHeight) / 2)
                        width: parent.stackPrev ? parent.width : Math.min(parent.width * 0.54, 290)
                        spacing: 6
                        Repeater {
                            model: [
                                { id: "terminal", label: "Terminal" },
                                { id: "ui",       label: "Apps" },
                                { id: "code",     label: "Code" }
                            ]
                            ManiaButton {
                                required property var modelData
                                text: modelData.label
                                popOut: false
                                accent: tabRoot.previewTab === modelData.id
                                quiet: tabRoot.previewTab !== modelData.id
                                fontSize: 10; barHeight: 22; hPadding: 10; minWidth: 62
                                slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                                onClicked: tabRoot.previewTab = modelData.id
                            }
                        }
                    }

                    Flow {
                        id: prevBadgesFlow
                        anchors.right: parent.right
                        anchors.left: parent.stackPrev ? parent.left : undefined
                        y: parent.stackPrev ? (prevBtnsFlow.implicitHeight + 8) : Math.round((parent.height - implicitHeight) / 2)
                        layoutDirection: parent.stackPrev ? Qt.LeftToRight : Qt.RightToLeft
                        spacing: 6

                        Rectangle {
                            id: contrastBadge
                            readonly property real cr: ThemeEngine.lastContrast || 0
                            readonly property string grade: cr >= 7.0 ? "Excellent" : (cr >= 4.5 ? "Good" : "Low")
                            readonly property color gcol: cr >= 7.0 ? Theme.green : (cr >= 4.5 ? Theme.gold : Theme.red)
                            width: crTxt.implicitWidth + 14; height: 22
                            radius: Theme.chromeIsSlanted ? 0 : 4
                            color: Qt.alpha(gcol, 0.2)
                            border.color: gcol; border.width: 1
                            Text {
                                id: crTxt; anchors.centerIn: parent
                                text: contrastBadge.cr > 0
                                    ? (contrastBadge.grade + " · " + contrastBadge.cr.toFixed(1) + ":1")
                                    : "Contrast —"
                                color: Theme.isDark ? contrastBadge.gcol : Theme.uiText
                                font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                                textFormat: Text.PlainText
                            }
                        }

                        Rectangle {
                            id: modeBadge
                            width: modeTxt.implicitWidth + 14; height: 22
                            radius: Theme.chromeIsSlanted ? 0 : 4
                            color: Theme.surfaceHover
                            border.color: Theme.gridLine; border.width: 1
                            Text {
                                id: modeTxt; anchors.centerIn: parent
                                text: (ThemeEngine.lastThemeName || Theme.name || "dotz") + " · " + (ThemeEngine.lastKind || "dark")
                                color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }

                Rectangle {
                    id: termPreview
                    readonly property var a: (ThemeEngine.lastAnsi && ThemeEngine.lastAnsi.length === 16) ? ThemeEngine.lastAnsi : []
                    function c(idx, fb) { return (a.length > idx && a[idx]) ? a[idx] : fb }
                    function labelCol(hex) {
                        const s = String(hex || "#000000")
                        if (s.length < 7) return "#FFFFFF"
                        const r = parseInt(s.substr(1, 2), 16)
                        const g = parseInt(s.substr(3, 2), 16)
                        const b = parseInt(s.substr(5, 2), 16)
                        return ((r * 0.299 + g * 0.587 + b * 0.114) > 150) ? "#101218" : "#F5F7FC"
                    }

                    width: parent.width
                    height: 118
                    radius: Theme.chromeIsSlanted ? 0 : 6
                    color: ThemeEngine.lastTermBg || Theme.surfaceDeep
                    border.color: ThemeEngine.lastAccent || Theme.blue
                    border.width: 1.5
                    clip: true

                    Rectangle {
                        id: termBar
                        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                        height: 22
                        color: Qt.darker(ThemeEngine.lastTermBg || Theme.surfaceDeep, 1.2)
                        Row {
                            anchors.left: parent.left; anchors.leftMargin: 8; anchors.verticalCenter: parent.verticalCenter
                            spacing: 6
                            Rectangle { width: 8; height: 8; radius: 4; color: termPreview.c(1, Theme.red) }
                            Rectangle { width: 8; height: 8; radius: 4; color: termPreview.c(3, Theme.gold) }
                            Rectangle { width: 8; height: 8; radius: 4; color: termPreview.c(2, Theme.green) }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: tabRoot.previewTab === "terminal" ? "kitty — zsh"
                                : (tabRoot.previewTab === "ui" ? "GTK / Qt Window" : "neovim — dotz_theme.lua")
                            color: termPreview.c(8, Theme.uiTextSub)
                            font.family: Theme.uiMonoFamily; font.pixelSize: 10
                            textFormat: Text.PlainText
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                            text: (ThemeEngine.lastTermBg || "").toUpperCase()
                            color: termPreview.c(8, Theme.uiTextSub)
                            font.family: Theme.uiMonoFamily; font.pixelSize: 10
                            textFormat: Text.PlainText
                        }
                    }

                    Column {
                        visible: tabRoot.previewTab === "terminal"
                        anchors.top: termBar.bottom; anchors.topMargin: 8
                        anchors.left: parent.left; anchors.leftMargin: 10
                        anchors.right: parent.right; anchors.rightMargin: 10
                        spacing: 4

                        Row {
                            spacing: 6
                            Text { text: "❯"; color: termPreview.c(5, Theme.cyan); font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            Text { text: "eza"; color: termPreview.c(2, Theme.green); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "--icons"; color: termPreview.c(6, Theme.cyan); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "~/.config/"; color: termPreview.c(4, Theme.blue); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "# synced"; color: termPreview.c(8, Theme.uiTextDim); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                        }
                        Row {
                            spacing: 8
                            Text { text: "M"; color: termPreview.c(3, Theme.gold); font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            Text { text: "Kvantum/dotz.svg"; color: termPreview.c(12, Theme.blue); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "●"; color: termPreview.c(2, Theme.green); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "Dotz.colors"; color: ThemeEngine.lastTermFg || Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "✕"; color: termPreview.c(1, Theme.red); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "err"; color: termPreview.c(9, Theme.red); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                        }
                        Column {
                            width: parent.width; spacing: 3; topPadding: 4
                            Row {
                                width: parent.width; spacing: 3
                                Repeater {
                                    model: 8
                                    Rectangle {
                                        required property int index
                                        readonly property string hex: termPreview.c(index, Theme.surfaceHover)
                                        width: (parent.width - 21) / 8; height: 16
                                        color: hex; border.color: Qt.alpha(Theme.ink, 0.35); border.width: 1
                                        Text { anchors.centerIn: parent; text: index; color: termPreview.labelCol(parent.hex); opacity: 0.85; font.family: Theme.uiMonoFamily; font.pixelSize: 9 }
                                    }
                                }
                            }
                            Row {
                                width: parent.width; spacing: 3
                                Repeater {
                                    model: 8
                                    Rectangle {
                                        required property int index
                                        readonly property string hex: termPreview.c(index + 8, Theme.surfaceHover)
                                        width: (parent.width - 21) / 8; height: 16
                                        color: hex; border.color: Qt.alpha(Theme.ink, 0.35); border.width: 1
                                        Text { anchors.centerIn: parent; text: index + 8; color: termPreview.labelCol(parent.hex); opacity: 0.85; font.family: Theme.uiMonoFamily; font.pixelSize: 9 }
                                    }
                                }
                            }
                        }
                    }

                    Row {
                        visible: tabRoot.previewTab === "ui"
                        anchors.top: termBar.bottom; anchors.bottom: parent.bottom
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.margins: 8
                        spacing: 8

                        Rectangle {
                            width: 120; height: parent.height
                            radius: Math.min(8, ThemeEngine.rounding)
                            color: Qt.lighter(ThemeEngine.lastTermBg || Theme.surfaceDeep, 1.15)
                            border.color: termPreview.c(8, Theme.gridLine); border.width: 1
                            Column {
                                anchors.fill: parent; anchors.margins: 6; spacing: 5
                                Rectangle {
                                    width: parent.width; height: 20; radius: Math.min(6, ThemeEngine.rounding)
                                    color: ThemeEngine.lastAccent || Theme.blue
                                    Text { anchors.centerIn: parent; text: "Documents"; color: termPreview.labelCol(ThemeEngine.lastAccent || "#2149C9"); font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                }
                                Text { leftPadding: 6; text: "Downloads"; color: ThemeEngine.lastTermFg; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                Text { leftPadding: 6; text: "Pictures"; color: termPreview.c(8, Theme.uiTextSub); font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                            }
                        }

                        Column {
                            width: parent.width - 128
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            Rectangle {
                                width: parent.width; height: 26; radius: Math.min(6, ThemeEngine.rounding)
                                color: Qt.darker(ThemeEngine.lastTermBg || Theme.surfaceDeep, 1.1)
                                border.color: ThemeEngine.lastAccent || Theme.blue; border.width: 1.5
                                Text { anchors.left: parent.left; anchors.leftMargin: 8; anchors.verticalCenter: parent.verticalCenter; text: "Search files..."; color: termPreview.c(8, Theme.uiTextSub); font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                            }
                            Row {
                                spacing: 8
                                Rectangle {
                                    width: 78; height: 26; radius: Math.min(6, ThemeEngine.rounding)
                                    color: ThemeEngine.lastAccent || Theme.blue
                                    Text { anchors.centerIn: parent; text: "Primary"; color: termPreview.labelCol(ThemeEngine.lastAccent || "#2149C9"); font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                }
                                Rectangle {
                                    width: 82; height: 26; radius: Math.min(6, ThemeEngine.rounding)
                                    color: Qt.lighter(ThemeEngine.lastTermBg || Theme.surfaceDeep, 1.25)
                                    border.color: termPreview.c(8, Theme.gridLine); border.width: 1
                                    Text { anchors.centerIn: parent; text: "Secondary"; color: ThemeEngine.lastTermFg; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                }
                                Rectangle {
                                    width: 64; height: 26; radius: Math.min(6, ThemeEngine.rounding)
                                    color: Qt.alpha(termPreview.c(2, Theme.green), 0.24)
                                    border.color: termPreview.c(2, Theme.green); border.width: 1
                                    Text { anchors.centerIn: parent; text: "Saved"; color: termPreview.c(2, Theme.green); font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                }
                            }
                        }
                    }

                    Column {
                        visible: tabRoot.previewTab === "code"
                        anchors.top: termBar.bottom; anchors.topMargin: 10
                        anchors.left: parent.left; anchors.leftMargin: 12
                        anchors.right: parent.right; anchors.rightMargin: 12
                        spacing: 4
                        Row {
                            spacing: 6
                            Text { text: "local"; color: termPreview.c(5, Theme.cyan); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "theme"; color: ThemeEngine.lastTermFg; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "="; color: termPreview.c(6, Theme.cyan); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "require"; color: termPreview.c(4, Theme.blue); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "(\"dotz_theme\")"; color: termPreview.c(2, Theme.green); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                        }
                        Row {
                            spacing: 6
                            Text { text: "if"; color: termPreview.c(5, Theme.cyan); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "contrast >= "; color: ThemeEngine.lastTermFg; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "7.0"; color: termPreview.c(3, Theme.gold); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "then"; color: termPreview.c(5, Theme.cyan); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "-- excellent"; color: termPreview.c(8, Theme.uiTextDim); font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.italic: true }
                        }
                        Row {
                            spacing: 6
                            Text { text: "  theme.apply"; color: termPreview.c(4, Theme.blue); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "("; color: ThemeEngine.lastTermFg; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "true"; color: termPreview.c(3, Theme.gold); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: ")"; color: ThemeEngine.lastTermFg; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "end"; color: termPreview.c(5, Theme.cyan); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                        }
                    }
                }
            }

            // 2) BASIC LOOK (ACCENT, CURSOR, ICONS, GTK, FONT)
            SettingCard {
                title: "BASIC LOOK"
                subtitle: "Colors, mouse pointer, icons, app skin, and font size."
                titleColor: Theme.cyan

                Column {
                    width: parent.width
                    spacing: 8
                    SettingRow {
                        title: "Accent Color"
                        desc: "Leave on Theme Default or override with any #HEX color."
                        rowId: "sys_accent"
                        highlighted: tabRoot.host.highlightRowId === "sys_accent"
                        modified: ThemeEngine.accentOverride !== ""
                        onResetRequested: { ThemeEngine.setProp("accentOverride", ""); accentInput.text = ""; tabRoot.host.flashSaved() }
                        ManiaButton {
                            text: "Theme Default"
                            popOut: false
                            accent: ThemeEngine.accentOverride === ""
                            quiet: ThemeEngine.accentOverride !== ""
                            fontSize: 10; barHeight: 24; hPadding: 10; minWidth: 96
                            slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                            onClicked: { ThemeEngine.setProp("accentOverride", ""); accentInput.text = ""; tabRoot.host.flashSaved() }
                        }
                    }
                    Flow {
                        width: parent.width
                        spacing: 8
                        Repeater {
                            model: tabRoot.accentSwatches
                            Rectangle {
                                required property string modelData
                                width: 26; height: 24
                                radius: Theme.chromeIsSlanted ? 0 : 4
                                color: modelData
                                border.color: ThemeEngine.accentOverride.toUpperCase() === modelData.toUpperCase() ? Theme.uiText : Theme.ink
                                border.width: ThemeEngine.accentOverride.toUpperCase() === modelData.toUpperCase() ? 2.5 : 1.5
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { accentInput.text = modelData; ThemeEngine.setProp("accentOverride", modelData); tabRoot.host.flashSaved() }
                                }
                            }
                        }
                        Rectangle {
                            readonly property string curTrim: accentInput.text.trim()
                            readonly property bool hexValid: curTrim === "" || /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/.test(curTrim)
                            width: 94; height: 24
                            radius: Theme.chromeIsSlanted ? 0 : 4
                            color: Theme.surfaceDeep
                            border.color: !hexValid ? Theme.red : (accentInput.activeFocus ? Theme.gold : Theme.gridLine)
                            border.width: 1.5
                            TextInput {
                                id: accentInput
                                anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                                verticalAlignment: Text.AlignVCenter
                                color: parent.hexValid ? Theme.uiText : Theme.red
                                font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                text: ThemeEngine.accentOverride
                                onAccepted: {
                                    let v = text.trim()
                                    if (/^#[0-9a-fA-F]{3}$/.test(v)) {
                                        v = "#" + v[1] + v[1] + v[2] + v[2] + v[3] + v[3]
                                        text = v.toUpperCase()
                                    }
                                    if (v === "" || /^#[0-9a-fA-F]{6}$/.test(v)) {
                                        ThemeEngine.setProp("accentOverride", v.toUpperCase())
                                        tabRoot.host.flashSaved()
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }

                Column {
                    width: parent.width
                    spacing: 10
                    Rectangle {
                        width: parent.width
                        height: curPicker.implicitHeight + curStrip.height + 24
                        radius: Theme.chromeIsSlanted ? 0 : 6
                        color: tabRoot.host.highlightRowId === "sys_cursor" ? Qt.alpha(Theme.gold, 0.14) : "transparent"
                        border.color: tabRoot.host.highlightRowId === "sys_cursor" ? Theme.gold : "transparent"
                        border.width: tabRoot.host.highlightRowId === "sys_cursor" ? 1.5 : 0
                        Column {
                            anchors.fill: parent
                            anchors.margins: tabRoot.host.highlightRowId === "sys_cursor" ? 6 : 0
                            spacing: 8
                            AssetPicker {
                                id: curPicker
                                label: "Cursor Theme"
                                hint: "Applied to Wayland, XWayland, GTK, Qt, KDE, and Flatpak."
                                selected: ThemeEngine.cursorTheme
                                items: ThemeEngine.cursors
                                previewMode: "cursor"
                                previewMap: ThemeEngine.cursorPreviews
                                accentColor: ThemeEngine.lastAccent || Theme.blue
                                onPicked: (v) => { ThemeEngine.setProp("cursorTheme", v); tabRoot.host.flashSaved() }
                            }
                            Row {
                                id: curStrip
                                width: parent.width; height: 48; spacing: 8
                                Repeater {
                                    model: [
                                        { k: "arrow",   l: "Arrow" },
                                        { k: "pointer", l: "Pointer" },
                                        { k: "text",    l: "Text" },
                                        { k: "wait",    l: "Wait" }
                                    ]
                                    Rectangle {
                                        required property var modelData
                                        readonly property string src: (ThemeEngine.cursorStrip && ThemeEngine.cursorStrip[modelData.k]) ? ThemeEngine.cursorStrip[modelData.k] : ""
                                        width: (parent.width - 24) / 4; height: 48
                                        radius: Theme.chromeIsSlanted ? 0 : 5
                                        color: Theme.surfaceDeep
                                        border.color: Theme.gridLine; border.width: 1
                                        Image {
                                            visible: parent.src.length > 0
                                            anchors.top: parent.top; anchors.topMargin: 5; anchors.horizontalCenter: parent.horizontalCenter
                                            width: 22; height: 22; sourceSize.width: 44; sourceSize.height: 44
                                            fillMode: Image.PreserveAspectFit; smooth: true; cache: false; source: parent.src
                                        }
                                        Text {
                                            visible: parent.src.length === 0
                                            anchors.top: parent.top; anchors.topMargin: 7; anchors.horizontalCenter: parent.horizontalCenter
                                            text: "—"; color: Theme.uiTextDim; font.pixelSize: 12
                                        }
                                        Text {
                                            anchors.bottom: parent.bottom; anchors.bottomMargin: 3; anchors.horizontalCenter: parent.horizontalCenter
                                            text: modelData.l; color: Theme.uiTextSub
                                            font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                        }
                                    }
                                }
                            }
                        }
                    }

                    SettingRow {
                        title: "Cursor Size"
                        desc: "Unified pointer size across all desktop apps."
                        Stepper {
                            value: ThemeEngine.cursorSize; step: 2; minVal: 16; maxVal: 64; suffix: " px"
                            onStepped: (v) => { ThemeEngine.setProp("cursorSize", Math.round(v)); tabRoot.host.flashSaved() }
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }

                Rectangle {
                    width: parent.width; height: iconPicker.implicitHeight + (tabRoot.host.highlightRowId === "sys_icons" ? 12 : 0)
                    radius: Theme.chromeIsSlanted ? 0 : 6
                    color: tabRoot.host.highlightRowId === "sys_icons" ? Qt.alpha(Theme.gold, 0.14) : "transparent"
                    border.color: tabRoot.host.highlightRowId === "sys_icons" ? Theme.gold : "transparent"
                    border.width: tabRoot.host.highlightRowId === "sys_icons" ? 1.5 : 0
                    AssetPicker {
                        id: iconPicker
                        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: tabRoot.host.highlightRowId === "sys_icons" ? 6 : 0
                        label: "Icon Pack"
                        hint: "Previewed using each installed theme's folder icons."
                        selected: ThemeEngine.iconTheme
                        items: ThemeEngine.icons
                        previewMode: "icon"
                        previewMap: ThemeEngine.iconPreviews
                        accentColor: ThemeEngine.lastAccent || Theme.blue
                        onPicked: (v) => { ThemeEngine.setProp("iconTheme", v); tabRoot.host.flashSaved() }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }

                Rectangle {
                    width: parent.width; height: gtkPicker.implicitHeight + (tabRoot.host.highlightRowId === "sys_gtk" ? 12 : 0)
                    radius: Theme.chromeIsSlanted ? 0 : 6
                    color: tabRoot.host.highlightRowId === "sys_gtk" ? Qt.alpha(Theme.gold, 0.14) : "transparent"
                    border.color: tabRoot.host.highlightRowId === "sys_gtk" ? Theme.gold : "transparent"
                    border.width: tabRoot.host.highlightRowId === "sys_gtk" ? 1.5 : 0
                    AssetPicker {
                        id: gtkPicker
                        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: tabRoot.host.highlightRowId === "sys_gtk" ? 6 : 0
                        label: "App Theme (GTK)"
                        hint: "Base theme paired with generated dotz-gtk CSS."
                        selected: ThemeEngine.gtkTheme
                        items: ThemeEngine.gtkThemes
                        previewMode: "gtk"
                        accentColor: ThemeEngine.lastAccent || Theme.blue
                        onPicked: (v) => { ThemeEngine.setProp("gtkTheme", v); tabRoot.host.flashSaved() }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }

                SettingRow {
                    title: "Font Size"
                    desc: "Global base text size synced across GTK, Qt, KDE, and Hyprland."
                    rowId: "sys_font"
                    highlighted: tabRoot.host.highlightRowId === "sys_font"
                    Stepper {
                        value: ThemeEngine.fontSize; step: 1; minVal: 8; maxVal: 18; suffix: " pt"
                        onStepped: (v) => { ThemeEngine.setProp("fontSize", Math.round(v)); tabRoot.host.flashSaved() }
                    }
                }
            }

            // 3) WINDOW & TERMINAL STYLE
            SettingCard {
                title: "WINDOW & TERMINAL STYLE"
                subtitle: "Hyprland window chrome, blur, terminal contrast, and album-art accents."
                titleColor: Theme.gold

                Column {
                    width: parent.width
                    spacing: 8
                    SettingRow {
                        title: "Window Corners, Borders & Gaps"
                        desc: "Corner rounding, border thickness, and inner/outer spacing."
                        rowId: "sys_windows"
                        highlighted: tabRoot.host.highlightRowId === "sys_windows"
                    }
                    Flow {
                        width: parent.width
                        spacing: 8
                        Stepper { value: ThemeEngine.rounding; step: 1; minVal: 0; maxVal: 24; suffix: " rad"; onStepped: (v) => ThemeEngine.setProp("rounding", Math.round(v)) }
                        Stepper { value: ThemeEngine.borderSize; step: 1; minVal: 0; maxVal: 8; suffix: " bdr"; onStepped: (v) => ThemeEngine.setProp("borderSize", Math.round(v)) }
                        Stepper { value: ThemeEngine.gapsIn; step: 1; minVal: 0; maxVal: 24; suffix: " in"; onStepped: (v) => ThemeEngine.setProp("gapsIn", Math.round(v)) }
                        Stepper { value: ThemeEngine.gapsOut; step: 1; minVal: 0; maxVal: 40; suffix: " out"; onStepped: (v) => ThemeEngine.setProp("gapsOut", Math.round(v)) }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Window Blur & Shadows"
                    desc: "Toggle compositor background blur and drop shadows."
                    rowId: "sys_blur"
                    highlighted: tabRoot.host.highlightRowId === "sys_blur"
                    Row {
                        spacing: 14
                        Row {
                            spacing: 6
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "Blur"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            TogglePill { checked: ThemeEngine.blurEnabled; onToggled: ThemeEngine.setProp("blurEnabled", !ThemeEngine.blurEnabled) }
                        }
                        Row {
                            spacing: 6
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "Shadows"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            TogglePill { checked: ThemeEngine.shadowEnabled; onToggled: ThemeEngine.setProp("shadowEnabled", !ThemeEngine.shadowEnabled) }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Keep Terminals Dark"
                    desc: "Great if you use a light desktop theme with a dark terminal."
                    rowId: "sys_term_dark"
                    highlighted: tabRoot.host.highlightRowId === "sys_term_dark"
                    TogglePill { checked: ThemeEngine.keepTerminalsDark; onToggled: ThemeEngine.setProp("keepTerminalsDark", !ThemeEngine.keepTerminalsDark) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Terminal Transparency"
                    desc: "Applied to Kitty, Foot, and Alacritty backgrounds."
                    rowId: "sys_term_opacity"
                    highlighted: tabRoot.host.highlightRowId === "sys_term_opacity"
                    Stepper { value: ThemeEngine.terminalOpacity; step: 5; minVal: 60; maxVal: 100; suffix: "%"; onStepped: (v) => ThemeEngine.setProp("terminalOpacity", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Match Accent to Album Art"
                    desc: "Tint your accent from currently playing music (reverts when paused)."
                    rowId: "sys_media_accent"
                    highlighted: tabRoot.host.highlightRowId === "sys_media_accent"
                    TogglePill { checked: ThemeEngine.mediaAccentSync; onToggled: ThemeEngine.setProp("mediaAccentSync", !ThemeEngine.mediaAccentSync, false) }
                }
            }

            // 4) AUTO DAY / NIGHT SCHEDULE (collapsible)
            SettingCard {
                title: "AUTO DAY / NIGHT SCHEDULE"
                subtitle: ThemeEngine.autoSchedule
                    ? ("Active · Day " + ThemeEngine.dayStartHour + ":00 · Night " + ThemeEngine.nightStartHour + ":00")
                    : "Automatically switch between a light and dark theme by time of day."
                titleColor: Theme.cyan
                collapsible: true
                expanded: tabRoot.schedOpen
                onExpandedChanged: tabRoot.schedOpen = expanded
                rowId: "sys_schedule"
                highlighted: tabRoot.host.highlightRowId === "sys_schedule"

                SettingRow {
                    title: "Automatic Switching"
                    desc: "Swap themes automatically at the hours below."
                    TogglePill { checked: ThemeEngine.autoSchedule; onToggled: ThemeEngine.setProp("autoSchedule", !ThemeEngine.autoSchedule, false) }
                }
                Flow {
                    visible: ThemeEngine.autoSchedule
                    width: parent.width; spacing: 10
                    Stepper { value: ThemeEngine.dayStartHour; step: 1; minVal: 0; maxVal: 23; suffix: ":00 Day"; onStepped: (v) => ThemeEngine.setProp("dayStartHour", Math.round(v), false) }
                    Stepper { value: ThemeEngine.nightStartHour; step: 1; minVal: 0; maxVal: 23; suffix: ":00 Night"; onStepped: (v) => ThemeEngine.setProp("nightStartHour", Math.round(v), false) }
                }
                AssetPicker {
                    visible: ThemeEngine.autoSchedule
                    label: "Day Theme"
                    selected: ThemeEngine.dayTheme
                    items: tabRoot.themeIds
                    previewMode: "gtk"
                    accentColor: Theme.gold
                    onPicked: (v) => { ThemeEngine.setProp("dayTheme", v, false); tabRoot.host.flashSaved() }
                }
                AssetPicker {
                    visible: ThemeEngine.autoSchedule
                    label: "Night Theme"
                    selected: ThemeEngine.nightTheme
                    items: tabRoot.themeIds
                    previewMode: "gtk"
                    accentColor: Theme.blue
                    onPicked: (v) => { ThemeEngine.setProp("nightTheme", v, false); tabRoot.host.flashSaved() }
                }
            }

            // 5) ADVANCED: APP TARGETS (closed by default)
            SettingCard {
                title: "ADVANCED · APP TARGETS"
                subtitle: "Choose which apps and toolkits receive theme sync updates."
                titleColor: Theme.uiTextSub
                collapsible: true
                expanded: tabRoot.targetsOpen
                onExpandedChanged: tabRoot.targetsOpen = expanded
                rowId: "sys_targets"
                highlighted: tabRoot.host.highlightRowId === "sys_targets"

                Flow {
                    width: parent.width; spacing: 8
                    Repeater {
                        model: tabRoot.targetItems
                        Rectangle {
                            id: tgCard
                            required property var modelData
                            readonly property bool on: !!ThemeEngine[modelData.k]
                            readonly property int cols: tabRoot.width < 560 ? 2 : 3
                            width: Math.floor((parent.width - (cols - 1) * 8) / cols)
                            height: 46
                            radius: Theme.chromeIsSlanted ? 0 : 6
                            color: tgCard.on ? Qt.alpha(Theme.green, 0.14) : Theme.surfaceDeep
                            border.color: tgCard.on ? Theme.green : Theme.gridLine
                            border.width: tgCard.on ? 1.5 : 1
                            Column {
                                anchors.left: parent.left; anchors.leftMargin: 10
                                anchors.right: parent.right; anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    text: (tgCard.on ? "✓ " : "○ ") + tgCard.modelData.l
                                    color: tgCard.on ? Theme.uiText : Theme.uiTextSub
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true
                                    textFormat: Text.PlainText
                                }
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    text: tgCard.modelData.d
                                    color: Theme.uiTextSub
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                    textFormat: Text.PlainText
                                }
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    ThemeEngine.setProp(tgCard.modelData.k, !tgCard.on, false)
                                    tabRoot.host.flashSaved()
                                }
                            }
                        }
                    }
                }
            }

            // 6) ADVANCED: HEALTH CHECK & DIAGNOSTICS (closed by default, missing items first!)
            SettingCard {
                title: "ADVANCED · HEALTH CHECK & DIAGNOSTICS"
                subtitle: tabRoot.doctorSummary.okCount + " / " + tabRoot.doctorSummary.total + " Ready  ·  Missing items are listed first."
                titleColor: Theme.uiTextSub
                collapsible: true
                expanded: tabRoot.doctorOpen
                onExpandedChanged: tabRoot.doctorOpen = expanded
                rowId: "sys_doctor"
                highlighted: tabRoot.host.highlightRowId === "sys_doctor"

                Item {
                    width: parent.width; height: 24
                    Rectangle {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        width: docStatTxt.implicitWidth + 16; height: 22
                        radius: Theme.chromeIsSlanted ? 0 : 11
                        color: tabRoot.doctorSummary.okCount === tabRoot.doctorSummary.total
                            ? Qt.alpha(Theme.green, 0.2) : Qt.alpha(Theme.gold, 0.2)
                        border.color: tabRoot.doctorSummary.okCount === tabRoot.doctorSummary.total ? Theme.green : Theme.gold
                        border.width: 1
                        Text {
                            id: docStatTxt; anchors.centerIn: parent
                            text: tabRoot.doctorSummary.okCount + " / " + tabRoot.doctorSummary.total + " Ready"
                            color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                        }
                    }
                    ManiaButton {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: "Rescan"
                        popOut: false; quiet: true; fontSize: 10; barHeight: 22; hPadding: 10; minWidth: 62
                        slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                        onClicked: { ThemeEngine.refreshDiscovery(); tabRoot.host.flashSaved() }
                    }
                }

                // Actionable 3-state target diagnostics from dotz-theme doctor
                Column {
                    visible: Array.isArray(ThemeEngine.doctor.targets) && ThemeEngine.doctor.targets.length > 0
                    width: parent.width
                    spacing: 6
                    Text {
                        text: "TARGET WIRING STATUS"
                        color: Theme.uiTextSub
                        font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                    }
                    Repeater {
                        model: Array.isArray(ThemeEngine.doctor.targets) ? ThemeEngine.doctor.targets : []
                        Rectangle {
                            id: dtRow
                            required property var modelData
                            readonly property string st: String(modelData.state || "unavailable")
                            readonly property color stCol: st === "active" ? Theme.green : (st === "staged" ? Theme.gold : Theme.red)
                            width: parent.width
                            height: Math.max(26, dtCol.implicitHeight + 8)
                            radius: Theme.chromeIsSlanted ? 0 : 4
                            color: Qt.alpha(stCol, 0.10)
                            border.color: stCol
                            border.width: 1
                            Row {
                                id: dtCol
                                anchors.left: parent.left; anchors.leftMargin: 8
                                anchors.right: parent.right; anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8
                                Text {
                                    width: 82
                                    text: String(dtRow.modelData.id || "").toUpperCase()
                                    color: Theme.uiText
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: 78
                                    text: dtRow.st.toUpperCase()
                                    color: dtRow.stCol
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                                }
                                Text {
                                    width: Math.max(60, parent.width - 176)
                                    text: dtRow.st === "active" ? "Synced & wired" : String(dtRow.modelData.hint || "")
                                    color: Theme.uiTextSub
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }
                            }
                        }
                    }
                }

                Repeater {
                    model: tabRoot.doctorSummary.groups
                    Column {
                        required property var modelData
                        width: parent.width
                        spacing: 6
                        Text {
                            text: parent.modelData.label.toUpperCase()
                            color: Theme.uiTextSub
                            font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                        }
                        Flow {
                            width: parent.width; spacing: 6
                            Repeater {
                                model: parent.parent.modelData.items
                                Rectangle {
                                    required property var modelData
                                    width: diTxt.implicitWidth + 16; height: 22
                                    radius: Theme.chromeIsSlanted ? 0 : 4
                                    color: modelData.ok ? Qt.alpha(Theme.green, 0.16) : Qt.alpha(Theme.red, 0.18)
                                    border.color: modelData.ok ? Theme.green : Theme.red
                                    border.width: 1
                                    Text {
                                        id: diTxt; anchors.centerIn: parent
                                        text: (modelData.ok ? "● " : "○ ") + modelData.l
                                        color: Theme.uiText
                                        font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: !modelData.ok
                                        textFormat: Text.PlainText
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
