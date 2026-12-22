import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services

// Floating, movable, resizable Sonic Mania Settings App.
// Configures EVERY shell subsystem live with instant persistence:
//   - Appearance & Theme (live swatch preview, bar reserve & media options)
//   - Clock & Alarms (12h/24h, seconds, style, quick link to Clocks tab)
//   - Depth Wallpaper (toggle, wallpaper picker, cutout model, 3 clock widgets, sliders, edit mode)
//   - Spotlight & Clipboard (sizing, emoji cap, link badge size, history limit)
//   - Alerts & System (OSD/notification layout, polling interval, test actions)
//   - Performance & Reset (unload hold delays, GC delay, reset config.json)
FloatingWindow {
    id: win

    title: "dotz Settings"
    implicitWidth: 980
    implicitHeight: 650
    minimumSize: Qt.size(760, 500)
    color: Theme.canvas
    visible: ShellState.settingsOpen

    onVisibleChanged: {
        if (visible) {
            win.pageToken++
            win.scanWallpapers()
        } else if (ShellState.settingsOpen) {
            ShellState.settingsOpen = false
        }
    }

    property int pageToken: 0
    property var wallpaperList: []

    readonly property string shellWallDir: Qt.resolvedUrl("../wallpapers/").toString().replace(/^file:\/\//, "")
    readonly property string userWallDir: (Quickshell.env("HOME") || "") + "/Wallpapers"

    readonly property var navItems: [
        { id: "appearance",  label: "APPEARANCE",  icon: "star" },
        { id: "clock",       label: "CLOCK & BAR", icon: "bell" },
        { id: "depth",       label: "DEPTH WALL",  icon: "moon" },
        { id: "spotlight",   label: "SPOTLIGHT",   icon: "ring" },
        { id: "alerts",      label: "ALERTS",      icon: "note" },
        { id: "performance", label: "PERFORMANCE", icon: "power" }
    ]

    function switchSection(id) {
        if (ShellState.settingsSection === id) return
        ShellState.settingsSection = id
        win.pageToken++
        if (id === "depth") win.scanWallpapers()
    }

    function scanWallpapers() {
        if (wallScan.running) return
        wallScan.running = true
    }

    // List images in dotz/wallpapers/ and ~/Wallpapers/ (skipping *.fg.png sidecars!)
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
                const lines = (this.text || "").split("\n").map(s => s.trim()).filter(s => s.length > 0)
                win.wallpaperList = lines
            }
        }
    }

    // ---------------- REUSABLE SETTING ROW ----------------
    component SettingCard: Slant {
        default property alias inner: cardCol.data
        width: contentCol.width
        height: cardCol.implicitHeight + 28
        slant: 6
        fill: Theme.surfaceDark
        borderColor: Theme.ink
        borderWidth: 2.5
        shadowVisible: true
        shadowColor: Theme.ink
        shadowX: 4
        shadowY: 4
        padLeft: 16
        padRight: 16
        padTop: 12
        padBottom: 12

        Column {
            id: cardCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 10
        }
    }

    component SettingRow: Item {
        id: sr
        property string title: ""
        property string desc: ""
        default property alias control: ctrlSlot.data
        width: parent ? parent.width : 400
        height: Math.max(36, textCol.implicitHeight + 6)

        Column {
            id: textCol
            anchors.left: parent.left
            anchors.right: ctrlSlot.left
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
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
                font.pixelSize: 10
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
            width: Math.max(66, valTxt.implicitWidth + 20)
            height: 24
            slant: 5
            fill: Theme.ink
            borderColor: Theme.gold
            borderWidth: 1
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
    PanelFrame {
        anchors.fill: parent
        showRings: true
        animActive: win.visible
        padding: 16
        borderWidth: 0
        showShadow: false

        // Left cobalt sidebar navigation
        Rectangle {
            id: sidebar
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 214
            color: Theme.surfaceNav
            border.color: Theme.ink
            border.width: 3

            Column {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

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
                        slant: 8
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

                        MouseArea {
                            id: navM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.switchSection(navBtn.modelData.id)
                        }
                    }
                }

                Item { width: 1; height: Math.max(8, sidebar.height - 474) }

                ManiaButton {
                    width: parent.width
                    text: "EDIT MODE"
                    iconKind: "gear"
                    accent: true
                    fontSize: 11
                    barHeight: 28
                    popRoom: 6
                    slant: 7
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
                    text: "SUPER + SHIFT + E"
                    color: Theme.gold
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                    font.bold: true
                }

                Text {
                    width: parent.width
                    text: "THEME: " + Theme.name.toUpperCase()
                    color: Theme.cyan
                    font.family: Theme.monoFamily
                    font.pixelSize: 10
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: "Live auto-saved to\n~/.config/dotz/"
                    color: Theme.textSub
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                }
            }
        }

        // Right scrollable content pane
        Flickable {
            id: flick
            anchors.left: sidebar.right
            anchors.leftMargin: 18
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            contentWidth: width
            contentHeight: contentCol.implicitHeight + 36
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: contentCol
                width: flick.width - 10
                spacing: 14

                // -------- 1) APPEARANCE & THEME --------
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
                            Text { text: "ACTIVE THEME PALETTE  (" + Theme.name.toUpperCase() + ")"; color: Theme.gold; font.family: Theme.displayFamily; font.pixelSize: 14 }
                            SettingRow {
                                title: "Theme Preset"
                                desc: "Live color-only switch with zero restart — layout & fonts stay pure Mania."
                                Row {
                                    spacing: 8
                                    Repeater {
                                        model: [
                                            { id: "mania", label: "MANIA", w: 80 },
                                            { id: "mania-night", label: "MANIA NIGHT", w: 112 },
                                            { id: "tokyo-night", label: "TOKYO NIGHT", w: 112 }
                                        ]
                                        ManiaButton {
                                            required property var modelData
                                            readonly property bool isAct: (modelData.id === "mania" && Config.activeTheme === "") || Config.activeTheme === modelData.id
                                            text: modelData.label
                                            accent: isAct
                                            quiet: !isAct
                                            fontSize: 11; barHeight: 26; popRoom: 6; minWidth: modelData.w; slant: 6; shadowSize: 2
                                            onClicked: Config.setValue("theme.active", modelData.id)
                                        }
                                    }
                                }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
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
                            Text {
                                width: parent.width
                                wrapMode: Text.Wrap
                                text: "Copy theme/themes/mania.json to <name>.json and launch with DOTZ_THEME=<name> to recolor all tokens and pixel icons."
                                color: Theme.textSub
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                            }
                        }

                        SettingCard {
                            SettingRow {
                                title: "Reduced Motion"
                                desc: "Pause ambient spinning rings, twinkling stars, header bob & pulsing dots."
                                TogglePill {
                                    checked: Config.reducedMotion
                                    onToggled: Config.setValue("motion.reduced", !Config.reducedMotion)
                                }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "Always Show Media Chip"
                                desc: "Keep the Sound Test chip visible even when no player is running."
                                TogglePill {
                                    checked: Config.barAlwaysShowMedia
                                    onToggled: Config.setValue("bar.alwaysShowMedia", !Config.barAlwaysShowMedia)
                                }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "Bar Reserve Height"
                                desc: "Top-edge exclusive zone reserved for tiled windows (px)."
                                Stepper {
                                    value: Config.barReserveHeight; step: 2; minVal: 56; maxVal: 110; suffix: " px"
                                    onStepped: (v) => Config.setValue("bar.reserveHeight", Math.round(v))
                                }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "Compact Media Threshold"
                                desc: "Collapse bar media title to bars-only below this width."
                                Stepper {
                                    value: Config.barCompactMediaWidth; step: 40; minVal: 760; maxVal: 1800; suffix: " px"
                                    onStepped: (v) => Config.setValue("bar.compactMediaWidth", Math.round(v))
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
                                width: parent.width; height: 68; slant: 10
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
                                TogglePill { checked: Time.use24h; onToggled: Time.toggle24h() }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "Show Seconds"
                                desc: "Display ticking seconds inside the pill beside the clock."
                                TogglePill { checked: Time.showSec; onToggled: Time.toggleSec() }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "Clock Color Style"
                                desc: "Cycle between GOLD, CYAN, and RETRO clock gradients."
                                ManiaButton {
                                    text: Time.styleIdx === 0 ? "GOLD" : (Time.styleIdx === 1 ? "CYAN" : "RETRO")
                                    accent: true; fontSize: 12; barHeight: 26; popRoom: 8; minWidth: 92; slant: 6; shadowSize: 2
                                    onClicked: Time.cycleStyle()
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
                                TogglePill { checked: Depth.enabled; onToggled: Depth.toggle() }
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
                                            onClicked: Depth.setClockStyle(modelData.id)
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
                                    TogglePill { checked: Depth.showClock; onToggled: Depth.toggleClock() }
                                    TogglePill { checked: Depth.showDate; onToggled: Depth.toggleDate() }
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
                                        onStepped: (v) => { Depth.setClockScale(v); Depth.persist() }
                                    }
                                    Stepper {
                                        value: Depth.clockOpacity; step: 0.05; minVal: 0.1; maxVal: 1.0; suffix: ""
                                        onStepped: (v) => Depth.setClockOpacity(v)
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
                                            onClicked: { Depth.setModel(modelData); Config.setValue("depth.model", modelData) }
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
                                        onClicked: { Depth.resetClock(); Depth.persist() }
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
                                    width: parent.width; height: 34; slant: 7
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
                                        onClicked: Depth.setWallpaper(wItem.modelData, true)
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
                                Stepper { value: Config.spotlightMaxWidth; step: 40; minVal: 480; maxVal: 1200; suffix: " px"; onStepped: (v) => Config.setValue("spotlight.maxWidth", Math.round(v)) }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "Max Visible Rows"
                                desc: "Rows displayed before scrolling."
                                Stepper { value: Config.spotlightMaxVisibleRows; step: 1; minVal: 3; maxVal: 10; onStepped: (v) => Config.setValue("spotlight.maxVisibleRows", Math.round(v)) }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "Emoji Result Cap"
                                desc: "Maximum emojis shown per query (keeps scrolling instant)."
                                Stepper { value: Config.spotlightEmojiResultLimit; step: 20; minVal: 40; maxVal: 400; onStepped: (v) => Config.setValue("spotlight.emojiResultLimit", Math.round(v)) }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "Link Preview Circle Size"
                                desc: "Diameter of circular website icons in Clipboard mode."
                                Stepper { value: Config.spotlightLinkBadgeSize; step: 2; minVal: 20; maxVal: 44; suffix: " px"; onStepped: (v) => Config.setValue("spotlight.linkBadgeSize", Math.round(v)) }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "Clipboard History Limit"
                                desc: "Max non-favorite entries saved across reboots."
                                Stepper { value: Config.clipboardMaxEntries; step: 50; minVal: 100; maxVal: 2000; onStepped: (v) => Config.setValue("clipboard.maxEntries", Math.round(v)) }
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
                                Stepper { value: Config.notifWidth; step: 20; minVal: 300; maxVal: 580; suffix: " px"; onStepped: (v) => Config.setValue("notifications.width", Math.round(v)) }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "Toast Top Margin"
                                desc: "Distance below the top of the screen."
                                Stepper { value: Config.notifTopMargin; step: 4; minVal: 56; maxVal: 180; suffix: " px"; onStepped: (v) => Config.setValue("notifications.topMargin", Math.round(v)) }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "OSD Bottom Margin"
                                desc: "Distance above the bottom edge for volume/brightness OSD."
                                Stepper { value: Config.osdBottomMargin; step: 6; minVal: 20; maxVal: 180; suffix: " px"; onStepped: (v) => Config.setValue("osd.bottomMargin", Math.round(v)) }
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
                                Stepper { value: Config.statsIntervalMs; step: 500; minVal: 1000; maxVal: 10000; suffix: " ms"; onStepped: (v) => Config.setValue("stats.intervalMs", Math.round(v)) }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "Overlay Unload Hold"
                                desc: "Grace period before destroying closed Drawers GPU buffers."
                                Stepper { value: Config.overlayUnloadHoldMs; step: 40; minVal: 260; maxVal: 1200; suffix: " ms"; onStepped: (v) => Config.setValue("motion.overlayUnloadHoldMs", Math.round(v)) }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "Idle GC Sweep Delay"
                                desc: "Wait time after closing overlays before running V4 gc()."
                                Stepper { value: Config.idleGcDelayMs; step: 100; minVal: 400; maxVal: 3000; suffix: " ms"; onStepped: (v) => Config.setValue("motion.idleGcDelayMs", Math.round(v)) }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                            SettingRow {
                                title: "Reset Config Overrides"
                                desc: "Clears ~/.config/dotz/config.json back to built-in defaults."
                                ManiaButton {
                                    text: "RESET ALL"
                                    danger: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 102; slant: 6; shadowSize: 2
                                    onClicked: { Config.resetAll(); Notifs.pushTest("SETTINGS", "DEFAULTS RESTORED", "All config overrides cleared.", 1) }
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
