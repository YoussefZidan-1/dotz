import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.core.kit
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
    property string clipFilter: "all"
    property var results: []
    property int selIdx: 0
    property bool actionOpen: false
    property var actionItems: []
    property int actionSel: 0
    property bool showTip: !!PluginManager.getSetting(PluginManager.activeUiId, "showTooltips", true)

    readonly property var clipFilterDefs: [
        { id: "all", label: "All" },
        { id: "img", label: "Img" },
        { id: "link", label: "Links" },
        { id: "code", label: "Code" },
        { id: "color", label: "Colors" },
        { id: "jwt", label: "JWT" },
        { id: "secret", label: "Secrets" },
        { id: "fav", label: "Favs" }
    ]

    // Vault password modal state (set / unlock / removelock)
    property bool pwOpen: false
    property string pwKind: "unlock"
    property int pwTargetId: -1
    property string pwError: ""
    property string hoverHint: ""

    readonly property bool isGridMode: mode === "apps" || mode === "emoji"
    readonly property int gridCols: mode === "emoji" ? 10 : 9
    readonly property bool isClipMode: mode === "clipboard" || mode === "fav"

    function rebuild() {
        const res = SpotlightEngine.query(win.query)
        win.mode = res.mode
        win.headerLabel = res.headerLabel
        if ((res.mode === "clipboard" || res.mode === "fav") && win.clipFilter !== "all") {
            let term = String(win.query || "").trim()
            const ql = term.toLowerCase()
            if (res.mode === "fav") term = term.replace(/^(favs?|star|saved)\s*/i, "").trim()
            else if (ql.startsWith("v:")) term = term.slice(2).trim()
            else if (ql.startsWith("clip")) term = term.slice(4).trim()
            else if (ql.startsWith("paste")) term = term.slice(5).trim()
            else if (ql.startsWith("cb")) term = term.slice(2).trim()
            const filt = SpotlightEngine.queryClipboard(term, win.clipFilter)
            win.results = res.mode === "fav" ? filt.filter(r => r.favorite || r.locked) : filt
        } else {
            win.results = res.results
        }
        if (win.selIdx >= win.results.length) win.selIdx = 0
    }

    function openActionPanel() {
        if (win.selIdx < 0 || win.selIdx >= win.results.length) return
        const acts = SpotlightEngine.buildActions(win.results[win.selIdx])
        if (!acts || acts.length === 0) return
        win.actionItems = acts
        win.actionSel = 0
        win.actionOpen = true
    }

    function applyPrefix(pref) {
        const p = String(pref || "")
        win.actionOpen = false
        win.clipFilter = "all"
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

    function activateAt(idx, opts) {
        if (idx < 0 || idx >= win.results.length) return
        const item = win.results[idx]
        SpotlightEngine.activate(item, (id) => {
            win.pwKind = "unlock"
            win.pwTargetId = id
            win.pwError = ""
            pwInput.text = ""
            win.pwOpen = true
            pwFocusTimer.restart()
        }, opts || {})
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
        const entered = pwInput.text
        SpotlightEngine.submitVaultPasswordAsync(win.pwKind, win.pwTargetId, entered, function(res) {
            if (res.ok) {
                win.pwOpen = false
                win.rebuild()
                searchInput.forceActiveFocus()
            } else {
                win.pwError = res.error
                if (entered.length > 0) pwInput.text = ""
            }
        })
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
        if (it.kind === "clip") return it.locked && !it.unlocked ? "Click or Enter to unlock" : "Enter copy · Shift+Enter paste"
        if (it.kind === "app") return "Enter launch · Shift+Enter in terminal"
        if (it.kind === "window") return "Enter to focus window"
        if (it.kind === "file") return "Enter open · Shift+Enter reveal folder"
        if (it.kind === "web") return "Enter to open in browser"
        if (it.kind === "setting") return "Enter to open setting"
        if (it.kind === "note") return "Enter to open note"
        if (it.kind === "alarm") return "Enter to toggle alarm"
        if (it.kind === "ssh") return "Enter to connect via SSH"
        if (it.kind === "kill") return "Enter SIGTERM · Shift+Enter SIGKILL"
        if (it.kind === "svc") return "Enter to start/restart service"
        if (it.kind === "shell") return "Enter run · Shift+Enter keep open"
        if (it.kind === "pkg") return "Enter to inspect package"
        if (it.kind === "snippet") return "Enter to expand snippet"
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
        function onMetaVersionChanged() { if (win.isClipMode) win.rebuild() }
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
        color: Theme.scrim
        opacity: 0.56
        MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }
    }

    McPanel {
        id: invPanel
        width: Math.min(parent.width - 32, win.isClipMode ? 940 : 740)
        height: Math.min(parent.height - 96, win.isClipMode ? 540 : 500)
        anchors.centerIn: parent
        pad: 12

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
                    color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
                }
                Rectangle {
                    width: 340; height: 26
                    anchors.right: closeBtn.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    color: Theme.bgAlt; border.color: Theme.border; border.width: 2
                    TextInput {
                        id: searchInput
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: Text.AlignVCenter
                        color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 12
                        onTextChanged: win.query = text
                        Keys.onPressed: (ev) => {
                            if (win.pwOpen) return
                            const ctrl = (ev.modifiers & Qt.ControlModifier) !== 0
                            const shift = (ev.modifiers & Qt.ShiftModifier) !== 0
                            const alt = (ev.modifiers & Qt.AltModifier) !== 0
                            if (win.actionOpen) {
                                if (ev.key === Qt.Key_Escape) { win.actionOpen = false; ev.accepted = true; return }
                                if (ev.key === Qt.Key_Down && win.actionItems.length > 0) { win.actionSel = (win.actionSel + 1) % win.actionItems.length; ev.accepted = true; return }
                                if (ev.key === Qt.Key_Up && win.actionItems.length > 0) { win.actionSel = (win.actionSel - 1 + win.actionItems.length) % win.actionItems.length; ev.accepted = true; return }
                                if ((ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) && win.actionItems[win.actionSel]) {
                                    const fn = win.actionItems[win.actionSel].run
                                    win.actionOpen = false
                                    if (typeof fn === "function") fn()
                                    ev.accepted = true; return
                                }
                                return
                            }
                            const cur = (win.selIdx >= 0 && win.selIdx < win.results.length) ? win.results[win.selIdx] : null
                            if (ctrl && ev.key === Qt.Key_K) { win.openActionPanel(); ev.accepted = true; return }
                            if (alt && ev.key === Qt.Key_Up) {
                                const prevQ = SpotlightEngine.historyPrev()
                                if (prevQ) { searchInput.text = prevQ; searchInput.cursorPosition = prevQ.length }
                                ev.accepted = true; return
                            }
                            if (alt && ev.key === Qt.Key_Down) {
                                const nextQ = SpotlightEngine.historyNext()
                                searchInput.text = nextQ
                                searchInput.cursorPosition = nextQ.length
                                ev.accepted = true; return
                            }
                            if (ctrl && win.isClipMode && ev.key >= Qt.Key_1 && ev.key <= Qt.Key_8) {
                                const fd = win.clipFilterDefs[ev.key - Qt.Key_1]
                                if (fd) { win.clipFilter = fd.id; win.selIdx = 0; win.rebuild() }
                                ev.accepted = true; return
                            }
                            if (ctrl && ev.key === Qt.Key_S && cur && cur.kind === "clip") {
                                Clipboard.toggleFavorite(cur.id); ev.accepted = true; return
                            }
                            if (ctrl && ev.key === Qt.Key_L && cur && cur.kind === "clip" && !cur.isImage) {
                                win.openPw(cur.locked ? (cur.unlocked ? "removelock" : "unlock") : "set", cur.id); ev.accepted = true; return
                            }
                            if (ctrl && ev.key === Qt.Key_D && cur) {
                                if (cur.kind === "clip" && (!cur.locked || cur.unlocked)) Clipboard.removeEntry(cur.id)
                                else if (cur.kind === "window") Compositor.closeToplevel(cur.toplevel)
                                ev.accepted = true; return
                            }
                            if (ctrl && ev.key === Qt.Key_O && cur && cur.kind === "clip" && cur.isUrl && cur.unlocked) {
                                Clipboard.openUrl(Clipboard.fullTextFor(cur.id) || cur.text); ShellState.closePanel(); ev.accepted = true; return
                            }
                            if (ev.key === Qt.Key_Escape) {
                                if (searchInput.text.length > 0 && win.mode !== "apps") win.applyPrefix("")
                                else ShellState.closePanel()
                                ev.accepted = true
                            } else if (ev.key === Qt.Key_Tab) {
                                win.cycleMode(shift ? -1 : 1)
                                ev.accepted = true
                            } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                                win.activateAt(win.selIdx, { keepOpen: ctrl, directPaste: shift, inTerminal: shift })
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
                            color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 10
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

            // Dynamic Mode Tabs Strip straight from SpotlightEngine.modes! (ALL modes fit inside panel!)
            Row {
                id: modeRow
                width: parent.width; height: 26; spacing: 3
                readonly property int count: Math.max(1, SpotlightEngine.modes.length)
                readonly property real tabW: Math.floor((width - spacing * (count - 1)) / count)
                Repeater {
                    model: SpotlightEngine.modes
                    McButton {
                        required property var modelData
                        text: modelData.label
                        width: modeRow.tabW
                        minWidth: 0
                        barHeight: 24
                        fontSize: 9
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

                        Image {
                            id: appIco
                            visible: gCell.modelData.kind === "app" && status === Image.Ready
                            anchors.centerIn: parent
                            width: 30; height: 30
                            source: gCell.modelData.kind === "app" ? SpotlightEngine.iconSource(gCell.modelData.icon) : ""
                            sourceSize.width: 64; sourceSize.height: 64
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            cache: false
                        }
                        Text {
                            visible: gCell.modelData.kind === "app" && appIco.status !== Image.Ready
                            anchors.centerIn: parent
                            text: String(gCell.modelData.name || "?").trim().slice(0, 2).toUpperCase()
                            color: Theme.white
                            style: Text.Outline; styleColor: Theme.borderStrong
                            font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                        }
                        Text {
                            visible: gCell.modelData.kind === "emoji" || gCell.modelData.kind === "kaomoji"
                            anchors.centerIn: parent
                            width: parent.width - 4
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: gCell.modelData.kind === "emoji" ? gCell.modelData.emoji : String(gCell.modelData.kaomoji || "")
                            color: Theme.white
                            font.pixelSize: gCell.modelData.kind === "emoji" ? 22 : 10
                        }
                        Text {
                            visible: gCell.modelData.kind === "cmd"
                            anchors.centerIn: parent
                            text: "⌘"
                            color: Theme.warning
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

            // Clipboard Filter Chips (visible in clip/fav mode)
            Row {
                visible: win.isClipMode && !win.pwOpen
                width: parent.width; height: 22; spacing: 4
                Repeater {
                    model: win.clipFilterDefs
                    McButton {
                        required property var modelData
                        text: modelData.label
                        minWidth: 50; barHeight: 20; fontSize: 9
                        darkMode: win.clipFilter === modelData.id
                        onClicked: { win.clipFilter = modelData.id; win.selIdx = 0; win.rebuild() }
                    }
                }
            }

            // LIST / TWO-PANE CLIPBOARD STUDIO (Kaomoji, Clipboard, Vault, Calc, Commands)
            Item {
                visible: !win.isGridMode && !win.pwOpen
                width: parent.width
                height: parent.height - (win.isClipMode ? 140 : 110)

                ListView {
                    id: itemList
                    width: win.isClipMode ? Math.floor(parent.width * 0.44) : parent.width
                    height: parent.height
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
                        readonly property int stackPos: (modelData.kind === "clip") ? Clipboard.stackPosition(modelData.id) : 0
                        readonly property bool isDiffMark: modelData.kind === "clip" && Clipboard.diffMarkId === Number(modelData.id)
                        width: ListView.view.width
                        height: modelData.kind === "calc" ? 72 : 48
                        color: modelData.kind === "calc" ? Theme.surfaceDeep : (isSel ? Theme.blue : Theme.surfaceDeep)
                        Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: isDiffMark ? Theme.success : (isSel ? Theme.onAccent : Theme.chromeInsetDark) }
                        Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: isDiffMark ? Theme.success : (isSel ? Theme.onAccent : Theme.chromeInsetDark) }
                        Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: isDiffMark ? Theme.success : (isSel ? Qt.darker(Theme.blue, 1.45) : Theme.chromeInsetLight) }
                        Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: isDiffMark ? Theme.success : (isSel ? Qt.darker(Theme.blue, 1.45) : Theme.chromeInsetLight) }

                        MouseArea {
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onEntered: win.selIdx = lRow.index
                            onClicked: win.activateAt(lRow.index)
                        }

                        Row {
                            anchors.left: parent.left; anchors.leftMargin: 8
                            anchors.right: rowActions.left; anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 7

                            // Stack queue badge
                            Rectangle {
                                visible: lRow.stackPos > 0
                                width: 18; height: 18
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.secondary; border.color: Theme.borderStrong; border.width: 1
                                Text { anchors.centerIn: parent; text: String(lRow.stackPos); color: Theme.onSecondary; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                            }

                            // Crisp lead icon / thumbnail / color swatch / favicon (ZERO emojis!)
                            Rectangle {
                                visible: lRow.modelData.kind === "clip"
                                width: (!lRow.isLocked && lRow.modelData.isImage) ? 34 : 26
                                height: 26
                                anchors.verticalCenter: parent.verticalCenter
                                color: {
                                    if (!lRow.isLocked && lRow.modelData.clipType === "color" && lRow.modelData.colorInfo) return lRow.modelData.colorInfo.hex
                                    if (!lRow.isLocked && lRow.modelData.isUrl && lRow.modelData.darkIcon) return Theme.white
                                    return Theme.bgAlt
                                }
                                border.color: lRow.isLocked ? Theme.secondary : Theme.border; border.width: 1
                                clip: true

                                Image {
                                    id: clipThumb
                                    anchors.fill: parent
                                    anchors.margins: lRow.modelData.isUrl ? 3 : 0
                                    visible: !lRow.isLocked && (!!lRow.modelData.isImage || (!!lRow.modelData.isUrl && !!lRow.modelData.previewPath)) && status === Image.Ready
                                    source: lRow.isLocked ? ""
                                        : (lRow.modelData.isImage
                                            ? (lRow.modelData.thumbPath ? PluginManager.fileUrl(lRow.modelData.thumbPath) : "")
                                            : (lRow.modelData.previewPath ? PluginManager.fileUrl(lRow.modelData.previewPath) : ""))
                                    sourceSize.width: 68; sourceSize.height: 68
                                    fillMode: lRow.modelData.isImage ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                                    smooth: true; asynchronous: true; cache: false
                                }
                                DotzIcon {
                                    visible: lRow.isLocked || (!clipThumb.visible && !(lRow.modelData.clipType === "color" && lRow.modelData.colorInfo))
                                    anchors.centerIn: parent
                                    kind: lRow.isLocked ? "lock" : (lRow.modelData.favorite ? "star" : (lRow.modelData.sensitive ? "warning" : "clipboard"))
                                    size: 14
                                    color: lRow.isLocked ? Theme.secondary : (lRow.modelData.favorite ? Theme.secondary : (lRow.modelData.sensitive ? Theme.danger : Theme.white))
                                }
                            }

                            Column {
                                width: Math.max(40, parent.width - (lRow.modelData.kind === "clip" ? ((!lRow.isLocked && lRow.modelData.isImage ? 42 : 34) + (lRow.stackPos > 0 ? 25 : 0)) : 0))
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    text: {
                                        if (lRow.modelData.kind === "kaomoji") return lRow.modelData.kaomoji
                                        if (lRow.modelData.kind === "clip") {
                                            if (lRow.isLocked) return "Locked Vault Item"
                                            if (lRow.modelData.isImage) {
                                                const o = String(lRow.modelData.ocrText || "").replace(/\s+/g, " ").trim()
                                                return o.length > 0 ? o : ("Image " + (lRow.modelData.imgWidth ? (lRow.modelData.imgWidth + "×" + lRow.modelData.imgHeight) : "PNG"))
                                            }
                                            if (lRow.modelData.isUrl && lRow.modelData.linkTitle) {
                                                return String(lRow.modelData.linkTitle)
                                            }
                                            return String(lRow.modelData.text || "").replace(/\s+/g, " ").trim()
                                        }
                                        return String(lRow.modelData.name || "")
                                    }
                                    color: lRow.modelData.kind === "calc" ? Theme.success : (lRow.isLocked ? Theme.secondary : (lRow.isSel ? Theme.onAccent : Theme.white))
                                    style: Text.Outline; styleColor: Theme.borderStrong
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: lRow.modelData.kind === "calc" ? 24 : (lRow.modelData.kind === "kaomoji" ? 14 : 11)
                                    font.bold: lRow.isSel || lRow.modelData.kind === "calc"
                                }
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    text: {
                                        if (lRow.modelData.kind !== "clip") return String(lRow.modelData.sub || "")
                                        const rel = lRow.modelData.timestamp > 0 ? Clipboard.relativeTime(lRow.modelData.timestamp, Date.now()) : String(lRow.modelData.stamp || "")
                                        if (lRow.isLocked) return rel + "  •  VAULT"
                                        if (lRow.modelData.sensitive) return "SECRET  •  " + rel
                                        if (lRow.modelData.isImage) return rel + "  •  " + Clipboard.formatBytes(lRow.modelData.imgBytes)
                                        if (lRow.modelData.domain) return rel + "  •  " + lRow.modelData.domain
                                        return rel
                                    }
                                    color: (lRow.modelData.kind === "clip" && lRow.modelData.sensitive) ? Theme.danger : (lRow.isSel ? Theme.onAccent : Qt.alpha(Theme.white, 0.72))
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 9
                                }
                            }
                        }

                        Row {
                            id: rowActions
                            anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                            visible: lRow.modelData.kind === "clip"
                            Rectangle {
                                visible: !lRow.isLocked
                                width: 22; height: 22
                                color: lRow.modelData.favorite ? Theme.track : Theme.bgAlt
                                border.color: Theme.border; border.width: 1
                                DotzIcon { anchors.centerIn: parent; kind: lRow.modelData.favorite ? "star" : "star_empty"; size: 12; color: lRow.modelData.favorite ? Theme.secondary : Theme.white }
                                MouseArea {
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onEntered: win.hoverHint = lRow.modelData.favorite ? "Unpin from Favorites" : "Pin to Favorites Vault"
                                    onExited: win.hoverHint = ""
                                    onClicked: Clipboard.toggleFavorite(lRow.modelData.id)
                                }
                            }
                            Rectangle {
                                visible: !lRow.modelData.isImage
                                width: 22; height: 22
                                color: lRow.modelData.locked ? Theme.track : Theme.bgAlt
                                border.color: lRow.isLocked ? Theme.secondary : Theme.border; border.width: 1
                                DotzIcon { anchors.centerIn: parent; kind: lRow.isLocked ? "unlock" : (lRow.modelData.locked ? "key" : "lock"); size: 12; color: lRow.isLocked ? Theme.secondary : Theme.white }
                                MouseArea {
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onEntered: win.hoverHint = lRow.isLocked ? "Unlock encrypted Vault item" : (lRow.modelData.locked ? "Remove Vault password lock" : "Encrypt with Vault password")
                                    onExited: win.hoverHint = ""
                                    onClicked: {
                                        if (lRow.modelData.locked) win.openPw(lRow.isLocked ? "unlock" : "removelock", lRow.modelData.id)
                                        else win.openPw("set", lRow.modelData.id)
                                    }
                                }
                            }
                            Rectangle {
                                visible: !lRow.isLocked
                                width: 22; height: 22
                                color: Theme.bgAlt; border.color: Theme.border; border.width: 1
                                DotzIcon { anchors.centerIn: parent; kind: "trash"; size: 12; color: Theme.danger }
                                MouseArea {
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onEntered: win.hoverHint = "Delete this entry from history"
                                    onExited: win.hoverHint = ""
                                    onClicked: Clipboard.removeEntry(lRow.modelData.id)
                                }
                            }
                        }
                    }

                    Text {
                        visible: win.results.length === 0
                        anchors.centerIn: parent
                        text: win.mode === "calc" ? "Type math above (e.g. 15% of 240)" : (win.mode === "fav" ? "No favorites saved yet" : "No matches")
                        color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                    }
                }

                // Right-hand full-parity Clipboard & Vault Inspector (lazy-loaded ONLY in clip/fav mode!)
                Loader {
                    id: clipPreviewLoader
                    active: win.isClipMode
                    visible: active
                    x: itemList.width + 10
                    width: Math.max(200, parent.width - itemList.width - 10)
                    height: parent.height
                    sourceComponent: McClipboardPreview {
                        item: (win.isClipMode && win.selIdx >= 0 && win.selIdx < win.results.length) ? win.results[win.selIdx] : null
                        onRequestPw: (kind, id) => win.openPw(kind, id)
                    }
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
                    color: Theme.surfaceDeep; border.color: Theme.outline; border.width: 2
                    Rectangle { anchors.fill: parent; anchors.margins: 2; color: "transparent"; border.color: Theme.border; border.width: 2 }
                    Column {
                        anchors.centerIn: parent; width: parent.width - 28; spacing: 10
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: win.pwKind === "set" ? "Lock Vault Item" : (win.pwKind === "removelock" ? "Remove Vault Lock" : "Unlock Vault Item")
                            color: Theme.warning; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                        }
                        Rectangle {
                            width: parent.width; height: 28; color: Theme.bgAlt; border.color: Theme.border; border.width: 2
                            TextInput {
                                id: pwInput
                                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                verticalAlignment: Text.AlignVCenter; echoMode: TextInput.Password
                                color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 12
                                Keys.onReturnPressed: win.submitPw()
                                Keys.onEscapePressed: { win.pwOpen = false; searchInput.forceActiveFocus() }
                            }
                        }
                        Text { visible: win.pwError.length > 0; anchors.horizontalCenter: parent.horizontalCenter; text: win.pwError; color: Theme.danger; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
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
                    visible: win.showTip && !win.pwOpen && (win.hoverHint.length > 0 || win.selectedLabel().length > 0)
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                    text: win.hoverHint.length > 0 ? win.hoverHint : win.selectedLabel()
                    subText: win.hoverHint.length > 0 ? "Click to run" : win.selectedSub()
                    bgColor: PluginManager.skinColor("tooltipBg", Qt.alpha(Theme.scrim, 0.88))
                    borderColor: PluginManager.skinColor("tooltipBorder", Theme.accent)
                }
                Text {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: win.results.length + " results  •  Tab next mode"
                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                }
            }
        }

        // ACTION PANEL OVERLAY (Ctrl+K) — sibling outside Column!
        Item {
            visible: win.actionOpen && !win.pwOpen
            anchors.fill: parent
            z: 50
            Rectangle {
                anchors.fill: parent
                color: Qt.alpha(Theme.scrim, 0.55)
                MouseArea { anchors.fill: parent; onClicked: win.actionOpen = false }
            }
            McPanel {
                anchors.centerIn: parent
                width: 320
                height: Math.min(340, aCol.implicitHeight + 30)
                pad: 10
                Column {
                    id: aCol
                    width: parent.width
                    spacing: 5
                    Text {
                        text: "Actions (Ctrl+K)"
                        color: Theme.secondary
                        font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true
                    }
                    Repeater {
                        model: win.actionItems
                        McButton {
                            required property var modelData
                            required property int index
                            width: aCol.width
                            barHeight: 26
                            fontSize: 10
                            darkMode: index === win.actionSel
                            text: String(modelData.label || "") + (modelData.hint ? ("  [" + modelData.hint + "]") : "")
                            onClicked: {
                                win.actionOpen = false
                                if (typeof modelData.run === "function") modelData.run()
                            }
                        }
                    }
                }
            }
        }
    }
}
