import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.services
import "components"

// Pure Skin Renderer for `SpotlightEngine` in Minecraft Classic style!
// Zero duplicated launcher logic: ALL 7 modes come straight from SpotlightEngine:
//   Apps  |  Emoji (1,934+)  |  Kaomoji (1,582+)  |  Clipboard  |  Vault  |  Calc  |  Commands
PanelWindow {
    id: win
    screen: ShellState.overlayScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-mc-launcher"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property string query: ""
    property string mode: "apps"
    property string headerLabel: "START MENU"
    property var results: []
    property int selIdx: 0
    property bool showTip: !!PluginManager.getSetting(PluginManager.activeUiId, "showTooltips", true)

    // Vault password modal state (set / unlock / removelock)
    property bool pwOpen: false
    property string pwKind: "unlock"
    property int pwTargetId: -1
    property string pwError: ""

    readonly property bool isGridMode: mode === "apps" || mode === "emoji"
    readonly property int gridCols: mode === "emoji" ? 10 : 9
    readonly property bool isClipMode: mode === "clipboard" || mode === "fav"

    function rebuild() {
        const res = SpotlightEngine.query(win.query)
        win.mode = res.mode
        win.headerLabel = res.headerLabel
        win.results = res.results
        if (win.selIdx >= win.results.length) win.selIdx = 0
    }

    function applyPrefix(pref) {
        const p = String(pref || "")
        searchInput.text = p
        searchInput.cursorPosition = p.length
        win.query = p
        win.selIdx = 0
        win.rebuild()
        if (p.indexOf("clip") === 0 || p.indexOf("fav") === 0) {
            Clipboard.refreshMissingPreviews()
        }
        searchInput.forceActiveFocus()
    }

    function activateAt(idx) {
        if (idx < 0 || idx >= win.results.length) return
        const item = win.results[idx]
        SpotlightEngine.activate(item, (id) => {
            win.pwKind = "unlock"
            win.pwTargetId = id
            win.pwError = ""
            pwInput.text = ""
            win.pwOpen = true
            pwFocusTimer.restart()
        })
    }

    function openPw(kind, id) {
        win.pwKind = kind
        win.pwTargetId = id
        win.pwError = ""
        pwInput.text = ""
        win.pwOpen = true
        pwFocusTimer.restart()
    }

    function submitPw() {
        const pw = pwInput.text
        if (!pw) { win.pwError = "Enter password!"; return }
        if (win.pwKind === "set") {
            Clipboard.lockWithPassword(win.pwTargetId, pw)
            Notifs.pushTest("VAULT", "ITEM LOCKED", "Saved behind your password.", 1)
            win.pwOpen = false
            searchInput.forceActiveFocus()
        } else if (win.pwKind === "unlock") {
            if (Clipboard.unlockForSession(win.pwTargetId, pw)) {
                win.pwOpen = false
                win.rebuild()
                searchInput.forceActiveFocus()
            } else {
                win.pwError = "Wrong password!"
                pwInput.text = ""
            }
        } else if (win.pwKind === "removelock") {
            if (Clipboard.removeLock(win.pwTargetId, pw)) {
                Notifs.pushTest("VAULT", "LOCK REMOVED", "Password protection removed.", 1)
                win.pwOpen = false
                win.rebuild()
                searchInput.forceActiveFocus()
            } else {
                win.pwError = "Wrong password!"
                pwInput.text = ""
            }
        }
    }

    function modeHint() {
        const ms = SpotlightEngine.modes
        for (let i = 0; i < ms.length; i++) {
            if (ms[i].id === win.mode) return ms[i].hint
        }
        return "Search..."
    }

    function selectedLabel() {
        if (win.results.length === 0 || win.selIdx >= win.results.length) return ""
        const it = win.results[win.selIdx]
        if (!it) return ""
        if (it.kind === "clip") return it.locked && !it.unlocked ? "[Locked Vault Item]" : String(it.text || "").replace(/\s+/g, " ").trim().slice(0, 44)
        if (it.kind === "emoji") return it.emoji + "  " + String(it.name || "")
        if (it.kind === "kaomoji") return it.kaomoji
        return String(it.name || "")
    }

    function selectedSub() {
        if (win.results.length === 0 || win.selIdx >= win.results.length) return ""
        const it = win.results[win.selIdx]
        if (!it) return ""
        if (it.kind === "clip") return it.locked && !it.unlocked ? "Click or Enter to unlock" : "Click or Enter to copy"
        if (it.kind === "app") return "Click or Enter to launch"
        if (it.kind === "cmd") return String(it.sub || "Run command")
        if (it.kind === "calc") return "Enter to copy result"
        return "Click or Enter to copy"
    }

    function cycleMode(dir) {
        const ms = SpotlightEngine.modes
        let cur = 0
        for (let i = 0; i < ms.length; i++) {
            if (ms[i].id === win.mode) { cur = i; break }
        }
        const next = (cur + dir + ms.length) % ms.length
        win.applyPrefix(ms[next].prefix)
    }

    Timer { id: pwFocusTimer; interval: 25; onTriggered: pwInput.forceActiveFocus() }
    Timer { id: emojiDebounce; interval: 55; onTriggered: { win.selIdx = 0; win.rebuild() } }

    onQueryChanged: {
        if (win.query.startsWith(":") || win.query.toLowerCase().startsWith("kao")) emojiDebounce.restart()
        else { win.selIdx = 0; win.rebuild() }
    }

    Connections {
        target: SpotlightEngine
        function onDataVersionChanged() { win.rebuild() }
    }
    Connections {
        target: Clipboard.model
        function onCountChanged() { if (win.isClipMode) win.rebuild() }
        function onDataChanged() { if (win.isClipMode) win.rebuild() }
    }
    Connections {
        target: Clipboard
        function onUnlockVersionChanged() { if (win.isClipMode) win.rebuild() }
    }
    Connections {
        target: ShellState
        function onLauncherPrefixChanged() {
            if (ShellState.panel === "launcher") win.applyPrefix(ShellState.launcherPrefix)
        }
    }

    Component.onCompleted: {
        Clipboard.lockAll()
        win.applyPrefix(ShellState.launcherPrefix)
        searchInput.forceActiveFocus()
    }
    Component.onDestruction: {
        Clipboard.lockAll()
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.56
        MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }
    }

    McPanel {
        id: invPanel
        width: 640
        height: 492
        anchors.centerIn: parent
        pad: 12
        faceColor: PluginManager.skinColor("panelFace", "#C6C6C6")
        lightBevel: PluginManager.skinColor("lightBevel", "#FFFFFF")
        darkBevel: PluginManager.skinColor("darkBevel", "#555555")
        outlineColor: PluginManager.skinColor("outline", "#1E1E1E")

        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent
            spacing: 8

            // Header + classic black search input
            Item {
                width: parent.width; height: 28
                Text {
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                    text: win.headerLabel
                    color: "#3F3F3F"; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
                }
                Rectangle {
                    width: 340; height: 26
                    anchors.right: closeBtn.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    color: "#000000"; border.color: "#A0A0A0"; border.width: 2
                    TextInput {
                        id: searchInput
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: Text.AlignVCenter
                        color: "#FFFFFF"; font.family: Theme.uiMonoFamily; font.pixelSize: 12
                        onTextChanged: win.query = text
                        Keys.onPressed: (ev) => {
                            if (win.pwOpen) return
                            if (ev.key === Qt.Key_Escape) {
                                if (searchInput.text.length > 0 && win.mode !== "apps") win.applyPrefix("")
                                else ShellState.closePanel()
                                ev.accepted = true
                            } else if (ev.key === Qt.Key_Tab) {
                                win.cycleMode((ev.modifiers & Qt.ShiftModifier) ? -1 : 1)
                                ev.accepted = true
                            } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                                win.activateAt(win.selIdx)
                                ev.accepted = true
                            } else if (win.isGridMode) {
                                const cols = win.gridCols
                                if (ev.key === Qt.Key_Right && win.selIdx + 1 < win.results.length) { win.selIdx++; itemGrid.positionViewAtIndex(win.selIdx, GridView.Contain); ev.accepted = true }
                                else if (ev.key === Qt.Key_Left && win.selIdx > 0) { win.selIdx--; itemGrid.positionViewAtIndex(win.selIdx, GridView.Contain); ev.accepted = true }
                                else if (ev.key === Qt.Key_Down && win.selIdx + cols < win.results.length) { win.selIdx += cols; itemGrid.positionViewAtIndex(win.selIdx, GridView.Contain); ev.accepted = true }
                                else if (ev.key === Qt.Key_Up && win.selIdx - cols >= 0) { win.selIdx -= cols; itemGrid.positionViewAtIndex(win.selIdx, GridView.Contain); ev.accepted = true }
                            } else {
                                if (ev.key === Qt.Key_Down && win.selIdx + 1 < win.results.length) { win.selIdx++; itemList.positionViewAtIndex(win.selIdx, ListView.Contain); ev.accepted = true }
                                else if (ev.key === Qt.Key_Up && win.selIdx > 0) { win.selIdx--; itemList.positionViewAtIndex(win.selIdx, ListView.Contain); ev.accepted = true }
                            }
                        }
                        Text {
                            visible: searchInput.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.modeHint()
                            color: "#777777"; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                        }
                    }
                }
                McButton {
                    id: closeBtn
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: "×"; minWidth: 26; barHeight: 24; fontSize: 12
                    onClicked: ShellState.closePanel()
                }
            }

            // Dynamic Mode Tabs Strip straight from SpotlightEngine.modes! (ALL 7 modes!)
            Row {
                width: parent.width; height: 26; spacing: 4
                Repeater {
                    model: SpotlightEngine.modes
                    McButton {
                        required property var modelData
                        text: modelData.label
                        minWidth: Math.max(66, Math.floor((invPanel.width - 56) / SpotlightEngine.modes.length))
                        barHeight: 24
                        fontSize: 10
                        darkMode: win.mode === modelData.id
                        onClicked: win.applyPrefix(modelData.prefix)
                    }
                }
            }

            // GRID VIEW (Apps & Emoji)
            GridView {
                id: itemGrid
                visible: win.isGridMode && !win.pwOpen
                width: parent.width
                height: parent.height - 110
                clip: true
                cellWidth: Math.floor(width / win.gridCols)
                cellHeight: win.mode === "emoji" ? 50 : 56
                model: win.isGridMode ? win.results : []
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: gCell
                    required property var modelData
                    required property int index
                    width: itemGrid.cellWidth
                    height: itemGrid.cellHeight

                    McSlot {
                        anchors.centerIn: parent
                        width: win.mode === "emoji" ? 44 : 50
                        height: win.mode === "emoji" ? 44 : 50
                        selected: gCell.index === win.selIdx
                        onClicked: win.activateAt(gCell.index)

                        IconImage {
                            visible: gCell.modelData.kind === "app"
                            anchors.centerIn: parent
                            source: gCell.modelData.kind === "app" ? SpotlightEngine.iconSource(gCell.modelData.icon) : ""
                            implicitSize: 30
                        }
                        Text {
                            visible: gCell.modelData.kind === "emoji" || gCell.modelData.kind === "kaomoji"
                            anchors.centerIn: parent
                            width: parent.width - 4
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: gCell.modelData.kind === "emoji" ? gCell.modelData.emoji : String(gCell.modelData.kaomoji || "")
                            color: "#FFFFFF"
                            font.pixelSize: gCell.modelData.kind === "emoji" ? 22 : 10
                        }
                        Text {
                            visible: gCell.modelData.kind === "cmd"
                            anchors.centerIn: parent
                            text: "⌘"
                            color: "#FFFF55"
                            font.family: Theme.uiMonoFamily; font.pixelSize: 18; font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.NoButton
                            onEntered: win.selIdx = gCell.index
                        }
                    }
                }
            }

            // LIST VIEW (Kaomoji, Clipboard, Vault, Calc, Commands)
            ListView {
                id: itemList
                visible: !win.isGridMode && !win.pwOpen
                width: parent.width
                height: parent.height - 110
                clip: true
                spacing: 4
                model: !win.isGridMode ? win.results : []
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: lRow
                    required property var modelData
                    required property int index
                    readonly property bool isSel: index === win.selIdx
                    readonly property bool isLocked: modelData.kind === "clip" && !!modelData.locked && !modelData.unlocked
                    width: ListView.view.width
                    height: modelData.kind === "calc" ? 72 : 46
                    color: modelData.kind === "calc" ? "#212121" : (isSel ? "#6B74B8" : "#8B8B8B")
                    Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: isSel ? "#FFFFFF" : "#373737" }
                    Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: isSel ? "#FFFFFF" : "#373737" }
                    Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: isSel ? "#2D335B" : "#FFFFFF" }
                    Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: isSel ? "#2D335B" : "#FFFFFF" }

                    MouseArea {
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onEntered: win.selIdx = lRow.index
                        onClicked: win.activateAt(lRow.index)
                    }

                    Column {
                        anchors.left: parent.left; anchors.leftMargin: 10
                        anchors.right: rowActions.left; anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: {
                                if (lRow.modelData.kind === "kaomoji") return lRow.modelData.kaomoji
                                if (lRow.modelData.kind === "clip") {
                                    if (lRow.isLocked) return "🔒 [LOCKED VAULT ITEM]"
                                    return (lRow.modelData.favorite ? "★ " : "") + String(lRow.modelData.text || "").replace(/\s+/g, " ").trim()
                                }
                                return String(lRow.modelData.name || "")
                            }
                            color: lRow.modelData.kind === "calc" ? "#80FF20" : (lRow.isLocked ? "#FFFF55" : "#FFFFFF")
                            style: Text.Raised; styleColor: "#222222"
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: lRow.modelData.kind === "calc" ? 24 : (lRow.modelData.kind === "kaomoji" ? 14 : 11)
                            font.bold: lRow.isSel || lRow.modelData.kind === "calc"
                        }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: lRow.modelData.kind === "clip"
                                ? (String(lRow.modelData.stamp || "") + (lRow.modelData.domain ? ("  •  " + lRow.modelData.domain) : ""))
                                : String(lRow.modelData.sub || "")
                            color: lRow.isSel ? "#E8E8FF" : "#DCDCDC"
                            font.family: Theme.uiMonoFamily; font.pixelSize: 9
                        }
                    }

                    Row {
                        id: rowActions
                        anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                        visible: lRow.modelData.kind === "clip"
                        McButton {
                            visible: !lRow.isLocked
                            text: lRow.modelData.favorite ? "★" : "☆"; minWidth: 24; barHeight: 22; fontSize: 10
                            onClicked: Clipboard.toggleFavorite(lRow.modelData.id)
                        }
                        McButton {
                            text: lRow.isLocked ? "🔓" : (lRow.modelData.locked ? "🔑" : "🔒"); minWidth: 24; barHeight: 22; fontSize: 10
                            onClicked: {
                                if (lRow.modelData.locked) win.openPw(lRow.isLocked ? "unlock" : "removelock", lRow.modelData.id)
                                else win.openPw("set", lRow.modelData.id)
                            }
                        }
                        McButton {
                            visible: !lRow.isLocked
                            text: "×"; minWidth: 24; barHeight: 22; fontSize: 10
                            onClicked: Clipboard.removeEntry(lRow.modelData.id)
                        }
                    }
                }

                Text {
                    visible: win.results.length === 0
                    anchors.centerIn: parent
                    text: win.mode === "calc" ? "Type math above (e.g. 15% of 240)" : (win.mode === "fav" ? "No favorites saved yet" : "No matches")
                    color: "#3F3F3F"; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                }
            }

            // VAULT PASSWORD MODAL
            Item {
                visible: win.pwOpen
                width: parent.width
                height: parent.height - 110
                Rectangle {
                    anchors.centerIn: parent
                    width: 340; height: 150
                    color: "#212121"; border.color: "#000000"; border.width: 2
                    Rectangle { anchors.fill: parent; anchors.margins: 2; color: "transparent"; border.color: "#555555"; border.width: 2 }
                    Column {
                        anchors.centerIn: parent; width: parent.width - 28; spacing: 10
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: win.pwKind === "set" ? "Lock Vault Item" : (win.pwKind === "removelock" ? "Remove Vault Lock" : "Unlock Vault Item")
                            color: "#FFFF55"; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                        }
                        Rectangle {
                            width: parent.width; height: 28; color: "#000000"; border.color: "#A0A0A0"; border.width: 2
                            TextInput {
                                id: pwInput
                                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                verticalAlignment: Text.AlignVCenter; echoMode: TextInput.Password
                                color: "#FFFFFF"; font.family: Theme.uiMonoFamily; font.pixelSize: 12
                                Keys.onReturnPressed: win.submitPw()
                                Keys.onEscapePressed: { win.pwOpen = false; searchInput.forceActiveFocus() }
                            }
                        }
                        Text { visible: win.pwError.length > 0; anchors.horizontalCenter: parent.horizontalCenter; text: win.pwError; color: "#FF5555"; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                            McButton { text: "Cancel"; minWidth: 90; barHeight: 26; fontSize: 10; onClicked: { win.pwOpen = false; searchInput.forceActiveFocus() } }
                            McButton { text: "Confirm"; minWidth: 90; barHeight: 26; fontSize: 10; darkMode: true; onClicked: win.submitPw() }
                        }
                    }
                }
            }

            // Bottom purple tooltip preview bar
            Item {
                width: parent.width; height: 28
                McTooltip {
                    visible: win.showTip && !win.pwOpen && win.selectedLabel().length > 0
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                    text: win.selectedLabel()
                    subText: win.selectedSub()
                    bgColor: PluginManager.skinColor("tooltipBg", "#E0100010")
                    borderColor: PluginManager.skinColor("tooltipBorder", "#5000FF")
                }
                Text {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: win.results.length + " results  •  Tab next mode"
                    color: "#555555"; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                }
            }
        }
    }
}
