import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.theme
import qs.components
import qs.services

// Standalone SUPER+SHIFT+W animated Wallpaper Selector Overlay.
// Features:
//   - Sick spring OPEN and reverse CLOSE animations (held by shell.qml LazyLoader)
//   - Smart C11 Oklch tagging: ALL / DARK / LIGHT / WARM / COOL / DEPTH filters
//   - Per-wallpaper Smart Mood pairing (Ctrl+P / PAIR button; auto-switches theme!)
//   - 5 Oklch / Material You 3 tone extraction schemes (Ctrl+E / THEME IT)
PanelWindow {
    id: wpWin
    property bool shown: true
    screen: ShellState.overlayScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-wallpaper-picker"
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property var allWallpapers: []
    property var wallMeta: ({})          // { path: { kind, temp, depth, dom } }
    property string query: ""
    property bool useDepthOnApply: Depth.enabled
    property string filterMode: "all"    // "all" | "dark" | "light" | "warm" | "cool" | "depth"
    property int focusIdx: 0
    property string extractKind: "dark"
    property string extractScheme: "tonal"
    property bool entered: false
    readonly property bool isOpen: wpWin.shown && wpWin.entered

    readonly property string shellWallDir: Qt.resolvedUrl("../wallpapers/").toString().replace(/^file:\/\//, "")
    readonly property string userWallDir: (Quickshell.env("HOME") || "") + "/Wallpapers"

    readonly property var filtered: {
        const q = wpWin.query.trim().toLowerCase()
        const mode = wpWin.filterMode
        const meta = wpWin.wallMeta || ({})
        return wpWin.allWallpapers.filter(p => {
            if (q && baseName(p).toLowerCase().indexOf(q) === -1) return false
            if (mode === "all") return true
            const m = meta[p]
            if (!m) return mode === "all"
            if (mode === "dark" || mode === "light") return m.kind === mode
            if (mode === "warm" || mode === "cool") return m.temp === mode
            if (mode === "depth") return !!m.depth
            return true
        })
    }

    function baseName(p) {
        const s = String(p || "")
        const idx = s.lastIndexOf("/")
        return idx >= 0 ? s.substr(idx + 1) : s
    }

    function close() {
        ShellState.wallpaperPickerOpen = false
    }

    function encodeFilePath(p) {
        if (!p) return ""
        return "file://" + String(p).split("/").map(seg => encodeURIComponent(seg)).join("/")
    }

    function applyPath(p) {
        if (!p) return
        Depth.setWallpaper(p, wpWin.useDepthOnApply)
        const mood = ThemeEngine.moodForWallpaper(p)
        if (mood) {
            Config.setValue("theme.active", mood)
            if (ThemeEngine.enabled) ThemeEngine.applyNow(false)
            Notifs.notifySystem("WALLPAPER + MOOD", "APPLIED", baseName(p) + " → " + mood, 1)
        } else {
            Notifs.notifySystem("WALLPAPER", "APPLIED", baseName(p), 1)
        }
    }

    function pairFocused() {
        const list = wpWin.filtered
        if (list.length === 0) return
        const p = list[Math.max(0, Math.min(list.length - 1, wpWin.focusIdx))]
        const curTheme = Theme.requested || Config.activeTheme
        const existing = ThemeEngine.moodForWallpaper(p)
        if (existing === curTheme) {
            ThemeEngine.pairWallpaperMood(p, "")
            Notifs.notifySystem("SMART MOOD", "UNPAIRED", baseName(p), 1)
        } else {
            ThemeEngine.pairWallpaperMood(p, curTheme)
            Notifs.notifySystem("SMART MOOD", "PAIRED", baseName(p) + " ↔ " + curTheme, 1)
        }
    }

    function extractFocused() {
        const list = wpWin.filtered
        if (list.length === 0) return
        const p = list[Math.max(0, Math.min(list.length - 1, wpWin.focusIdx))]
        const nm = baseName(p).replace(/\.[^.]+$/, "").replace(/[_-]+/g, " ")
        ThemeEngine.extractFromWallpaper(p, wpWin.extractKind, nm || "Wallpaper Adaptive", wpWin.extractScheme)
        wpWin.close()
    }

    function pickRandom() {
        const list = wpWin.filtered
        if (list.length === 0) return
        const r = Math.floor(Math.random() * list.length)
        wpWin.focusIdx = r
        grid.positionViewAtIndex(r, GridView.Center)
        wpWin.applyPath(list[r])
    }

    onFilteredChanged: {
        if (wpWin.focusIdx >= wpWin.filtered.length) wpWin.focusIdx = Math.max(0, wpWin.filtered.length - 1)
    }

    Process {
        id: metaProc
        command: [ThemeEngine.binPath, "wall-meta", wpWin.shellWallDir, wpWin.userWallDir]
        onExited: (code) => {
            if (code === 127) console.warn("dotz: dotz-theme binary missing; wallpaper metadata unavailable")
        }
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse((this.text || "{}").trim())
                    if (obj && typeof obj === "object") wpWin.wallMeta = obj
                } catch (e) {}
            }
        }
    }

    Process {
        id: scanProc
        command: [
            "sh", "-c",
            "for d in \"$1\" \"$2\"; do " +
            "[ -d \"$d\" ] && find \"$d\" -maxdepth 2 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) ! -iname '*.fg.png' ! -iname '*_fg.png' ! -iname '*-fg.png'; " +
            "done | sort -u",
            "sh", wpWin.shellWallDir, wpWin.userWallDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = (this.text || "").split("\n").map(s => s.trim()).filter(s => s.length > 0)
                wpWin.allWallpapers = list
                ThemeEngine.pruneMissingMoods(list)
                const cur = Depth.wallpaperPath || ""
                const hit = list.indexOf(cur)
                if (hit >= 0) {
                    wpWin.focusIdx = hit
                    grid.positionViewAtIndex(hit, GridView.Center)
                }
            }
        }
    }

    Component.onCompleted: {
        scanProc.running = true
        metaProc.running = true
        enterAnim.restart()
        keyRoot.forceActiveFocus()
    }

    onShownChanged: {
        if (shown) {
            enterAnim.restart()
            keyRoot.forceActiveFocus()
        }
    }

    Timer {
        id: enterAnim
        interval: 16
        onTriggered: wpWin.entered = true
    }

    // Dimmed click-outside backdrop with crisp fade in & out
    Rectangle {
        anchors.fill: parent
        color: Theme.ink
        opacity: wpWin.isOpen ? 0.72 : 0.0
        Behavior on opacity { NumberAnimation { duration: wpWin.isOpen ? 200 : 190; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent; onClicked: wpWin.close() }
    }

    // Main stage with dramatic Sonic Mania spring open + reverse whip-close!
    Item {
        id: keyRoot
        anchors.centerIn: parent
        width: Math.min(parent.width - 72, 1120)
        height: Math.min(parent.height - 84, 680)
        focus: wpWin.shown
        scale: wpWin.isOpen ? 1.0 : 0.85
        opacity: wpWin.isOpen ? 1.0 : 0.0
        rotation: wpWin.isOpen ? 0.0 : (wpWin.shown ? -1.8 : 1.6)
        transform: Translate {
            y: wpWin.isOpen ? 0 : (wpWin.shown ? 48 : 34)
            Behavior on y { NumberAnimation { duration: wpWin.isOpen ? 280 : 210; easing.type: wpWin.isOpen ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.15 } }
        }
        Behavior on scale { NumberAnimation { duration: wpWin.isOpen ? 280 : 210; easing.type: wpWin.isOpen ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.15 } }
        Behavior on rotation { NumberAnimation { duration: wpWin.isOpen ? 260 : 200; easing.type: wpWin.isOpen ? Easing.OutCubic : Easing.InCubic } }
        Behavior on opacity { NumberAnimation { duration: wpWin.isOpen ? 180 : 190; easing.type: Easing.OutCubic } }

        Keys.onPressed: (ev) => {
            const cols = Math.max(1, grid.cols)
            if (ev.key === Qt.Key_Escape) {
                if (wpWin.query.length > 0) { searchIn.text = ""; wpWin.query = "" }
                else wpWin.close()
                ev.accepted = true
            } else if (ev.key === Qt.Key_Right) {
                if (wpWin.focusIdx + 1 < wpWin.filtered.length) wpWin.focusIdx++
                grid.positionViewAtIndex(wpWin.focusIdx, GridView.Contain)
                ev.accepted = true
            } else if (ev.key === Qt.Key_Left) {
                if (wpWin.focusIdx > 0) wpWin.focusIdx--
                grid.positionViewAtIndex(wpWin.focusIdx, GridView.Contain)
                ev.accepted = true
            } else if (ev.key === Qt.Key_Down) {
                if (wpWin.focusIdx + cols < wpWin.filtered.length) wpWin.focusIdx += cols
                grid.positionViewAtIndex(wpWin.focusIdx, GridView.Contain)
                ev.accepted = true
            } else if (ev.key === Qt.Key_Up) {
                if (wpWin.focusIdx - cols >= 0) wpWin.focusIdx -= cols
                grid.positionViewAtIndex(wpWin.focusIdx, GridView.Contain)
                ev.accepted = true
            } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                if (wpWin.filtered.length > 0) wpWin.applyPath(wpWin.filtered[wpWin.focusIdx])
                wpWin.close()
                ev.accepted = true
            } else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_E) {
                wpWin.extractFocused()
                ev.accepted = true
            } else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_P) {
                wpWin.pairFocused()
                ev.accepted = true
            } else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_R) {
                wpWin.pickRandom()
                ev.accepted = true
            }
        }

        MouseArea { anchors.fill: parent }

        PanelFrame {
            anchors.fill: parent
            showRings: true
            animActive: wpWin.visible
            padding: 18
            borderWidth: 3
            showShadow: true

            Column {
                anchors.fill: parent
                spacing: 10

                // Row 1: Title + search + action buttons
                Item {
                    width: parent.width
                    height: 36
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        CutoutText {
                            text: "WALLPAPERS"
                            color: Theme.gold; outlineColor: Theme.ink; shadowColor: Theme.ink
                            outlineWidth: 2.5; shadowX: 2; shadowY: 2.5; shadowSteps: 2
                            font.family: Theme.titleFamily; font.pixelSize: 28
                        }
                        Slant {
                            anchors.verticalCenter: parent.verticalCenter
                            width: cntTxt.implicitWidth + 16; height: 22; slant: 5
                            fill: Theme.blue; borderColor: Theme.gold; borderWidth: 1.5; shadowVisible: false
                            Text {
                                id: cntTxt; anchors.centerIn: parent
                                text: wpWin.filtered.length + " SHOWN"
                                color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Rectangle {
                            width: 196; height: 26; color: Theme.surfaceDeep
                            border.color: searchIn.activeFocus ? Theme.gold : Theme.gridLine; border.width: 1.5
                            TextInput {
                                id: searchIn
                                anchors.fill: parent; anchors.leftMargin: 9; anchors.rightMargin: 9
                                verticalAlignment: Text.AlignVCenter; color: Theme.white
                                font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                onTextChanged: wpWin.query = text
                                Text {
                                    visible: searchIn.text.length === 0; anchors.verticalCenter: parent.verticalCenter
                                    text: "Filter wallpapers..."
                                    color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                }
                            }
                        }
                        ManiaButton {
                            text: wpWin.useDepthOnApply ? "DEPTH ON" : "DEPTH OFF"
                            popOut: false; accent: wpWin.useDepthOnApply; quiet: !wpWin.useDepthOnApply
                            fontSize: 9; barHeight: 25; minWidth: 74; slant: 5; shadowSize: 1
                            onClicked: wpWin.useDepthOnApply = !wpWin.useDepthOnApply
                        }
                        ManiaButton {
                            text: "PAIR"
                            popOut: false; quiet: true; fontSize: 9; barHeight: 25; minWidth: 56; slant: 5; shadowSize: 1
                            onClicked: wpWin.pairFocused()
                        }
                        ManiaButton {
                            text: "RANDOM"
                            popOut: false; quiet: true; fontSize: 9; barHeight: 25; minWidth: 68; slant: 5; shadowSize: 1
                            onClicked: wpWin.pickRandom()
                        }
                        ManiaButton {
                            text: "THEME IT"
                            popOut: false; accent: true; fontSize: 9; barHeight: 25; minWidth: 80; slant: 5; shadowSize: 2
                            onClicked: wpWin.extractFocused()
                        }
                    }
                }

                // Row 2: Smart color/depth filters (left) + 5 Oklch tone schemes (right)
                Item {
                    width: parent.width
                    height: 26
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        Repeater {
                            model: ["all", "dark", "light", "warm", "cool", "depth"]
                            ManiaButton {
                                required property string modelData
                                text: modelData.toUpperCase()
                                popOut: false
                                accent: wpWin.filterMode === modelData
                                quiet: wpWin.filterMode !== modelData
                                fontSize: 9; barHeight: 22; minWidth: 50; slant: 4; shadowSize: 1
                                onClicked: wpWin.filterMode = modelData
                            }
                        }
                    }
                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        ManiaButton {
                            text: wpWin.extractKind.toUpperCase()
                            popOut: false; quiet: true; fontSize: 9; barHeight: 22; minWidth: 48; slant: 4; shadowSize: 1
                            onClicked: wpWin.extractKind = (wpWin.extractKind === "dark" ? "light" : "dark")
                        }
                        Repeater {
                            model: [
                                { id: "tonal",      l: "M3" },
                                { id: "vibrant",    l: "VIB" },
                                { id: "pastel",     l: "PAS" },
                                { id: "monochrome", l: "MONO" },
                                { id: "fidelity",   l: "FID" }
                            ]
                            ManiaButton {
                                required property var modelData
                                text: modelData.l
                                popOut: false
                                accent: wpWin.extractScheme === modelData.id
                                quiet: wpWin.extractScheme !== modelData.id
                                fontSize: 9; barHeight: 22; minWidth: 42; slant: 4; shadowSize: 1
                                onClicked: wpWin.extractScheme = modelData.id
                            }
                        }
                    }
                }

                // Live thumbnail grid
                GridView {
                    id: grid
                    width: parent.width
                    height: parent.height - 102
                    clip: true
                    readonly property int cols: width >= 880 ? 3 : 2
                    cellWidth: Math.floor(width / cols)
                    cellHeight: Math.round(cellWidth * 0.58)
                    model: wpWin.filtered
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Item {
                        id: cell
                        required property string modelData
                        required property int index
                        readonly property bool isCurrent: modelData === Depth.wallpaperPath
                        readonly property bool isFocused: index === wpWin.focusIdx
                        readonly property var meta: (wpWin.wallMeta && wpWin.wallMeta[modelData]) ? wpWin.wallMeta[modelData] : null
                        readonly property string pairedMood: ThemeEngine.moodForWallpaper(modelData)
                        width: grid.cellWidth
                        height: grid.cellHeight

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 7
                            color: Theme.surfaceDeep
                            border.color: cell.isFocused ? Theme.gold : (cell.isCurrent ? Theme.cyan : Theme.ink)
                            border.width: cell.isFocused ? 3 : 2
                            scale: cell.isFocused ? 1.03 : (cm.containsMouse ? 1.015 : 1.0)
                            Behavior on scale { SpringAnimation { spring: 6.0; damping: 0.4 } }

                            Rectangle {
                                visible: cell.isFocused
                                z: -1; x: 5; y: 5
                                width: parent.width; height: parent.height
                                color: Theme.crimson
                            }

                            Image {
                                anchors.fill: parent; anchors.margins: 2
                                source: wpWin.encodeFilePath(cell.modelData)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true; cache: false
                                sourceSize.width: 480; sourceSize.height: 270
                            }

                            // Top-left status badges (DEPTH + PAIRED)
                            Row {
                                anchors.top: parent.top; anchors.left: parent.left; anchors.margins: 7
                                spacing: 4
                                Rectangle {
                                    visible: !!(cell.meta && cell.meta.depth)
                                    width: dTxt.implicitWidth + 10; height: 18
                                    color: Theme.blue; border.color: Theme.ink; border.width: 1
                                    Text { id: dTxt; anchors.centerIn: parent; text: "DEPTH"; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 8; font.bold: true }
                                }
                                Rectangle {
                                    visible: cell.pairedMood.length > 0
                                    width: pTxt.implicitWidth + 10; height: 18
                                    color: Theme.gold; border.color: Theme.ink; border.width: 1
                                    Text { id: pTxt; anchors.centerIn: parent; text: "↔ " + cell.pairedMood.toUpperCase(); color: Theme.ink; font.family: Theme.uiMonoFamily; font.pixelSize: 8; font.bold: true }
                                }
                            }

                            // Top-right dominant dot + ACTIVE
                            Row {
                                anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 7
                                spacing: 4
                                Rectangle {
                                    visible: !!(cell.meta && cell.meta.dom)
                                    width: 14; height: 14; radius: 7; anchors.verticalCenter: parent.verticalCenter
                                    color: (cell.meta && cell.meta.dom) ? cell.meta.dom : Theme.blue
                                    border.color: "#FFFFFF"; border.width: 1.5
                                }
                                Rectangle {
                                    visible: cell.isCurrent
                                    width: actTxt.implicitWidth + 10; height: 18
                                    color: Theme.cyan; border.color: Theme.ink; border.width: 1
                                    Text { id: actTxt; anchors.centerIn: parent; text: "ACTIVE"; color: Theme.ink; font.family: Theme.uiMonoFamily; font.pixelSize: 8; font.bold: true }
                                }
                            }

                            // Bottom caption scrim
                            Rectangle {
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 2
                                height: 28
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 1.0; color: Qt.rgba(0.03, 0.04, 0.09, 0.90) }
                                }
                                Text {
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                    anchors.margins: 7; anchors.bottomMargin: 4; elide: Text.ElideMiddle
                                    text: wpWin.baseName(cell.modelData)
                                    color: cell.isFocused ? Theme.gold : Theme.white
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: cell.isFocused
                                }
                            }

                            MouseArea {
                                id: cm
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onEntered: wpWin.focusIdx = cell.index
                                onClicked: {
                                    wpWin.focusIdx = cell.index
                                    wpWin.applyPath(cell.modelData)
                                    wpWin.close()
                                }
                            }
                        }
                    }
                }

                Text {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                    text: "ARROWS NAVIGATE  •  ENTER APPLY  •  CTRL+P PAIR MOOD  •  CTRL+E EXTRACT OKLCH  •  CTRL+R RANDOM  •  ESC CLOSE"
                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }
            }
        }
    }
}
