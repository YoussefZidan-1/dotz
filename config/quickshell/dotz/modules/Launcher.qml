import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services
import "launcher"

// Mode-Adaptive Smart Spotlight & Two-Pane Clipboard Studio:
//   - Mode A: Sleek centered Spotlight command bar (740px, widens for Quick Look)
//   - Mode B: Two-pane Clipboard & Vault Studio (1080x560 clamped cleanly on 720p)
//   - Mode C: Virtualized Emoji Grid (with Recent row) & Kaomoji chip grid
// Zero Canvas FBOs, zero scroll stagger timers, URI-safe file:// URLs, full keyboard power map.
Item {
    id: win
    anchors.fill: parent
    readonly property ShellScreen screen: ShellState.screen ?? Quickshell.screens[0]
    visible: win.shown || win.keepOpen

    readonly property bool shown: ShellState.panel === "launcher"
    property bool keepOpen: false
    property bool entered: false
    property string query: ""
    property string mode: "apps"
    property string headerLabel: "SPOTLIGHT"
    property string clipFilter: "all"
    property var results: []
    property int selected: 0
    property bool quickLookOpen: false
    property bool actionPanelOpen: false
    property string flashMsg: ""

    // Vault password modal state
    property bool pwModalOpen: false
    property string pwModalKind: "unlock"
    property int pwModalTargetId: -1
    property string pwError: ""
    property real pwShakeX: 0

    readonly property bool isClipMode: win.mode === "clipboard" || win.mode === "fav"
    readonly property bool isEmojiMode: win.mode === "emoji" || win.mode === "kaomoji"
    readonly property var currentItem: (win.selected >= 0 && win.selected < win.results.length) ? win.results[win.selected] : null

    readonly property real screenW: win.width > 0 ? win.width : (win.screen ? win.screen.width : 1280)
    readonly property real screenH: win.height > 0 ? win.height : (win.screen ? win.screen.height : 720)
    readonly property real targetW: {
        if (win.isClipMode) return Math.min(1080, Math.max(640, win.screenW - 44))
        if (win.isEmojiMode) return Math.min(820, Math.max(540, win.screenW - 60))
        if (win.quickLookOpen) return Math.min(980, Math.max(640, win.screenW - 44))
        return Math.min(760, Math.max(480, win.screenW - 60))
    }
    readonly property real targetH: {
        if (win.isClipMode) return Math.min(580, Math.max(420, win.screenH - 130))
        if (win.isEmojiMode) return Math.min(480, Math.max(360, win.screenH - 160))
        if (win.results.length === 0) return 156
        return Math.min(520, Math.max(210, 148 + Math.min(win.results.length, 7) * 52))
    }

    readonly property var clipFilterDefs: [
        { id: "all", label: "All" },
        { id: "img", label: "Images" },
        { id: "link", label: "Links" },
        { id: "code", label: "Code" },
        { id: "color", label: "Colors" },
        { id: "jwt", label: "JWT" },
        { id: "secret", label: "Secrets" },
        { id: "fav", label: "Vault ★" }
    ]

    function rebuild() {
        const res = SpotlightEngine.query(win.query)
        win.mode = res.mode
        win.headerLabel = res.headerLabel || SpotlightEngine.headerFor(res.mode)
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
        if (win.selected >= win.results.length) win.selected = 0
        if (win.results.length > 0 && !win.isClipMode && !win.isEmojiMode) {
            spotList.positionViewAtIndex(win.selected, ListView.Contain)
        }
    }

    function setQuickMode(prefix) {
        win.pwModalOpen = false
        win.actionPanelOpen = false
        win.clipFilter = "all"
        input.text = prefix
        input.cursorPosition = prefix.length
        win.query = prefix
        win.selected = 0
        win.rebuild()
        if (prefix.indexOf("clip") === 0 || prefix.indexOf("fav") === 0) {
            Clipboard.refreshMissingPreviews()
        }
        input.forceActiveFocus()
    }

    function cycleMode(dir) {
        const list = SpotlightEngine.modes
        let idx = 0
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === win.mode) { idx = i; break }
        }
        const next = list[(idx + dir + list.length) % list.length]
        if (next) win.setQuickMode(next.prefix)
    }

    function openPwModal(kind, targetId) {
        win.pwModalKind = kind
        win.pwModalTargetId = targetId
        win.pwError = ""
        win.pwModalOpen = true
        pwFocusTimer.restart()
    }

    function closePwModal() {
        win.pwModalOpen = false
        win.pwError = ""
        pwBarWrap.clear()
        input.forceActiveFocus()
    }

    function submitPwModal(pwArg) {
        const pw = pwArg !== undefined ? String(pwArg) : pwBarWrap.passwordText
        SpotlightEngine.submitVaultPasswordAsync(win.pwModalKind, win.pwModalTargetId, pw, (res) => {
            if (res.ok) {
                win.closePwModal()
                win.rebuild()
            } else {
                win.pwError = res.error
                if (pw.length > 0) pwBarWrap.clear()
                pwShakeAnim.restart()
            }
        })
    }

    function activateItem(idx, opts) {
        if (idx < 0 || idx >= win.results.length) return
        const it = win.results[idx]
        if (win.query.trim().length > 0) SpotlightEngine.pushQueryHistory(win.query)
        const ok = SpotlightEngine.activate(it, (id) => win.openPwModal("unlock", id), opts || {})
        if (ok && opts && opts.keepOpen) {
            win.flashMsg = "DONE ✓"
            flashTimer.restart()
            win.rebuild()
        }
    }

    function triggerOpen() {
        closeTimer.stop()
        Clipboard.lockAll()
        win.pwModalOpen = false
        win.actionPanelOpen = false
        win.quickLookOpen = false
        win.keepOpen = true
        const pref = String(ShellState.launcherPrefix || "")
        input.text = pref
        input.cursorPosition = pref.length
        win.query = pref
        win.clipFilter = "all"
        win.selected = 0
        win.entered = false
        Qt.callLater(() => { if (win.shown) win.entered = true })
        win.rebuild()
        if (pref.indexOf("clip") === 0 || pref.indexOf("fav") === 0) {
            Clipboard.refreshMissingPreviews()
        }
        input.forceActiveFocus()
        focusTimer.restart()
    }

    onQueryChanged: {
        win.selected = 0
        win.rebuild()
    }

    onShownChanged: {
        if (shown) win.triggerOpen()
        else {
            win.entered = false
            win.pwModalOpen = false
            win.actionPanelOpen = false
            Clipboard.lockAll()
            closeTimer.restart()
        }
    }

    Component.onCompleted: {
        if (win.shown) win.triggerOpen()
    }

    Connections {
        target: ShellState
        function onLauncherPrefixChanged() {
            if (ShellState.panel === "launcher") {
                const p = String(ShellState.launcherPrefix || "")
                win.setQuickMode(p)
            }
        }
    }
    Connections {
        target: SpotlightEngine
        function onDataVersionChanged() { if (win.shown || win.keepOpen) win.rebuild() }
    }
    Connections {
        target: Clipboard
        function onUnlockVersionChanged() { if (win.isClipMode) win.rebuild() }
        function onMetaVersionChanged() { if (win.isClipMode) win.rebuild() }
    }
    Connections {
        target: Clipboard.model
        function onCountChanged() { if (win.isClipMode) win.rebuild() }
        function onDataChanged() { if (win.isClipMode) win.rebuild() }
    }

    Timer { id: closeTimer; interval: 200; onTriggered: if (!win.shown) win.keepOpen = false }
    Timer { id: focusTimer; interval: 25; onTriggered: input.forceActiveFocus() }
    Timer { id: pwFocusTimer; interval: 25; onTriggered: pwBarWrap.focusInput() }
    Timer { id: flashTimer; interval: 900; onTriggered: win.flashMsg = "" }

    SequentialAnimation {
        id: pwShakeAnim
        NumberAnimation { target: win; property: "pwShakeX"; to: -10; duration: 40 }
        NumberAnimation { target: win; property: "pwShakeX"; to: 10; duration: 44 }
        NumberAnimation { target: win; property: "pwShakeX"; to: -6; duration: 40 }
        NumberAnimation { target: win; property: "pwShakeX"; to: 0; duration: 40 }
    }

    // Backdrop scrim
    Rectangle {
        anchors.fill: parent
        color: Theme.dim
        opacity: win.entered ? 0.42 : 0.0
        Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 160 } }
        MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }
    }

    // Main adaptive floating container
    Item {
        id: cardWrap
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(46, Math.round((win.screenH - win.targetH) * 0.24)) + (win.entered ? 0 : -18)
        width: win.targetW
        height: win.targetH
        opacity: win.entered ? 1.0 : 0.0

        Behavior on width { enabled: !Config.reducedMotion; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on height { enabled: !Config.reducedMotion; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on y { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.42 } }
        Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 130 } }

        // Signature trailing shadow
        Rectangle {
            visible: Theme.chromeHasHardShadow
            x: 6; y: 6
            width: parent.width; height: parent.height
            color: Theme.crimson
            border.color: Theme.ink; border.width: 2.5
        }

        PanelFrame {
            anchors.fill: parent
            padding: 12
            showRings: false
            borderWidth: Theme.chromeIsSlanted ? 3 : 1.5
            showShadow: false

            // ---- 1) SEARCH BAR + MODE BADGE ----
            Rectangle {
                id: searchBar
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                height: 44
                radius: Theme.chromeIsSlanted ? 0 : 8
                color: Theme.surfaceDeep
                border.color: input.activeFocus ? Theme.gold : Theme.gridLine
                border.width: 2

                Row {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 10

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        height: 24
                        width: mTxt.implicitWidth + 16
                        radius: Theme.chromeIsSlanted ? 0 : 5
                        color: Theme.blue
                        border.color: Theme.gold; border.width: 1
                        Text {
                            id: mTxt; anchors.centerIn: parent
                            text: win.flashMsg.length > 0 ? win.flashMsg : win.headerLabel
                            color: win.flashMsg.length > 0 ? Theme.green : Theme.gold
                            font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                        }
                    }

                    TextInput {
                        id: input
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(80, parent.width - mTxt.implicitWidth - 52)
                        color: Theme.uiText
                        selectionColor: Theme.blue; selectedTextColor: Theme.gold
                        font.family: Theme.uiMonoFamily; font.pixelSize: 15
                        clip: true
                        onTextChanged: win.query = text

                        Text {
                            visible: !input.text
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Search apps, @win, f files, =math, :emoji, clip, >cmd, !g..."
                            color: Theme.textPlaceholder
                            font.family: Theme.uiMonoFamily; font.pixelSize: 13
                            elide: Text.ElideRight; width: parent.width
                        }

                        Keys.onPressed: (e) => {
                            const ctrl = !!(e.modifiers & Qt.ControlModifier)
                            const shift = !!(e.modifiers & Qt.ShiftModifier)
                            const alt = !!(e.modifiers & Qt.AltModifier)

                            if (e.key === Qt.Key_Escape) {
                                if (win.actionPanelOpen) { win.actionPanelOpen = false; input.forceActiveFocus() }
                                else if (win.pwModalOpen) win.closePwModal()
                                else if (win.isClipMode && (clipPrev.editMode || clipPrev.tagMode || clipPrev.diffMode || clipPrev.qrPath)) {
                                    clipPrev.editMode = false; clipPrev.tagMode = false; clipPrev.diffMode = false; clipPrev.qrPath = ""
                                    input.forceActiveFocus()
                                } else if (win.quickLookOpen) win.quickLookOpen = false
                                else if (win.query.length > 0) win.setQuickMode("")
                                else ShellState.closePanel()
                                e.accepted = true
                                return
                            }
                            if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
                                win.cycleMode(shift || e.key === Qt.Key_Backtab ? -1 : 1)
                                e.accepted = true; return
                            }
                            if (ctrl && e.key === Qt.Key_K) {
                                if (win.currentItem) win.actionPanelOpen = !win.actionPanelOpen
                                e.accepted = true; return
                            }
                            if (ctrl && e.key === Qt.Key_Y) {
                                if (!win.isClipMode && !win.isEmojiMode) win.quickLookOpen = !win.quickLookOpen
                                e.accepted = true; return
                            }
                            if (alt && e.key === Qt.Key_Up) {
                                const prev = SpotlightEngine.historyPrev()
                                if (prev) { input.text = prev; input.cursorPosition = prev.length }
                                e.accepted = true; return
                            }
                            if (alt && e.key === Qt.Key_Down) {
                                const nxt = SpotlightEngine.historyNext()
                                input.text = nxt; input.cursorPosition = nxt.length
                                e.accepted = true; return
                            }
                            if (e.key === Qt.Key_Down || (ctrl && e.key === Qt.Key_N)) {
                                if (win.results.length > 0) win.selected = (win.selected + 1) % win.results.length
                                e.accepted = true; return
                            }
                            if (e.key === Qt.Key_Up || (ctrl && e.key === Qt.Key_P)) {
                                if (win.results.length > 0) win.selected = (win.selected - 1 + win.results.length) % win.results.length
                                e.accepted = true; return
                            }
                            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                                if (win.currentItem && win.currentItem.kind === "calc" && shift) {
                                    const val = String(win.currentItem.value || "")
                                    input.text = "=" + val + " "
                                    input.cursorPosition = input.text.length
                                    e.accepted = true; return
                                }
                                win.activateItem(win.selected, {
                                    keepOpen: ctrl,
                                    directPaste: shift && (win.isClipMode || win.isEmojiMode || (win.currentItem && win.currentItem.kind === "snippet")),
                                    inTerminal: shift && !win.isClipMode && !win.isEmojiMode
                                })
                                e.accepted = true; return
                            }
                            if (ctrl && win.currentItem) {
                                const cur = win.currentItem
                                if (e.key === Qt.Key_Space && cur.kind === "clip") { Clipboard.toggleStack(cur.id); e.accepted = true }
                                else if (e.key === Qt.Key_S && cur.kind === "clip") { Clipboard.toggleFavorite(cur.id); e.accepted = true }
                                else if (e.key === Qt.Key_L && cur.kind === "clip") { win.openPwModal(cur.locked ? (cur.unlocked ? "removelock" : "unlock") : "set", cur.id); e.accepted = true }
                                else if (e.key === Qt.Key_E && win.isClipMode) { clipPrev.toggleEdit(); e.accepted = true }
                                else if (e.key === Qt.Key_T && win.isClipMode) { clipPrev.toggleTag(); e.accepted = true }
                                else if (e.key === Qt.Key_M && cur.kind === "clip") { if (Clipboard.diffMarkId >= 0 && Clipboard.diffMarkId !== cur.id) clipPrev.toggleDiff(); else Clipboard.toggleDiffMark(cur.id); e.accepted = true }
                                else if (e.key === Qt.Key_R && win.isClipMode && cur.kind === "clip") { if (cur.isImage) Clipboard.runOcr(cur.id, null); else clipPrev.toggleQr(); e.accepted = true }
                                else if (e.key === Qt.Key_O && cur.kind === "clip" && cur.isUrl && cur.unlocked && cur.text) { Clipboard.openUrl(cur.text); ShellState.closePanel(); e.accepted = true }
                                else if (e.key === Qt.Key_D) {
                                    if (cur.kind === "clip") Clipboard.removeEntry(cur.id)
                                    else if (cur.kind === "window") Compositor.closeToplevel(cur.toplevel)
                                    e.accepted = true
                                } else if (win.isClipMode && e.key >= Qt.Key_1 && e.key <= Qt.Key_8) {
                                    const fd = win.clipFilterDefs[e.key - Qt.Key_1]
                                    if (fd) { win.clipFilter = fd.id; win.selected = 0; win.rebuild() }
                                    e.accepted = true
                                }
                            }
                        }
                    }

                    Text {
                        visible: input.text.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "×"
                        color: Theme.uiTextSub; font.pixelSize: 16; font.bold: true
                        MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: win.setQuickMode("") }
                    }
                }
            }

            // ---- 2) MODE CHIPS OR CLIPBOARD FILTER CHIPS ----
            Flickable {
                id: chipStrip
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: searchBar.bottom; anchors.topMargin: 8
                height: 26
                contentWidth: chipRow.implicitWidth
                clip: true

                Row {
                    id: chipRow
                    spacing: 5

                    // Clipboard Studio filter + tag chips
                    Repeater {
                        model: win.isClipMode ? win.clipFilterDefs : []
                        Rectangle {
                            required property var modelData
                            readonly property bool act: win.clipFilter === modelData.id
                            height: 24; width: cfLbl.implicitWidth + 14
                            radius: Theme.chromeIsSlanted ? 0 : 5
                            color: act ? Theme.gold : Theme.surfaceDeep
                            border.color: act ? Theme.ink : Theme.gridLine; border.width: 1
                            Text { id: cfLbl; anchors.centerIn: parent; text: modelData.label; color: act ? Theme.onSecondary : Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: act }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { win.clipFilter = modelData.id; win.selected = 0; win.rebuild(); input.forceActiveFocus() } }
                        }
                    }
                    Repeater {
                        model: win.isClipMode ? Clipboard.allTags() : []
                        Rectangle {
                            required property string modelData
                            readonly property bool act: win.clipFilter === ("tag:" + modelData)
                            height: 24; width: tgLbl.implicitWidth + 14
                            radius: Theme.chromeIsSlanted ? 0 : 5
                            color: act ? Theme.cyan : Theme.tagFill
                            border.color: act ? Theme.ink : Theme.cyan; border.width: 1
                            Text { id: tgLbl; anchors.centerIn: parent; text: "#" + modelData; color: act ? Theme.ink : Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { win.clipFilter = act ? "all" : ("tag:" + modelData); win.selected = 0; win.rebuild(); input.forceActiveFocus() } }
                        }
                    }

                    // Spotlight mode chips
                    Repeater {
                        model: !win.isClipMode ? SpotlightEngine.modes : []
                        Rectangle {
                            required property var modelData
                            readonly property bool act: win.mode === modelData.id
                            height: 24; width: smLbl.implicitWidth + 14
                            radius: Theme.chromeIsSlanted ? 0 : 5
                            color: act ? Theme.blue : Theme.surfaceDeep
                            border.color: act ? Theme.gold : Theme.gridLine; border.width: 1
                            Text { id: smLbl; anchors.centerIn: parent; text: modelData.label; color: act ? Theme.onAccent : Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: act }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.setQuickMode(modelData.prefix) }
                        }
                    }
                }
            }

            // ---- 3) MAIN BODY STAGE ----
            Item {
                id: stage
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: chipStrip.bottom; anchors.topMargin: 8
                anchors.bottom: footerBar.top; anchors.bottomMargin: 8

                // Mode B: Two-Pane Clipboard & Vault Studio
                Row {
                    visible: win.isClipMode
                    anchors.fill: parent
                    spacing: 10

                    ClipboardListPane {
                        width: Math.floor((parent.width - 10) * 0.54)
                        height: parent.height
                        items: win.isClipMode ? win.results : []
                        selectedIndex: win.selected
                        onRowHovered: (i) => win.selected = i
                        onRowClicked: (i, dp) => win.activateItem(i, { directPaste: dp })
                        onRequestLock: (id, m) => win.openPwModal(m, id)
                        onRequestEdit: (id) => {
                            for (let i = 0; i < win.results.length; i++) {
                                if (win.results[i].id === id) { win.selected = i; break }
                            }
                            clipPrev.toggleEdit()
                        }
                    }

                    ClipboardPreviewPane {
                        id: clipPrev
                        width: Math.floor((parent.width - 10) * 0.46)
                        height: parent.height
                        item: win.isClipMode ? win.currentItem : null
                        onRequestPwModal: (k, tid) => win.openPwModal(k, tid)
                    }
                }

                // Mode C: Visual Emoji & Kaomoji Grid
                EmojiGridPane {
                    visible: win.isEmojiMode
                    anchors.fill: parent
                    items: win.isEmojiMode ? win.results : []
                    selectedIndex: win.selected
                    isKaomoji: win.mode === "kaomoji"
                    onItemHovered: (i) => win.selected = i
                    onItemActivated: (i, dp) => win.activateItem(i, { directPaste: dp })
                }

                // Mode A: Airy Smart Spotlight List (+ optional Ctrl+Y Quick Look)
                Row {
                    visible: !win.isClipMode && !win.isEmojiMode
                    anchors.fill: parent
                    spacing: 10

                    ListView {
                        id: spotList
                        width: win.quickLookOpen ? Math.floor((parent.width - 10) * 0.56) : parent.width
                        height: parent.height
                        clip: true
                        spacing: 4
                        model: (!win.isClipMode && !win.isEmojiMode) ? win.results : []
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            id: sr
                            required property var modelData
                            required property int index
                            readonly property bool sel: sr.index === win.selected || srM.containsMouse
                            width: spotList.width
                            height: 48
                            radius: Theme.chromeIsSlanted ? 0 : 6
                            color: sr.sel ? Qt.alpha(Theme.blue, 0.36) : Theme.surfaceDeep
                            border.color: sr.sel ? Theme.gold : Theme.gridLine
                            border.width: sr.sel ? 1.5 : 1

                            Rectangle {
                                visible: sr.sel
                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                width: 3; color: Theme.gold
                            }

                            Row {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 10; spacing: 10

                                // Lead icon / swatch
                                Item {
                                    width: 28; height: 28; anchors.verticalCenter: parent.verticalCenter
                                    IconImage {
                                        visible: !!(sr.modelData.icon) && (sr.modelData.kind === "app" || sr.modelData.kind === "window")
                                        anchors.centerIn: parent
                                        source: (sr.modelData.icon && (sr.modelData.kind === "app" || sr.modelData.kind === "window")) ? SpotlightEngine.iconSource(sr.modelData.icon) : ""
                                        implicitSize: 24
                                    }
                                    Rectangle {
                                        visible: !!(sr.modelData.colorHex)
                                        anchors.centerIn: parent
                                        width: 24; height: 24; radius: 5
                                        color: sr.modelData.colorHex || "transparent"
                                        border.color: Theme.white; border.width: 1.5
                                    }
                                    PixelIcon {
                                        visible: !sr.modelData.colorHex && !(sr.modelData.icon && (sr.modelData.kind === "app" || sr.modelData.kind === "window"))
                                        anchors.centerIn: parent
                                        kind: sr.modelData.kind === "calc" ? "ring" : (sr.modelData.kind === "file" ? "note" : (sr.modelData.icon || "star"))
                                        size: 20
                                    }
                                }

                                Column {
                                    width: Math.max(60, parent.width - 140)
                                    anchors.verticalCenter: parent.verticalCenter; spacing: 1
                                    Text {
                                        width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                                        text: String(sr.modelData.name || "")
                                        color: sr.modelData.kind === "calc" ? Theme.gold : Theme.uiText
                                        font.family: Theme.uiMonoFamily
                                        font.pixelSize: sr.modelData.kind === "calc" ? 15 : 13
                                        font.bold: sr.sel || sr.modelData.kind === "calc"
                                    }
                                    Text {
                                        visible: !!(sr.modelData.sub)
                                        width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                                        text: String(sr.modelData.sub || "")
                                        color: Theme.uiTextSub
                                        font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                    }
                                }

                                // Live toggle pill or context badge
                                Rectangle {
                                    visible: sr.modelData.toggleOn !== undefined || !!(sr.modelData.badge)
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: 20
                                    width: bLbl.implicitWidth + 12
                                    radius: Theme.chromeIsSlanted ? 0 : 4
                                    color: sr.modelData.toggleOn === true ? Theme.green
                                        : (sr.modelData.toggleOn === false ? Theme.track : Theme.tagFill)
                                    border.color: sr.modelData.badge ? Theme.cyan : Theme.ink; border.width: 1
                                    Text {
                                        id: bLbl; anchors.centerIn: parent
                                        text: sr.modelData.toggleOn !== undefined ? (sr.modelData.toggleOn ? "ON" : "OFF") : String(sr.modelData.badge || "")
                                        color: sr.modelData.toggleOn === true ? Theme.onSuccess : Theme.uiText
                                        font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                                    }
                                }
                            }

                            MouseArea {
                                id: srM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onEntered: win.selected = sr.index
                                onClicked: (m) => win.activateItem(sr.index, { keepOpen: !!(m.modifiers & Qt.ControlModifier), inTerminal: !!(m.modifiers & Qt.ShiftModifier) })
                            }
                        }
                    }

                    SpotlightQuickLook {
                        visible: win.quickLookOpen
                        width: Math.floor((parent.width - 10) * 0.44)
                        height: parent.height
                        item: win.quickLookOpen ? win.currentItem : null
                    }
                }

                // Empty state
                Text {
                    visible: win.results.length === 0
                    anchors.centerIn: parent
                    text: win.mode === "files" ? (SpotlightEngine.fileBusy ? "Searching files..." : "Type to search files via fd.")
                        : (win.mode === "calc" ? "Try: 15% off 240, 2h 35m in min, 1920x1080 aspect, time in tokyo"
                        : "No matches found.")
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily; font.pixelSize: 12
                }
            }

            // ---- 4) FOOTER HINT BAR + PASTE STACK ----
            SpotlightFooterBar {
                id: footerBar
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                mode: win.mode
                currentItem: win.currentItem
                quickLookOpen: win.quickLookOpen
            }

            // ---- Vault Password Modal ----
            SpotlightPasswordModal {
                id: pwBarWrap
                visible: win.pwModalOpen
                anchors.centerIn: parent
                width: Math.min(420, parent.width - 40)
                height: 112
                z: 80
                kind: win.pwModalKind
                errorText: win.pwError
                shakeX: win.pwShakeX
                onSubmitted: (pw) => win.submitPwModal(pw)
                onCancelled: win.closePwModal()
            }

            // ---- Ctrl+K Universal Action Panel ----
            SpotlightActionPanel {
                z: 90
                anchors.right: parent.right
                anchors.bottom: footerBar.top
                anchors.bottomMargin: 6
                open: win.actionPanelOpen
                actions: win.actionPanelOpen ? SpotlightEngine.buildActions(win.currentItem) : []
                onClosed: { win.actionPanelOpen = false; input.forceActiveFocus() }
            }
        }
    }
}
