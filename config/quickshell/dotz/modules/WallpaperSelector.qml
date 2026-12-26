import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.theme
import qs.components
import qs.services

// Standalone SUPER+SHIFT+W animated Wallpaper Selector Overlay.
// Zero memory when closed (LazyLoader in shell.qml). Features:
//   - Crisp live thumbnail grid with spring focus zoom & active badge
//   - Full keyboard UX (Arrows/HJKL, Enter apply, E extract theme, R random, Esc close)
//   - Instant wallpaper apply synced with Depth + awww
//   - One-click native C11 Wallpaper -> OS Theme extraction (Dark or Light!)
PanelWindow {
    id: wpWin
    screen: ShellState.overlayScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusiveZone: 0

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-wallpaper-picker"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property var allWallpapers: []
    property string query: ""
    property int focusIdx: 0
    property string extractKind: "dark"
    property bool entered: false

    readonly property string shellWallDir: Qt.resolvedUrl("../wallpapers/").toString().replace(/^file:\/\//, "")
    readonly property string userWallDir: (Quickshell.env("HOME") || "") + "/Wallpapers"

    readonly property var filtered: {
        const q = wpWin.query.trim().toLowerCase()
        if (!q) return wpWin.allWallpapers
        return wpWin.allWallpapers.filter(p => baseName(p).toLowerCase().indexOf(q) !== -1)
    }

    function baseName(p) {
        const s = String(p || "")
        const idx = s.lastIndexOf("/")
        return idx >= 0 ? s.substr(idx + 1) : s
    }

    function close() {
        ShellState.wallpaperPickerOpen = false
    }

    function applyPath(p) {
        if (!p) return
        Depth.setWallpaper(p)
        Quickshell.execDetached(["sh", "-c", "command -v awww >/dev/null && awww img \"$1\" --transition-type grow --transition-pos center --transition-fps 60 --transition-duration 0.7", "sh", p])
        Notifs.pushTest("WALLPAPER", "APPLIED", baseName(p), 1)
    }

    function extractFocused() {
        const list = wpWin.filtered
        if (list.length === 0) return
        const p = list[Math.max(0, Math.min(list.length - 1, wpWin.focusIdx))]
        const nm = baseName(p).replace(/\.[^.]+$/, "").replace(/[_-]+/g, " ")
        ThemeEngine.extractFromWallpaper(p, wpWin.extractKind, nm || "Wallpaper Adaptive")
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
        enterAnim.restart()
        keyRoot.forceActiveFocus()
    }

    Timer {
        id: enterAnim
        interval: 16
        onTriggered: wpWin.entered = true
    }

    // Dimmed click-outside backdrop
    Rectangle {
        anchors.fill: parent
        color: Theme.ink
        opacity: wpWin.entered ? 0.68 : 0.0
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        MouseArea {
            anchors.fill: parent
            onClicked: wpWin.close()
        }
    }

    Item {
        id: keyRoot
        anchors.centerIn: parent
        width: Math.min(parent.width - 80, 1080)
        height: Math.min(parent.height - 96, 650)
        focus: true
        scale: wpWin.entered ? 1.0 : 0.90
        opacity: wpWin.entered ? 1.0 : 0.0
        transform: Translate {
            y: wpWin.entered ? 0 : 28
            Behavior on y { SpringAnimation { spring: 5.5; damping: 0.42 } }
        }
        Behavior on scale { SpringAnimation { spring: 5.5; damping: 0.42 } }
        Behavior on opacity { NumberAnimation { duration: 160 } }

        Keys.onPressed: (ev) => {
            const cols = Math.max(1, Math.floor(grid.width / grid.cellWidth))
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
            } else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_R) {
                wpWin.pickRandom()
                ev.accepted = true
            }
        }

        // Prevent clicks inside panel from closing backdrop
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
                spacing: 12

                // Header
                Item {
                    width: parent.width
                    height: 38
                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12
                        CutoutText {
                            text: "WALLPAPERS"
                            color: Theme.gold
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 2.5
                            shadowX: 2; shadowY: 2.5; shadowSteps: 2
                            font.family: Theme.titleFamily
                            font.pixelSize: 28
                        }
                        Slant {
                            anchors.verticalCenter: parent.verticalCenter
                            width: cntTxt.implicitWidth + 16; height: 22; slant: 5
                            fill: Theme.blue; borderColor: Theme.gold; borderWidth: 1.5; shadowVisible: false
                            Text {
                                id: cntTxt; anchors.centerIn: parent
                                text: wpWin.filtered.length + " FOUND"
                                color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Rectangle {
                            width: 220; height: 28
                            color: Theme.surfaceDeep
                            border.color: searchIn.activeFocus ? Theme.gold : Theme.gridLine
                            border.width: 1.5
                            TextInput {
                                id: searchIn
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                verticalAlignment: Text.AlignVCenter
                                color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                onTextChanged: wpWin.query = text
                                Text {
                                    visible: searchIn.text.length === 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Filter wallpapers..."
                                    color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                }
                            }
                        }
                        ManiaButton {
                            text: wpWin.extractKind.toUpperCase()
                            popOut: false; quiet: true; fontSize: 10; barHeight: 26; minWidth: 62; slant: 5; shadowSize: 1
                            onClicked: wpWin.extractKind = (wpWin.extractKind === "dark" ? "light" : "dark")
                        }
                        ManiaButton {
                            text: "THEME IT"
                            popOut: false; accent: true; fontSize: 10; barHeight: 26; minWidth: 86; slant: 5; shadowSize: 2
                            onClicked: wpWin.extractFocused()
                        }
                        ManiaButton {
                            text: "RANDOM"
                            popOut: false; quiet: true; fontSize: 10; barHeight: 26; minWidth: 74; slant: 5; shadowSize: 1
                            onClicked: wpWin.pickRandom()
                        }
                    }
                }

                // Responsive live thumbnail grid
                GridView {
                    id: grid
                    width: parent.width
                    height: parent.height - 76
                    clip: true
                    readonly property int cols: width >= 880 ? 3 : 2
                    cellWidth: Math.floor(width / cols)
                    cellHeight: Math.round(cellWidth * 0.59)
                    model: wpWin.filtered
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Item {
                        id: cell
                        required property string modelData
                        required property int index
                        readonly property bool isCurrent: modelData === Depth.wallpaperPath
                        readonly property bool isFocused: index === wpWin.focusIdx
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

                            // Hard Mania offset shadow on focused card
                            Rectangle {
                                visible: cell.isFocused
                                z: -1
                                x: 5; y: 5
                                width: parent.width; height: parent.height
                                color: Theme.crimson
                            }

                            Image {
                                anchors.fill: parent
                                anchors.margins: 2
                                source: "file://" + cell.modelData
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: true
                                sourceSize.width: 480
                                sourceSize.height: 270
                            }

                            // Active badge
                            Rectangle {
                                visible: cell.isCurrent
                                anchors.top: parent.top; anchors.right: parent.right
                                anchors.margins: 8
                                width: actTxt.implicitWidth + 12; height: 20
                                color: Theme.cyan; border.color: Theme.ink; border.width: 1.5
                                Text {
                                    id: actTxt; anchors.centerIn: parent
                                    text: "ACTIVE"
                                    color: Theme.ink; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                                }
                            }

                            // Bottom caption scrim
                            Rectangle {
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                anchors.margins: 2
                                height: 28
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 1.0; color: Qt.rgba(0.03, 0.04, 0.09, 0.90) }
                                }
                                Text {
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                    anchors.margins: 7; anchors.bottomMargin: 4
                                    elide: Text.ElideMiddle
                                    text: wpWin.baseName(cell.modelData)
                                    color: cell.isFocused ? Theme.gold : Theme.white
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 10; font.bold: cell.isFocused
                                }
                            }

                            MouseArea {
                                id: cm
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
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

                // Bottom shortcut hints
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: "ARROWS NAVIGATE  •  ENTER APPLY  •  CTRL+E EXTRACT THEME  •  CTRL+R RANDOM  •  ESC CLOSE"
                    color: Theme.textSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 10
                }
            }
        }
    }
}
