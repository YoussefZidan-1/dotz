import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services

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
    implicitWidth: 1040
    implicitHeight: 690
    minimumSize: Qt.size(780, 520)
    color: Theme.canvas
    visible: ShellState.settingsOpen

    onVisibleChanged: {
        if (visible) {
            win.pageToken++
            win.scanWallpapers()
            if (!win.navItems.some(n => n.id === ShellState.settingsSection))
                ShellState.settingsSection = "themes"
        } else if (ShellState.settingsOpen) {
            ShellState.settingsOpen = false
        }
    }

    property int pageToken: 0
    property var wallpaperList: []
    property string themeFilter: "all"       // "all" | "dark" | "light"
    property string searchQuery: ""
    property bool savedFlash: false

    readonly property string activeThemeId: Config.activeTheme === "" ? "mania" : Config.activeTheme
    readonly property string shellWallDir: Qt.resolvedUrl("../wallpapers/").toString().replace(/^file:\/\//, "")
    readonly property string userWallDir: (Quickshell.env("HOME") || "") + "/Wallpapers"

    readonly property var navItems: [
        { id: "themes",      label: "THEMES",      icon: "star" },
        { id: "appearance",  label: "APPEARANCE",  icon: "gear" },
        { id: "clock",       label: "CLOCK & BAR", icon: "bell" },
        { id: "depth",       label: "DEPTH WALL",  icon: "moon" },
        { id: "spotlight",   label: "SPOTLIGHT",   icon: "ring" },
        { id: "alerts",      label: "ALERTS",      icon: "note" },
        { id: "performance", label: "PERFORMANCE", icon: "power" }
    ]

    // Curated catalog of 21 verified pure color-only palettes (matching theme/themes/*.json)
    readonly property var themeCatalog: [
        { id: "mania",                name: "Mania Classic",        kind: "light", desc: "Authentic golden Mania",  c: "#F8D000", s: "#0B1240", b: "#0028D8", g: "#F8E000", a: "#D81800", y: "#28D8FF", t: "#000000" },
        { id: "mania-enhanced",       name: "Mania Enhanced",       kind: "dark",  desc: "Full Mania, zero strain", c: "#161D3A", s: "#111730", b: "#2149C9", g: "#EBC846", a: "#D93E32", y: "#48CBF2", t: "#E8EEF8" },
        { id: "mania-night",          name: "Mania Night",          kind: "dark",  desc: "Softer low-glare Mania",  c: "#D4AE22", s: "#0E1430", b: "#1A44B8", g: "#E6C83A", a: "#CC3022", y: "#48C4E8", t: "#0A0C16" },
        { id: "tokyo-night",          name: "Tokyo Night",          kind: "dark",  desc: "Neon dusk indigo",        c: "#1A1B26", s: "#1F2335", b: "#3D59A1", g: "#E0AF68", a: "#DB4B4B", y: "#7DCFFF", t: "#C0CAF5" },
        { id: "tokyo-storm",          name: "Tokyo Storm",          kind: "dark",  desc: "Slate midnight blue",     c: "#24283B", s: "#1F2335", b: "#3D59A1", g: "#E0AF68", a: "#DB4B4B", y: "#7DCFFF", t: "#C0CAF5" },
        { id: "catppuccin-mocha",     name: "Catppuccin Mocha",     kind: "dark",  desc: "Cozy pastel dark",        c: "#1E1E2E", s: "#181825", b: "#4D6AB3", g: "#F9E2AF", a: "#D95D7A", y: "#89DCEB", t: "#CDD6F4" },
        { id: "catppuccin-macchiato", name: "Catppuccin Macchiato", kind: "dark",  desc: "Warm mid-dark indigo",    c: "#24273A", s: "#1E2030", b: "#506BB0", g: "#EED49F", a: "#D65C74", y: "#8BD5CA", t: "#CAD3F5" },
        { id: "catppuccin-latte",     name: "Catppuccin Latte",     kind: "light", desc: "Crisp daylight pastel",   c: "#EFF1F5", s: "#2F3447", b: "#1E66F5", g: "#DF8E1D", a: "#D20F39", y: "#04A5E5", t: "#2B2F40" },
        { id: "gruvbox-dark",         name: "Gruvbox Dark",         kind: "dark",  desc: "Retro warm amber",        c: "#282828", s: "#32302F", b: "#458588", g: "#FABD2F", a: "#CC241D", y: "#8EC07C", t: "#EBDBB2" },
        { id: "gruvbox-light",        name: "Gruvbox Light",        kind: "light", desc: "Vintage cream paper",     c: "#FBF1C7", s: "#32302F", b: "#076678", g: "#D79921", a: "#CC241D", y: "#427B58", t: "#282828" },
        { id: "dracula",              name: "Dracula",              kind: "dark",  desc: "Violet & neon mint",      c: "#282A36", s: "#21222C", b: "#6272A4", g: "#F1FA8C", a: "#D94C58", y: "#8BE9FD", t: "#F8F8F2" },
        { id: "nord",                 name: "Nord",                 kind: "dark",  desc: "Arctic frost blues",      c: "#2E3440", s: "#292E39", b: "#5E81AC", g: "#EBCB8B", a: "#BF616A", y: "#88C0D0", t: "#ECEFF4" },
        { id: "kanagawa",             name: "Kanagawa Wave",        kind: "dark",  desc: "Japanese ink & wave",     c: "#1F1F28", s: "#1A1A22", b: "#36547F", g: "#E6C384", a: "#C34043", y: "#7FB4CA", t: "#DCD7BA" },
        { id: "rose-pine",            name: "Rose Pine",            kind: "dark",  desc: "Muted rose & iris",       c: "#191724", s: "#1F1D2E", b: "#31748F", g: "#F6C177", a: "#C94E72", y: "#9CCFD8", t: "#E0DEF4" },
        { id: "everforest",           name: "Everforest Dark",      kind: "dark",  desc: "Calm forest sage",        c: "#2D353B", s: "#272E33", b: "#4E7880", g: "#DBBC7F", a: "#C95E60", y: "#83C092", t: "#D3C6AA" },
        { id: "one-dark",             name: "One Dark Pro",         kind: "dark",  desc: "Balanced studio slate",   c: "#282C34", s: "#21252B", b: "#3B70B8", g: "#E5C07B", a: "#C9525C", y: "#56B6C2", t: "#DCDFE4" },
        { id: "solarized-dark",       name: "Solarized Dark",       kind: "dark",  desc: "Ergonomic deep teal",     c: "#002B36", s: "#073642", b: "#268BD2", g: "#B58900", a: "#DC322F", y: "#2AA198", t: "#EEE8D5" },
        { id: "vesper",               name: "Vesper OLED",          kind: "dark",  desc: "Pure black & amber",      c: "#101010", s: "#161616", b: "#3A3A3A", g: "#FFC799", a: "#D95757", y: "#99FFE4", t: "#E8E8E8" },
        { id: "oxocarbon",            name: "Oxocarbon",            kind: "dark",  desc: "IBM Carbon neon",         c: "#161616", s: "#1E1E1E", b: "#0F62FE", g: "#EE5396", a: "#DA1E28", y: "#33B1FF", t: "#F2F4F8" },
        { id: "synthwave",            name: "Synthwave '84",        kind: "dark",  desc: "Outrun magenta & cyan",   c: "#262335", s: "#1F1B2E", b: "#495495", g: "#FEDE5D", a: "#E6396E", y: "#36F9F6", t: "#EDEAF8" },
        { id: "ayu-mirage",           name: "Ayu Mirage",           kind: "dark",  desc: "Clean marine slate",      c: "#1F2430", s: "#191E28", b: "#365B7A", g: "#FFCC66", a: "#D95757", y: "#73D0FF", t: "#CCCAC2" },
        { id: "material-ocean",       name: "Material Ocean",       kind: "dark",  desc: "Abyssal ocean blue",      c: "#0F111A", s: "#141724", b: "#3B5998", g: "#FFCB6B", a: "#D94A58", y: "#89DDFF", t: "#C4C9E6" }
    ]

    // Quick search index covering every setting across all 7 tabs
    readonly property var searchIndex: [
        { section: "themes",      title: "Color Themes Gallery",     desc: "Browse " + win.themeCatalog.length + " color-only palettes (Mania Enhanced, Tokyo Night, Catppuccin, Gruvbox...)" },
        { section: "appearance",  title: "Reduced Motion",           desc: "Pause ambient spinning rings, twinkling stars, header bob & pulsing dots." },
        { section: "appearance",  title: "Always Show Media Chip",   desc: "Keep Sound Test bar chip visible even when no player is running." },
        { section: "appearance",  title: "Bar Reserve Height",       desc: "Top-edge exclusive zone reserved for tiled windows (px)." },
        { section: "appearance",  title: "Compact Media Threshold",  desc: "Collapse bar media title to bars-only below this width." },
        { section: "clock",       title: "24-Hour Format",           desc: "Synced live across Bar, Hub Clock, and Depth Wallpaper." },
        { section: "clock",       title: "Show Seconds",             desc: "Display ticking seconds inside the pill beside the clock." },
        { section: "clock",       title: "Clock Color Style",        desc: "Cycle between GOLD, CYAN, and RETRO clock gradients." },
        { section: "clock",       title: "Alarms & Stopwatch",       desc: "Manage persistent alarms directly inside the Mania Hub." },
        { section: "depth",       title: "Enable Depth Wallpaper",   desc: "Layer 1 (BG) -> Layer 2 (Clock/Widgets) -> Layer 3 (FG cutout)." },
        { section: "depth",       title: "Edit Mode (Widgets)",      desc: "Open KDE-style Edit Mode to add Clocks, CAVA & Music widgets." },
        { section: "depth",       title: "Layer 2 Clock Widget",     desc: "Choose Full Clock, Time Only, or Giant Hour Only." },
        { section: "depth",       title: "Cutout Model",             desc: "auto, birefnet-general-lite, isnet-anime, or u2netp." },
        { section: "depth",       title: "Available Wallpapers",     desc: "Switch wallpaper image & regenerate foreground cutout." },
        { section: "spotlight",   title: "Spotlight Max Width",      desc: "Maximum horizontal width of the Smart Spotlight bar." },
        { section: "spotlight",   title: "Max Visible Rows",         desc: "Rows displayed before scrolling." },
        { section: "spotlight",   title: "Emoji Result Cap",         desc: "Maximum emojis shown per query." },
        { section: "spotlight",   title: "Link Preview Circle Size", desc: "Diameter of circular website icons in Clipboard mode." },
        { section: "spotlight",   title: "Clipboard History Limit",  desc: "Max non-favorite entries saved across reboots." },
        { section: "alerts",      title: "Toast Width & Margins",    desc: "Width and top/bottom offset of notification toasts and OSD." },
        { section: "alerts",      title: "Test Alert & Task Manager",desc: "Preview notifications, clear history, or open Task Manager." },
        { section: "performance", title: "Bar Stats Poll Interval",  desc: "CPU/RAM /proc sampling interval (higher = lower CPU)." },
        { section: "performance", title: "Overlay Unload Hold",      desc: "Grace period before destroying closed Drawers GPU buffers." },
        { section: "performance", title: "Idle GC Sweep Delay",      desc: "Wait time after closing overlays before running V4 gc()." },
        { section: "performance", title: "Reset Config Overrides",   desc: "Restore ~/.config/dotz/config.json to built-in defaults." }
    ]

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
        flick.contentY = 0
        win.pageToken++
        if (id === "depth") win.scanWallpapers()
    }

    function scanWallpapers() {
        if (wallScan.running) return
        wallScan.running = true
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
            "for d in \"" + win.shellWallDir + "\" \"" + win.userWallDir + "\"; do " +
            "[ -d \"$d\" ] && find \"$d\" -maxdepth 1 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) ! -iname '*.fg.png' ! -iname '*_fg.png' ! -iname '*-fg.png'; " +
            "done | sort -u"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                win.wallpaperList = (this.text || "").split("\n").map(s => s.trim()).filter(s => s.length > 0)
            }
        }
    }

    // ---------------- REUSABLE SETTING COMPONENTS ----------------
    component SettingCard: Slant {
        default property alias inner: cardCol.data
        width: contentCol.width
        height: cardCol.implicitHeight + 28
        slant: 6
        fill: Theme.surfaceDark
        borderColor: Theme.ink
        borderWidth: 2
        shadowVisible: true
        shadowColor: Theme.ink
        shadowX: 4
        shadowY: 4
        padLeft: 18
        padRight: 18
        padTop: 14
        padBottom: 14

        Column {
            id: cardCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 11
        }
    }

    component SettingRow: Item {
        id: sr
        property string title: ""
        property string desc: ""
        default property alias control: ctrlSlot.data
        width: parent ? parent.width : 400
        height: Math.max(38, textCol.implicitHeight + 8)

        Column {
            id: textCol
            anchors.left: parent.left
            anchors.right: ctrlSlot.left
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Text {
                width: parent.width
                text: sr.title
                elide: Text.ElideRight
                color: Theme.white
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 13
                font.bold: true
            }
            Text {
                visible: sr.desc.length > 0
                width: parent.width
                text: sr.desc
                wrapMode: Text.Wrap
                color: Theme.textSub
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
            }
        }

        Row {
            id: ctrlSlot
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
        }
    }

    component TogglePill: Slant {
        id: tp
        property bool checked: false
        signal toggled()
        width: 72
        height: 26
        slant: 7
        fill: tp.checked ? Theme.green : Theme.tagFill
        borderColor: tp.checked ? Theme.gold : Theme.ringSlate
        borderWidth: 1.5
        shadowVisible: false

        Behavior on fill { ColorAnimation { duration: 140 } }

        Rectangle {
            width: 24
            height: 18
            y: 4
            x: tp.checked ? (tp.width - width - 8) : 8
            color: Theme.white
            border.color: Theme.ink
            border.width: 1.5
            Behavior on x { SpringAnimation { spring: 6.5; damping: 0.36 } }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            x: tp.checked ? 14 : (tp.width - implicitWidth - 14)
            text: tp.checked ? "ON" : "OFF"
            color: Theme.white
            font.family: Theme.monoFamily
            font.pixelSize: 10
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: tp.toggled()
        }
    }

    component Stepper: Row {
        id: st
        property real value: 0
        property real step: 1
        property real minVal: 0
        property real maxVal: 100
        property string suffix: ""
        signal stepped(real newVal)
        spacing: 6

        ManiaButton {
            text: "-"
            fontSize: 12
            barHeight: 24
            popRoom: 6
            minWidth: 28
            slant: 5
            shadowSize: 2
            onClicked: st.stepped(Math.max(st.minVal, Math.round((st.value - st.step) * 100) / 100))
        }
        Slant {
            width: Math.max(68, valTxt.implicitWidth + 20)
            height: 24
            slant: 5
            fill: Theme.ink
            borderColor: Theme.gold
            borderWidth: 1.5
            shadowVisible: false
            anchors.verticalCenter: parent.verticalCenter
            Text {
                id: valTxt
                anchors.centerIn: parent
                text: (Number.isInteger(st.step) ? Math.round(st.value) : st.value.toFixed(2)) + st.suffix
                color: Theme.gold
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
                font.bold: true
            }
        }
        ManiaButton {
            text: "+"
            fontSize: 12
            barHeight: 24
            popRoom: 6
            minWidth: 28
            slant: 5
            shadowSize: 2
            onClicked: st.stepped(Math.min(st.maxVal, Math.round((st.value + st.step) * 100) / 100))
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
                                    color: navBtn.active ? Theme.gold : Theme.white
                                    accentColor: navBtn.active ? Theme.goldDeep : Theme.cyanDeep
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: navBtn.modelData.label
                                    color: navBtn.active ? Theme.gold : Theme.white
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
                                font.family: "JetBrainsMono Nerd Font"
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
                                font.family: "JetBrainsMono Nerd Font"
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
                        color: Theme.textSub
                        font.family: "JetBrainsMono Nerd Font"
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
                        font.family: "JetBrainsMono Nerd Font"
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
                            color: Theme.white
                            selectionColor: Theme.blue
                            selectedTextColor: Theme.gold
                            font.family: "JetBrainsMono Nerd Font"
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
                            font.family: "JetBrainsMono Nerd Font"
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
                        Text { anchors.centerIn: parent; text: "X"; color: Theme.white; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true }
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
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Text {
                        id: svTxt
                        anchors.centerIn: parent
                        text: win.savedFlash ? "SAVED!" : "AUTO-SAVE"
                        color: win.savedFlash ? Theme.white : Theme.textSub
                        font.family: "JetBrainsMono Nerd Font"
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
                            font.family: "JetBrainsMono Nerd Font"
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
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 12; font.bold: true
                                        }
                                        Text {
                                            width: parent.width; elide: Text.ElideRight
                                            text: sRow.modelData.desc
                                            color: Theme.textSub
                                            font.family: "JetBrainsMono Nerd Font"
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
                                            font.family: "JetBrainsMono Nerd Font"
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

                    // -------- 0) THEMES GALLERY (21 COLOR-ONLY PALETTES!) --------
                    ManiaSlideItem {
                        visible: ShellState.settingsSection === "themes"
                        width: contentCol.width
                        height: thCol.implicitHeight
                        token: win.pageToken
                        active: win.visible && visible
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
                                        onClicked: win.applyRandomTheme()
                                    }
                                    ManiaButton {
                                        text: "MANIA"
                                        quiet: true
                                        fontSize: 11; barHeight: 26; popRoom: 6; minWidth: 74; slant: 6; shadowSize: 2
                                        onClicked: win.applyTheme("mania")
                                    }
                                }
                            }

                            // Filter bar: ALL / DARK / LIGHT
                            Row {
                                spacing: 8
                                Repeater {
                                    model: [
                                        { id: "all",   lbl: "ALL (" + win.themeCatalog.length + ")" },
                                        { id: "dark",  lbl: "DARK (" + win.darkCount + ")" },
                                        { id: "light", lbl: "LIGHT (" + win.lightCount + ")" }
                                    ]
                                    ManiaButton {
                                        required property var modelData
                                        text: modelData.lbl
                                        accent: win.themeFilter === modelData.id
                                        quiet: win.themeFilter !== modelData.id
                                        fontSize: 10; barHeight: 24; popRoom: 5; minWidth: 92; slant: 6; shadowSize: 2
                                        onClicked: win.themeFilter = modelData.id
                                    }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    leftPadding: 8
                                    text: "Pure color swaps — instant live reload, zero restart."
                                    color: Theme.textOnCanvas
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    visible: thCol.width >= 600
                                }
                            }

                            // Empty search state
                            SettingCard {
                                visible: win.filteredThemes.length === 0
                                Text {
                                    text: "No themes match \"" + win.searchQuery + "\"."
                                    color: Theme.textSub
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                            }

                            // Responsive visual theme swatch grid
                            Grid {
                                visible: win.filteredThemes.length > 0
                                width: parent.width
                                columns: win.themeCols
                                columnSpacing: 12
                                rowSpacing: 12

                                Repeater {
                                    model: win.filteredThemes
                                    Rectangle {
                                        id: tCard
                                        required property var modelData
                                        readonly property bool isActive: win.activeThemeId === modelData.id
                                        width: Math.floor((thCol.width - (win.themeCols - 1) * 12) / win.themeCols)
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
                                                    font.family: "JetBrainsMono Nerd Font"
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
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 12
                                                    font.bold: true
                                                }
                                                Text {
                                                    width: 42
                                                    horizontalAlignment: Text.AlignRight
                                                    text: tCard.modelData.kind.toUpperCase()
                                                    color: tCard.modelData.kind === "light" ? Theme.gold : Theme.cyan
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 10
                                                }
                                            }
                                            Text {
                                                width: parent.width
                                                elide: Text.ElideRight
                                                text: tCard.modelData.desc
                                                color: Theme.textSub
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 10
                                            }
                                        }

                                        MouseArea {
                                            id: tM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.applyTheme(tCard.modelData.id)
                                        }
                                    }
                                }
                            }

                            SettingCard {
                                Text {
                                    width: parent.width
                                    wrapMode: Text.Wrap
                                    text: "Want your own palette? Copy any file in theme/themes/ (e.g. tokyo-night.json) to <name>.json and launch with DOTZ_THEME=<name>. All 50 color tokens hot-reload live."
                                    color: Theme.textSub
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }

                    // -------- 1) APPEARANCE & BAR --------
                    ManiaSlideItem {
                        visible: ShellState.settingsSection === "appearance"
                        width: contentCol.width
                        height: appCol.implicitHeight
                        token: win.pageToken
                        active: win.visible && visible
                        delay: 10

                        Column {
                            id: appCol
                            width: parent.width
                            spacing: 14

                            CutoutText {
                                text: "APPEARANCE & BAR"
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

                            SettingCard {
                                SettingRow {
                                    title: "Active Palette (" + Theme.name + ")"
                                    desc: "Switch across " + win.themeCatalog.length + " color-only themes with live mini-UI previews."
                                    ManiaButton {
                                        text: "OPEN THEMES"
                                        iconKind: "star"
                                        accent: true
                                        fontSize: 11; barHeight: 26; popRoom: 6; minWidth: 126; slant: 6; shadowSize: 2
                                        onClicked: win.switchSection("themes")
                                    }
                                }
                                Row {
                                    spacing: 8
                                    Repeater {
                                        model: [
                                            { lbl: "CANVAS",  c: Theme.canvas },
                                            { lbl: "BLUE",    c: Theme.blue },
                                            { lbl: "CRIMSON", c: Theme.crimson },
                                            { lbl: "GREEN",   c: Theme.green },
                                            { lbl: "CYAN",    c: Theme.cyan },
                                            { lbl: "GOLD",    c: Theme.gold },
                                            { lbl: "DARK",    c: Theme.surfaceDark }
                                        ]
                                        Column {
                                            required property var modelData
                                            spacing: 4
                                            Rectangle {
                                                width: 52; height: 28
                                                color: modelData.c
                                                border.color: Theme.white; border.width: 1.5
                                            }
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: modelData.lbl
                                                color: Theme.textSub
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 10
                                            }
                                        }
                                    }
                                }
                            }

                            SettingCard {
                                SettingRow {
                                    title: "Reduced Motion"
                                    desc: "Pause ambient spinning rings, twinkling stars, header bob & pulsing dots."
                                    TogglePill {
                                        checked: Config.reducedMotion
                                        onToggled: win.setCfg("motion.reduced", !Config.reducedMotion)
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Always Show Media Chip"
                                    desc: "Keep the Sound Test chip visible even when no player is running."
                                    TogglePill {
                                        checked: Config.barAlwaysShowMedia
                                        onToggled: win.setCfg("bar.alwaysShowMedia", !Config.barAlwaysShowMedia)
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Bar Reserve Height"
                                    desc: "Top-edge exclusive zone reserved for tiled windows (px)."
                                    Stepper {
                                        value: Config.barReserveHeight; step: 2; minVal: 56; maxVal: 110; suffix: " px"
                                        onStepped: (v) => win.setCfg("bar.reserveHeight", Math.round(v))
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Compact Media Threshold"
                                    desc: "Collapse bar media title to bars-only below this width."
                                    Stepper {
                                        value: Config.barCompactMediaWidth; step: 40; minVal: 760; maxVal: 1800; suffix: " px"
                                        onStepped: (v) => win.setCfg("bar.compactMediaWidth", Math.round(v))
                                    }
                                }
                            }
                        }
                    }

                    // -------- 2) CLOCK & BAR --------
                    ManiaSlideItem {
                        visible: ShellState.settingsSection === "clock"
                        width: contentCol.width
                        height: clkCol.implicitHeight
                        token: win.pageToken
                        active: win.visible && visible
                        delay: 10

                        Column {
                            id: clkCol
                            width: parent.width
                            spacing: 14

                            CutoutText {
                                text: "CLOCK & ALARMS"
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

                            SettingCard {
                                Slant {
                                    width: parent.width; height: 68; slant: 8
                                    fill: Theme.blue; borderColor: Theme.gold; borderWidth: 2; shadowVisible: false
                                    Row {
                                        anchors.centerIn: parent; spacing: 10
                                        CutoutText {
                                            text: Time.time
                                            color: Time.heroTop; bottomColor: Time.heroBot
                                            outlineColor: Theme.ink; shadowColor: Theme.ink
                                            outlineWidth: 2.6; shadowX: 2; shadowY: 3; shadowSteps: 2
                                            font.family: Theme.displayFamily; font.pixelSize: 36
                                        }
                                        Text {
                                            visible: Time.showSec || Time.ampm.length > 0
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: (Time.showSec && Time.ampm.length > 0) ? (Time.seconds + " " + Time.ampm) : (Time.showSec ? Time.seconds : Time.ampm)
                                            color: Theme.white; font.family: Theme.logoFamily; font.pixelSize: 16
                                        }
                                    }
                                }
                                SettingRow {
                                    title: "24-Hour Format"
                                    desc: "Synced live across Bar, Hub Clock, and Depth Wallpaper."
                                    TogglePill { checked: Time.use24h; onToggled: { Time.toggle24h(); win.flashSaved() } }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Show Seconds"
                                    desc: "Display ticking seconds inside the pill beside the clock."
                                    TogglePill { checked: Time.showSec; onToggled: { Time.toggleSec(); win.flashSaved() } }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Clock Color Style"
                                    desc: "Cycle between GOLD, CYAN, and RETRO clock gradients."
                                    ManiaButton {
                                        text: Time.styleIdx === 0 ? "GOLD" : (Time.styleIdx === 1 ? "CYAN" : "RETRO")
                                        accent: true; fontSize: 12; barHeight: 26; popRoom: 8; minWidth: 92; slant: 6; shadowSize: 2
                                        onClicked: { Time.cycleStyle(); win.flashSaved() }
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Alarms & Stopwatch"
                                    desc: "Manage persistent alarms directly inside the Mania Hub."
                                    ManiaButton {
                                        text: "OPEN CLOCKS"
                                        fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 118; slant: 6; shadowSize: 2
                                        onClicked: { ShellState.settingsOpen = false; ShellState.openDashboardTab("clock") }
                                    }
                                }
                            }
                        }
                    }

                    // -------- 3) DEPTH WALLPAPER --------
                    ManiaSlideItem {
                        visible: ShellState.settingsSection === "depth"
                        width: contentCol.width
                        height: depCol.implicitHeight
                        token: win.pageToken
                        active: win.visible && visible
                        delay: 10

                        Column {
                            id: depCol
                            width: parent.width
                            spacing: 14

                            CutoutText {
                                text: "3-LAYER DEPTH WALLPAPER"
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

                            SettingCard {
                                SettingRow {
                                    title: "Enable Depth Wallpaper"
                                    desc: "Layer 1 (BG) -> Layer 2 (Clock/Widgets) -> Layer 3 (FG cutout)."
                                    TogglePill { checked: Depth.enabled; onToggled: { Depth.toggle(); win.flashSaved() } }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Edit Layout on Desktop (SUPER + SHIFT + E)"
                                    desc: "Open KDE-style Edit Mode to add Clocks, CAVA & Music widgets, resize with borders, and undo with Ctrl+Z."
                                    ManiaButton {
                                        text: "EDIT MODE"
                                        iconKind: "gear"
                                        accent: true; fontSize: 12; barHeight: 26; popRoom: 8; minWidth: 126; slant: 6; shadowSize: 2
                                        onClicked: {
                                            if (!Depth.enabled) Depth.toggle()
                                            ShellState.settingsOpen = false
                                            Depth.enterEditMode()
                                        }
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Layer 2 Clock Widget"
                                    desc: "Choose between Full Clock, Time Only, or Giant Hour Only."
                                    Row {
                                        spacing: 6
                                        Repeater {
                                            model: [
                                                { id: "full", lbl: "FULL" },
                                                { id: "time", lbl: "TIME" },
                                                { id: "hour", lbl: "HOUR" }
                                            ]
                                            ManiaButton {
                                                required property var modelData
                                                text: modelData.lbl
                                                accent: Depth.showClock && Depth.clockStyle === modelData.id
                                                quiet: !(Depth.showClock && Depth.clockStyle === modelData.id)
                                                fontSize: 11; barHeight: 24; popRoom: 6; minWidth: 58; slant: 5; shadowSize: 2
                                                onClicked: { Depth.setClockStyle(modelData.id); win.flashSaved() }
                                            }
                                        }
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Show Clock / Date Pill"
                                    desc: "Load or unload Layer 2 widgets immediately."
                                    Row {
                                        spacing: 8
                                        TogglePill { checked: Depth.showClock; onToggled: { Depth.toggleClock(); win.flashSaved() } }
                                        TogglePill { checked: Depth.showDate; onToggled: { Depth.toggleDate(); win.flashSaved() } }
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Scale & Opacity"
                                    desc: "Adjust size and opacity of the clock behind the subject."
                                    Row {
                                        spacing: 8
                                        Stepper {
                                            value: Depth.clockScale; step: 0.1; minVal: 0.45; maxVal: 2.2; suffix: "x"
                                            onStepped: (v) => { Depth.setClockScale(v); Depth.persist(); win.flashSaved() }
                                        }
                                        Stepper {
                                            value: Depth.clockOpacity; step: 0.05; minVal: 0.1; maxVal: 1.0; suffix: ""
                                            onStepped: (v) => { Depth.setClockOpacity(v); win.flashSaved() }
                                        }
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Cutout Model"
                                    desc: "auto = razor-sharp edge flood-fill or birefnet-general-lite."
                                    Row {
                                        spacing: 6
                                        Repeater {
                                            model: ["auto", "birefnet-general-lite", "isnet-anime", "u2netp"]
                                            ManiaButton {
                                                required property string modelData
                                                text: modelData === "birefnet-general-lite" ? "BIREF" : modelData.toUpperCase()
                                                accent: Depth.model === modelData
                                                quiet: Depth.model !== modelData
                                                fontSize: 10; barHeight: 22; popRoom: 6; minWidth: 52; slant: 5; shadowSize: 2
                                                onClicked: { Depth.setModel(modelData); win.setCfg("depth.model", modelData) }
                                            }
                                        }
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Actions"
                                    desc: Depth.generating ? "Generating foreground cutout..." : ("Active: " + (Depth.wallpaperPath ? Depth.wallpaperPath.split("/").pop() : "None"))
                                    Row {
                                        spacing: 8
                                        ManiaButton {
                                            text: "REGENERATE"
                                            accent: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 108; slant: 6; shadowSize: 2
                                            onClicked: Depth.generateForeground(true)
                                        }
                                        ManiaButton {
                                            text: "RESET POS"
                                            quiet: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 92; slant: 6; shadowSize: 2
                                            onClicked: { Depth.resetClock(); Depth.persist(); win.flashSaved() }
                                        }
                                    }
                                }
                            }

                            SettingCard {
                                Text { text: "AVAILABLE WALLPAPERS"; color: Theme.gold; font.family: Theme.displayFamily; font.pixelSize: 14 }
                                Text {
                                    visible: win.wallpaperList.length === 0
                                    text: "No images found in wallpapers/ or ~/Wallpapers/."
                                    color: Theme.textSub; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
                                }
                                Repeater {
                                    model: win.wallpaperList
                                    Slant {
                                        id: wItem
                                        required property string modelData
                                        readonly property bool selected: Depth.wallpaperPath === modelData
                                        width: parent.width; height: 34; slant: 6
                                        fill: selected ? Theme.blue : (wmItemM.containsMouse ? Theme.surfaceHover : Theme.ink)
                                        borderColor: selected ? Theme.gold : Theme.gridLine
                                        borderWidth: selected ? 2 : 1; shadowVisible: false
                                        padLeft: 12; padRight: 10
                                        Row {
                                            anchors.fill: parent; spacing: 8
                                            Text {
                                                width: parent.width - 76; anchors.verticalCenter: parent.verticalCenter
                                                text: wItem.modelData.split("/").pop()
                                                elide: Text.ElideRight
                                                color: wItem.selected ? Theme.gold : Theme.white
                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: wItem.selected ? "ACTIVE" : "USE"
                                                color: wItem.selected ? Theme.green : Theme.cyan
                                                font.family: Theme.monoFamily; font.pixelSize: 10
                                            }
                                        }
                                        MouseArea {
                                            id: wmItemM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { Depth.setWallpaper(wItem.modelData, true); win.flashSaved() }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // -------- 4) SPOTLIGHT & CLIPBOARD --------
                    ManiaSlideItem {
                        visible: ShellState.settingsSection === "spotlight"
                        width: contentCol.width
                        height: spCol.implicitHeight
                        token: win.pageToken
                        active: win.visible && visible
                        delay: 10

                        Column {
                            id: spCol
                            width: parent.width
                            spacing: 14

                            CutoutText {
                                text: "SPOTLIGHT & CLIPBOARD"
                                color: Theme.gold; outlineColor: Theme.ink; shadowColor: Theme.ink
                                outlineWidth: 2.5; shadowX: 2; shadowY: 2.5; shadowSteps: 2
                                font.family: Theme.titleFamily; font.pixelSize: 28
                            }

                            SettingCard {
                                SettingRow {
                                    title: "Spotlight Max Width"
                                    desc: "Maximum horizontal width of the Smart Spotlight bar."
                                    Stepper { value: Config.spotlightMaxWidth; step: 40; minVal: 480; maxVal: 1200; suffix: " px"; onStepped: (v) => win.setCfg("spotlight.maxWidth", Math.round(v)) }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Max Visible Rows"
                                    desc: "Rows displayed before scrolling."
                                    Stepper { value: Config.spotlightMaxVisibleRows; step: 1; minVal: 3; maxVal: 10; onStepped: (v) => win.setCfg("spotlight.maxVisibleRows", Math.round(v)) }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Emoji Result Cap"
                                    desc: "Maximum emojis shown per query (keeps scrolling instant)."
                                    Stepper { value: Config.spotlightEmojiResultLimit; step: 20; minVal: 40; maxVal: 400; onStepped: (v) => win.setCfg("spotlight.emojiResultLimit", Math.round(v)) }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Link Preview Circle Size"
                                    desc: "Diameter of circular website icons in Clipboard mode."
                                    Stepper { value: Config.spotlightLinkBadgeSize; step: 2; minVal: 20; maxVal: 44; suffix: " px"; onStepped: (v) => win.setCfg("spotlight.linkBadgeSize", Math.round(v)) }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Clipboard History Limit"
                                    desc: "Max non-favorite entries saved across reboots."
                                    Stepper { value: Config.clipboardMaxEntries; step: 50; minVal: 100; maxVal: 2000; onStepped: (v) => win.setCfg("clipboard.maxEntries", Math.round(v)) }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Clear General Clipboard"
                                    desc: "Removes history while keeping Favorites & locked vault items."
                                    ManiaButton {
                                        text: "CLEAR HISTORY"
                                        danger: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 124; slant: 6; shadowSize: 2
                                        onClicked: { Clipboard.clearAll(); Notifs.pushTest("CLIPBOARD", "CLEANED", "Favorites & locked items kept safe.", 1) }
                                    }
                                }
                            }
                        }
                    }

                    // -------- 5) ALERTS & SYSTEM --------
                    ManiaSlideItem {
                        visible: ShellState.settingsSection === "alerts"
                        width: contentCol.width
                        height: alCol.implicitHeight
                        token: win.pageToken
                        active: win.visible && visible
                        delay: 10

                        Column {
                            id: alCol
                            width: parent.width
                            spacing: 14

                            CutoutText {
                                text: "ALERTS & SYSTEM"
                                color: Theme.gold; outlineColor: Theme.ink; shadowColor: Theme.ink
                                outlineWidth: 2.5; shadowX: 2; shadowY: 2.5; shadowSteps: 2
                                font.family: Theme.titleFamily; font.pixelSize: 28
                            }

                            SettingCard {
                                SettingRow {
                                    title: "Toast Width"
                                    desc: "Width of incoming notification toast cards."
                                    Stepper { value: Config.notifWidth; step: 20; minVal: 300; maxVal: 580; suffix: " px"; onStepped: (v) => win.setCfg("notifications.width", Math.round(v)) }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Toast Top Margin"
                                    desc: "Distance below the top of the screen."
                                    Stepper { value: Config.notifTopMargin; step: 4; minVal: 56; maxVal: 180; suffix: " px"; onStepped: (v) => win.setCfg("notifications.topMargin", Math.round(v)) }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "OSD Bottom Margin"
                                    desc: "Distance above the bottom edge for volume/brightness OSD."
                                    Stepper { value: Config.osdBottomMargin; step: 6; minVal: 20; maxVal: 180; suffix: " px"; onStepped: (v) => win.setCfg("osd.bottomMargin", Math.round(v)) }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Quick Test & Actions"
                                    desc: "Preview notifications, clear history, or open Task Manager."
                                    Row {
                                        spacing: 8
                                        ManiaButton {
                                            text: "TEST ALERT"
                                            accent: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 100; slant: 6; shadowSize: 2
                                            onClicked: Notifs.pushTest("SETTINGS", "LOOKING GOOD!", "Live notification preview from dotz Settings.", 1)
                                        }
                                        ManiaButton {
                                            text: "CLEAR"
                                            danger: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 74; slant: 6; shadowSize: 2
                                            onClicked: Notifs.clearHistory()
                                        }
                                        ManiaButton {
                                            text: "TASK MGR"
                                            fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 92; slant: 6; shadowSize: 2
                                            onClicked: TaskMgr.openWindow()
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // -------- 6) PERFORMANCE & RESET --------
                    ManiaSlideItem {
                        visible: ShellState.settingsSection === "performance"
                        width: contentCol.width
                        height: pfCol.implicitHeight
                        token: win.pageToken
                        active: win.visible && visible
                        delay: 10

                        Column {
                            id: pfCol
                            width: parent.width
                            spacing: 14

                            CutoutText {
                                text: "PERFORMANCE & RESET"
                                color: Theme.gold; outlineColor: Theme.ink; shadowColor: Theme.ink
                                outlineWidth: 2.5; shadowX: 2; shadowY: 2.5; shadowSteps: 2
                                font.family: Theme.titleFamily; font.pixelSize: 28
                            }

                            SettingCard {
                                SettingRow {
                                    title: "Bar Stats Poll Interval"
                                    desc: "How often CPU/RAM meters sample /proc (higher = lower CPU)."
                                    Stepper { value: Config.statsIntervalMs; step: 500; minVal: 1000; maxVal: 10000; suffix: " ms"; onStepped: (v) => win.setCfg("stats.intervalMs", Math.round(v)) }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Overlay Unload Hold"
                                    desc: "Grace period before destroying closed Drawers GPU buffers."
                                    Stepper { value: Config.overlayUnloadHoldMs; step: 40; minVal: 260; maxVal: 1200; suffix: " ms"; onStepped: (v) => win.setCfg("motion.overlayUnloadHoldMs", Math.round(v)) }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Idle GC Sweep Delay"
                                    desc: "Wait time after closing overlays before running V4 gc()."
                                    Stepper { value: Config.idleGcDelayMs; step: 100; minVal: 400; maxVal: 3000; suffix: " ms"; onStepped: (v) => win.setCfg("motion.idleGcDelayMs", Math.round(v)) }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                                SettingRow {
                                    title: "Reset Config Overrides"
                                    desc: "Clears ~/.config/dotz/config.json back to built-in defaults."
                                    ManiaButton {
                                        text: "RESET ALL"
                                        danger: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 102; slant: 6; shadowSize: 2
                                        onClicked: { Config.resetAll(); win.flashSaved(); Notifs.pushTest("SETTINGS", "DEFAULTS RESTORED", "All config overrides cleared.", 1) }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ManiaScrollBar { flick: flick }
        }
    }
}
