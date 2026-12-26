import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.components
import qs.services

// Standalone SUPER+SHIFT+T animated Theme Selector Overlay.
// Zero memory when closed (LazyLoader in shell.qml). Features:
//   - Live miniature desktop preview cards for every discovered theme
//   - Dark / Light / All filters + instant live search + Random
//   - Full keyboard UX (Arrows, Enter apply OS-wide, Ctrl+R random, Esc close)
//   - Authentic Sonic Mania zone-warp ribbon sweep on theme switch!
PanelWindow {
    id: thWin
    screen: ShellState.overlayScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusiveZone: 0

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-theme-picker"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property string query: ""
    property string filterKind: "all"   // "all" | "dark" | "light"
    property int focusIdx: 0
    property bool entered: false

    readonly property string activeId: Config.activeTheme === "" ? "mania" : Config.activeTheme

    readonly property var filtered: {
        const q = thWin.query.trim().toLowerCase()
        return (Theme.catalog || []).filter(t => {
            if (thWin.filterKind !== "all" && t.kind !== thWin.filterKind) return false
            if (!q) return true
            return String(t.name || "").toLowerCase().includes(q)
                || String(t.id || "").toLowerCase().includes(q)
                || String(t.desc || "").toLowerCase().includes(q)
        })
    }

    function close() {
        ShellState.themePickerOpen = false
    }

    function applyTheme(id) {
        if (!id) return
        Config.setValue("theme.active", id)
        if (ThemeEngine.enabled) ThemeEngine.applyNow(false)
    }

    function pickRandom() {
        const list = thWin.filtered
        if (list.length === 0) return
        const pool = list.filter(t => t.id !== thWin.activeId)
        const src = pool.length > 0 ? pool : list
        const pick = src[Math.floor(Math.random() * src.length)]
        const idx = list.indexOf(pick)
        if (idx >= 0) {
            thWin.focusIdx = idx
            grid.positionViewAtIndex(idx, GridView.Center)
        }
        thWin.applyTheme(pick.id)
    }

    onFilteredChanged: {
        if (thWin.focusIdx >= thWin.filtered.length) thWin.focusIdx = Math.max(0, thWin.filtered.length - 1)
    }

    Component.onCompleted: {
        Theme.refreshCatalog()
        const curIdx = thWin.filtered.findIndex(t => t.id === thWin.activeId)
        if (curIdx >= 0) {
            thWin.focusIdx = curIdx
            grid.positionViewAtIndex(curIdx, GridView.Center)
        }
        enterAnim.restart()
        keyRoot.forceActiveFocus()
    }

    Timer {
        id: enterAnim
        interval: 16
        onTriggered: thWin.entered = true
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.ink
        opacity: thWin.entered ? 0.68 : 0.0
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        MouseArea {
            anchors.fill: parent
            onClicked: thWin.close()
        }
    }

    Item {
        id: keyRoot
        anchors.centerIn: parent
        width: Math.min(parent.width - 80, 1080)
        height: Math.min(parent.height - 96, 650)
        focus: true
        scale: thWin.entered ? 1.0 : 0.90
        opacity: thWin.entered ? 1.0 : 0.0
        transform: Translate {
            y: thWin.entered ? 0 : 28
            Behavior on y { SpringAnimation { spring: 5.5; damping: 0.42 } }
        }
        Behavior on scale { SpringAnimation { spring: 5.5; damping: 0.42 } }
        Behavior on opacity { NumberAnimation { duration: 160 } }

        Keys.onPressed: (ev) => {
            const cols = Math.max(1, grid.cols)
            if (ev.key === Qt.Key_Escape) {
                if (thWin.query.length > 0) { searchIn.text = ""; thWin.query = "" }
                else thWin.close()
                ev.accepted = true
            } else if (ev.key === Qt.Key_Right) {
                if (thWin.focusIdx + 1 < thWin.filtered.length) thWin.focusIdx++
                grid.positionViewAtIndex(thWin.focusIdx, GridView.Contain)
                ev.accepted = true
            } else if (ev.key === Qt.Key_Left) {
                if (thWin.focusIdx > 0) thWin.focusIdx--
                grid.positionViewAtIndex(thWin.focusIdx, GridView.Contain)
                ev.accepted = true
            } else if (ev.key === Qt.Key_Down) {
                if (thWin.focusIdx + cols < thWin.filtered.length) thWin.focusIdx += cols
                grid.positionViewAtIndex(thWin.focusIdx, GridView.Contain)
                ev.accepted = true
            } else if (ev.key === Qt.Key_Up) {
                if (thWin.focusIdx - cols >= 0) thWin.focusIdx -= cols
                grid.positionViewAtIndex(thWin.focusIdx, GridView.Contain)
                ev.accepted = true
            } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                if (thWin.filtered.length > 0) thWin.applyTheme(thWin.filtered[thWin.focusIdx].id)
                thWin.close()
                ev.accepted = true
            } else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_R) {
                thWin.pickRandom()
                ev.accepted = true
            }
        }

        MouseArea { anchors.fill: parent }

        PanelFrame {
            anchors.fill: parent
            showRings: true
            animActive: thWin.visible
            padding: 18
            borderWidth: 3
            showShadow: true
            clip: true

            // Zone-warp ribbon sweep on live theme change!
            Item {
                anchors.fill: parent
                z: 99
                clip: true
                visible: sweepAnim.running
                property real prog: 0
                id: sweep
                Connections {
                    target: Theme
                    function onTransitionTokenChanged() {
                        if (thWin.visible && !Config.reducedMotion) sweepAnim.restart()
                    }
                }
                NumberAnimation { id: sweepAnim; target: sweep; property: "prog"; from: 0; to: 1; duration: 480; easing.type: Easing.OutExpo }
                Item {
                    readonly property real bandW: 240
                    x: -bandW - 140 + (sweep.width + bandW + 300) * sweep.prog
                    y: -60; width: bandW; height: sweep.height + 120; rotation: 16
                    opacity: Math.sin(sweep.prog * Math.PI) * 0.45
                    Rectangle { x: 0; width: 42; height: parent.height; color: Theme.blue }
                    Rectangle { x: 50; width: 64; height: parent.height; color: Theme.gold }
                    Rectangle { x: 122; width: 38; height: parent.height; color: Theme.cyan }
                    Rectangle { x: 168; width: 28; height: parent.height; color: Theme.red }
                }
            }

            Column {
                anchors.fill: parent
                spacing: 12

                // Top header bar
                Item {
                    width: parent.width
                    height: 38
                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        CutoutText {
                            text: "THEMES"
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
                            width: syncTxt.implicitWidth + 16; height: 22; slant: 5
                            fill: ThemeEngine.enabled ? Theme.green : Theme.tagFill
                            borderColor: ThemeEngine.enabled ? Theme.gold : Theme.gridLine
                            borderWidth: 1.5; shadowVisible: false
                            Text {
                                id: syncTxt; anchors.centerIn: parent
                                text: ThemeEngine.enabled ? "OS SYNC ON" : "SHELL ONLY"
                                color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Rectangle {
                            width: 210; height: 28
                            color: Theme.surfaceDeep
                            border.color: searchIn.activeFocus ? Theme.gold : Theme.gridLine
                            border.width: 1.5
                            TextInput {
                                id: searchIn
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                verticalAlignment: Text.AlignVCenter
                                color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                onTextChanged: thWin.query = text
                                Text {
                                    visible: searchIn.text.length === 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Filter themes..."
                                    color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                }
                            }
                        }
                        Repeater {
                            model: ["all", "dark", "light"]
                            ManiaButton {
                                required property string modelData
                                text: modelData.toUpperCase()
                                popOut: false
                                accent: thWin.filterKind === modelData
                                quiet: thWin.filterKind !== modelData
                                fontSize: 10; barHeight: 26; minWidth: 56; slant: 5; shadowSize: 1
                                onClicked: thWin.filterKind = modelData
                            }
                        }
                        ManiaButton {
                            text: "RANDOM"
                            popOut: false; quiet: true; fontSize: 10; barHeight: 26; minWidth: 74; slant: 5; shadowSize: 1
                            onClicked: thWin.pickRandom()
                        }
                    }
                }

                // Miniature live UI card grid
                GridView {
                    id: grid
                    width: parent.width
                    height: parent.height - 76
                    clip: true
                    readonly property int cols: width >= 860 ? 4 : 3
                    cellWidth: Math.floor(width / cols)
                    cellHeight: 148
                    model: thWin.filtered
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Item {
                        id: card
                        required property var modelData
                        required property int index
                        readonly property bool isCurrent: modelData.id === thWin.activeId
                        readonly property bool isFocused: index === thWin.focusIdx
                        width: grid.cellWidth
                        height: grid.cellHeight

                        // Theme.catalog compact keys: c=canvas, s=surfaceDark, b=blue, g=gold, a=red, y=cyan, t=text
                        function col(k, fb) {
                            const m = {
                                canvas: modelData.c,
                                surfaceDark: modelData.s,
                                surfaceDeep: Qt.darker(modelData.s || "#111730", 1.28),
                                gridLine: Qt.lighter(modelData.s || "#111730", 1.35),
                                blue: modelData.b,
                                gold: modelData.g,
                                red: modelData.a,
                                cyan: modelData.y,
                                green: modelData.y,
                                text: modelData.t,
                                ink: Qt.darker(modelData.s || "#070A16", 1.8)
                            }
                            return m[k] ? m[k] : fb
                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 7
                            color: card.col("canvas", "#161D3A")
                            border.color: card.isFocused ? Theme.gold : (card.isCurrent ? Theme.cyan : card.col("ink", "#070A16"))
                            border.width: card.isFocused ? 3 : 2
                            scale: card.isFocused ? 1.035 : (tm.containsMouse ? 1.015 : 1.0)
                            Behavior on scale { SpringAnimation { spring: 6.0; damping: 0.4 } }

                            Rectangle {
                                visible: card.isFocused
                                z: -1; x: 4; y: 4
                                width: parent.width; height: parent.height
                                color: Theme.crimson
                            }

                            // Mini desktop chrome preview
                            Column {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 7

                                // Mini window header + dots
                                Rectangle {
                                    width: parent.width; height: 22
                                    color: card.col("surfaceDark", "#111730")
                                    border.color: card.col("gridLine", "#283766"); border.width: 1
                                    Row {
                                        anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 4
                                        Rectangle { width: 6; height: 6; radius: 3; color: card.col("red", "#D93E32") }
                                        Rectangle { width: 6; height: 6; radius: 3; color: card.col("gold", "#EBC846") }
                                        Rectangle { width: 6; height: 6; radius: 3; color: card.col("green", "#28AD5C") }
                                    }
                                    Rectangle {
                                        visible: card.isCurrent
                                        anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                                        width: 44; height: 14; color: card.col("cyan", "#48CBF2")
                                        Text { anchors.centerIn: parent; text: "ACTIVE"; color: "#0B0D14"; font.family: Theme.uiMonoFamily; font.pixelSize: 8; font.bold: true }
                                    }
                                }

                                // Mini workspace blocks
                                Row {
                                    width: parent.width; height: 34; spacing: 5
                                    Rectangle {
                                        width: parent.width * 0.36; height: parent.height
                                        color: card.col("surfaceDeep", "#0C1124")
                                        border.color: card.col("blue", "#2149C9"); border.width: 1
                                        Rectangle { anchors.centerIn: parent; width: parent.width - 10; height: 8; color: card.col("blue", "#2149C9") }
                                    }
                                    Rectangle {
                                        width: parent.width * 0.64 - 5; height: parent.height
                                        color: card.col("surfaceDark", "#111730")
                                        border.color: card.col("gridLine", "#283766"); border.width: 1
                                        Column {
                                            anchors.centerIn: parent; width: parent.width - 12; spacing: 4
                                            Rectangle { width: parent.width * 0.8; height: 5; color: card.col("text", "#E8EEF8") }
                                            Rectangle { width: parent.width * 0.55; height: 5; color: card.col("gold", "#EBC846") }
                                        }
                                    }
                                }

                                // 5-color signature swatch strip
                                Row {
                                    width: parent.width; height: 12; spacing: 3
                                    Repeater {
                                        model: ["blue", "gold", "cyan", "green", "red"]
                                        Rectangle {
                                            required property string modelData
                                            width: (parent.width - 12) / 5; height: parent.height
                                            color: card.col(modelData, "#2149C9")
                                            border.color: Qt.alpha("#000000", 0.35); border.width: 1
                                        }
                                    }
                                }

                                // Theme name + dark/light tag
                                Item {
                                    width: parent.width; height: 18
                                    Text {
                                        anchors.left: parent.left; anchors.right: kindTag.left; anchors.rightMargin: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        elide: Text.ElideRight
                                        text: String(card.modelData.name || card.modelData.id).toUpperCase()
                                        color: card.col("text", "#E8EEF8")
                                        font.family: Theme.uiMonoFamily
                                        font.pixelSize: 10; font.bold: true
                                    }
                                    Text {
                                        id: kindTag
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        text: String(card.modelData.kind || "dark").toUpperCase()
                                        color: card.col("gold", "#EBC846")
                                        font.family: Theme.uiMonoFamily
                                        font.pixelSize: 8; font.bold: true
                                    }
                                }
                            }

                            MouseArea {
                                id: tm
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: thWin.focusIdx = card.index
                                onClicked: {
                                    thWin.focusIdx = card.index
                                    thWin.applyTheme(card.modelData.id)
                                }
                            }
                        }
                    }
                }

                // Bottom shortcut bar
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: "ARROWS NAVIGATE  •  ENTER APPLY & CLOSE  •  CLICK LIVE PREVIEW  •  CTRL+R RANDOM  •  ESC CLOSE"
                    color: Theme.textSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 10
                }
            }
        }
    }
}
