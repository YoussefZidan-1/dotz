import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services
import "launcher"

// Sonic Mania Mode-Adaptive Smart Spotlight & Two-Pane Clipboard Studio:
//   - Full expressive Mania chrome (ManiaHeader ribbon, lagging offset shadow,
//     Slant search bar & rows, 3D CutoutText pop springs, ManiaButton CLR,
//     ManiaScrollBar, arcade entrance & ListView OutBack transitions)
//   - Mode A: Centered Smart Spotlight (760px, widens for Ctrl+Y Quick Look)
//   - Mode B: Two-pane Clipboard & Vault Studio (1080x580 clamped on 720p)
//   - Mode C: Virtualized Emoji Grid (with Recent row) & Kaomoji chip grid
// Zero Canvas FBOs, zero scroll stagger timers, URI-safe file:// URLs, full keyboard map.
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
    property bool _kbNavActive: false
    property bool suppressRowStagger: false
    property bool _initialRevealDone: false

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
        if (win.isClipMode) return Math.min(1080, Math.max(680, win.screenW - 44))
        if (win.isEmojiMode) return Math.min(840, Math.max(560, win.screenW - 60))
        if (win.quickLookOpen) return Math.min(1000, Math.max(660, win.screenW - 44))
        return Math.min(780, Math.max(500, win.screenW - 60))
    }
    readonly property real rowH: 60
    readonly property int maxVisibleRows: Math.max(Config.spotlightMinVisibleRows, Math.min(Config.spotlightMaxVisibleRows, Math.floor((win.screenH - 300) / (rowH + 10))))
    readonly property real targetStageH: {
        if (win.isClipMode) return Math.min(440, Math.max(320, win.screenH - 280))
        if (win.isEmojiMode) return Math.min(340, Math.max(260, win.screenH - 300))
        if (win.results.length === 0) return 118
        const n = Math.min(win.maxVisibleRows, win.results.length)
        return Math.max(win.quickLookOpen ? 300 : 0, n * rowH + Math.max(0, n - 1) * 10 + 34)
    }

    readonly property var clipFilterDefs: [
        { id: "all", label: "ALL" },
        { id: "img", label: "IMG" },
        { id: "link", label: "LINKS" },
        { id: "code", label: "CODE" },
        { id: "color", label: "COLORS" },
        { id: "jwt", label: "JWT" },
        { id: "secret", label: "SECRETS" },
        { id: "fav", label: "★ FAVS" }
    ]

    readonly property string countLabel: {
        if (win.flashMsg.length > 0) return win.flashMsg
        if (win.mode === "calc") return "CALC"
        if (win.mode === "emoji" || win.mode === "kaomoji") return win.results.length + " MATCH" + (win.results.length === 1 ? "" : "ES")
        if (win.mode === "fav") return win.results.length + " FAVS"
        if (win.mode === "clipboard") return win.results.length + " SAVED"
        if (win.mode === "cmd") return win.results.length + " CMDS"
        if (win.mode === "files") return SpotlightEngine.fileBusy ? "SEARCHING" : (win.results.length + " FILES")
        if (win.mode === "windows") return win.results.length + " OPEN"
        return win.results.length + " ITEMS"
    }

    function quietRebuild() { quietRebuildTimer.restart() }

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
        pwBarWrap.clear()
        win.pwModalOpen = true
        pwFocusTimer.restart()
    }

    function closePwModal() {
        win.pwModalOpen = false
        win.pwModalTargetId = -1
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
        win._initialRevealDone = false
        win.suppressRowStagger = false
        initialRevealTimer.restart()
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
        if (win.mode === "emoji" || win.mode === "kaomoji") emojiSearchDebounce.restart()
        else win.rebuild()
    }

    onSelectedChanged: {
        if (!win.isClipMode && !win.isEmojiMode && win.results.length > 0) {
            spotList.positionViewAtIndex(win.selected, ListView.Contain)
        }
    }

    onShownChanged: {
        if (shown) win.triggerOpen()
        else {
            ShellState.launcherPrefix = ""
            win.entered = false
            win.pwModalOpen = false
            win.actionPanelOpen = false
            Clipboard.lockAll()
            closeTimer.restart()
        }
    }

    Component.onCompleted: {
        win.rebuild()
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
        function onUnlockVersionChanged() { if (win.isClipMode) win.quietRebuild() }
        function onMetaVersionChanged() { if (win.isClipMode) win.quietRebuild() }
    }
    Connections {
        target: Clipboard.model
        function onCountChanged() { if (win.isClipMode) win.quietRebuild() }
        function onDataChanged() { if (win.isClipMode) win.quietRebuild() }
    }

    Timer { id: initialRevealTimer; interval: 350; onTriggered: win._initialRevealDone = true }
    Timer { id: staggerResetTimer; interval: 80; onTriggered: win.suppressRowStagger = false }
    Timer {
        id: quietRebuildTimer
        interval: 30
        onTriggered: {
            win.suppressRowStagger = true
            win.rebuild()
            staggerResetTimer.restart()
        }
    }
    Timer { id: emojiSearchDebounce; interval: 60; onTriggered: { win.selected = 0; win.rebuild() } }
    Timer { id: closeTimer; interval: 340; onTriggered: if (!win.shown) win.keepOpen = false }
    Timer { id: focusTimer; interval: 30; onTriggered: if (win.visible && !win.pwModalOpen) input.forceActiveFocus() }
    Timer { id: pwFocusTimer; interval: 25; onTriggered: pwBarWrap.focusInput() }
    Timer { id: flashTimer; interval: 900; onTriggered: win.flashMsg = "" }

    SequentialAnimation {
        id: pwShakeAnim
        NumberAnimation { target: win; property: "pwShakeX"; to: -12; duration: 42 }
        NumberAnimation { target: win; property: "pwShakeX"; to: 12; duration: 46 }
        NumberAnimation { target: win; property: "pwShakeX"; to: -8; duration: 42 }
        NumberAnimation { target: win; property: "pwShakeX"; to: 5; duration: 40 }
        NumberAnimation { target: win; property: "pwShakeX"; to: 0; duration: 45 }
    }

    // Backdrop scrim
    Rectangle {
        anchors.fill: parent
        color: Theme.dim
        opacity: win.entered ? 0.50 : 0.0
        Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 165; easing.type: Easing.OutCubic } }
        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (win.actionPanelOpen) { win.actionPanelOpen = false; input.forceActiveFocus() }
                else if (win.pwModalOpen) win.closePwModal()
                else ShellState.closePanel()
            }
        }
    }

    // Centered-upper expressive Mania Spotlight container
    Item {
        id: spot
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(Math.max(46, Math.min(win.screenH * 0.14, (win.screenH - bodyRect.height - 28) * 0.34))) + (win.entered ? 0 : -44)
        width: win.targetW
        height: bodyRect.height + 28
        scale: win.entered ? 1.0 : 0.90
        opacity: win.entered ? 1.0 : 0.0
        transformOrigin: Item.Top

        Behavior on width { enabled: !Config.reducedMotion; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on y { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.36; mass: 0.62 } }
        Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.35; mass: 0.60 } }
        Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 165; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent }

        // Iconic lagging offset shadow
        Rectangle {
            visible: Theme.chromeHasHardShadow
            x: win.entered ? 8 : 20
            y: 28 + (win.entered ? 8 : 24)
            width: bodyRect.width
            height: bodyRect.height
            color: win.mode === "fav" ? Theme.gold : (win.results.length > 0 ? Theme.crimson : Theme.ink)
            border.color: Theme.ink
            border.width: 3

            Behavior on x { enabled: !Config.reducedMotion; SpringAnimation { spring: 3.0; damping: 0.42; mass: 1.08 } }
            Behavior on y { enabled: !Config.reducedMotion; SpringAnimation { spring: 3.0; damping: 0.42; mass: 1.08 } }
            Behavior on color { enabled: !Config.reducedMotion; ColorAnimation { duration: 180 } }
        }

        // Main golden-yellow Mania shell
        Rectangle {
            id: bodyRect
            y: 28
            width: spot.width
            height: 158 + (win.pwModalOpen ? 64 : 0) + stage.height
            color: Theme.canvas
            border.color: Theme.ink
            border.width: 4
            clip: false

            // Dynamic cobalt hexagonal Mania ribbon header
            ManiaHeader {
                anchors.horizontalCenter: parent.horizontalCenter
                y: -30
                text: win.headerLabel
                minRibbonWidth: 0
                maxRibbonWidth: spot.width - 130
                fontSize: 22
                ribbonHeight: 26
                pointSize: 16
                trimThickness: 5
                sidePadding: 20
                toothCount: 4
            }

            // Top-right Slant count pill with 3D CutoutText
            Slant {
                anchors.right: parent.right
                anchors.rightMargin: 16
                y: -14
                width: countTxt.implicitWidth + 24
                height: 22
                slant: 6
                fill: win.flashMsg.length > 0 ? Theme.green : Theme.ink
                borderColor: win.flashMsg.length > 0 ? Theme.ink : Theme.gold
                borderWidth: 1.5
                shadowVisible: false

                CutoutText {
                    id: countTxt
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -1
                    text: win.countLabel
                    color: win.flashMsg.length > 0 ? Theme.ink : Theme.gold
                    outlineColor: Theme.ink
                    shadowColor: Theme.ink
                    outlineWidth: win.flashMsg.length > 0 ? 0 : 1.5
                    shadowX: 1
                    shadowY: 1
                    shadowSteps: win.flashMsg.length > 0 ? 0 : 1
                    font.family: Theme.logoFamily
                    font.pixelSize: 11
                }
            }

            // ---------------- 1) SLANT SEARCH BAR ----------------
            Slant {
                id: searchBox
                x: 18
                y: 22
                width: parent.width - 36
                height: 52
                slant: 14
                fill: Theme.ink
                shadowVisible: true
                shadowColor: input.activeFocus ? Theme.crimson : Theme.blue
                shadowX: 5
                shadowY: 5
                padLeft: 16
                padRight: 12

                Item {
                    anchors.fill: parent

                    PixelIcon {
                        id: promptIcon
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        kind: win.mode === "emoji" || win.mode === "fav" ? "star" : (win.mode === "clipboard" || win.mode === "snippets" ? "clipboard" : (win.mode === "cmd" ? "power" : "ring"))
                        size: 26
                        color: win.mode === "calc" ? Theme.green : Theme.gold
                        accentColor: win.mode === "calc" ? Theme.greenDeep : Theme.goldDeep
                    }

                    TextInput {
                        id: input
                        anchors.left: promptIcon.right
                        anchors.leftMargin: 12
                        anchors.right: clearBtn.visible ? clearBtn.left : parent.right
                        anchors.rightMargin: clearBtn.visible ? 10 : 4
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.white
                        selectionColor: Theme.gold
                        selectedTextColor: Theme.ink
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 18
                        font.bold: true
                        clip: true
                        selectByMouse: true

                        onTextChanged: win.query = text
                        Keys.onPressed: (e) => {
                            const ctrl = !!(e.modifiers & Qt.ControlModifier)
                            const shift = !!(e.modifiers & Qt.ShiftModifier)
                            const alt = !!(e.modifiers & Qt.AltModifier)

                            if (e.key === Qt.Key_Escape) {
                                if (win.actionPanelOpen) { win.actionPanelOpen = false; input.forceActiveFocus() }
                                else if (win.pwModalOpen) win.closePwModal()
                                else if (win.isClipMode && clipPrevLoader.item && (clipPrevLoader.item.editMode || clipPrevLoader.item.tagMode || clipPrevLoader.item.diffMode || clipPrevLoader.item.qrPath)) {
                                    clipPrevLoader.item.editMode = false; clipPrevLoader.item.tagMode = false; clipPrevLoader.item.diffMode = false; clipPrevLoader.item.qrPath = ""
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
                                win._kbNavActive = true
                                if (win.results.length > 0) win.selected = (win.selected + 1) % win.results.length
                                e.accepted = true; return
                            }
                            if (e.key === Qt.Key_Up || (ctrl && e.key === Qt.Key_P)) {
                                win._kbNavActive = true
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
                                else if (e.key === Qt.Key_E && win.isClipMode && clipPrevLoader.item) { clipPrevLoader.item.toggleEdit(); e.accepted = true }
                                else if (e.key === Qt.Key_T && win.isClipMode && clipPrevLoader.item) { clipPrevLoader.item.toggleTag(); e.accepted = true }
                                else if (e.key === Qt.Key_M && cur.kind === "clip") { if (Clipboard.diffMarkId >= 0 && Clipboard.diffMarkId !== cur.id && clipPrevLoader.item) clipPrevLoader.item.toggleDiff(); else Clipboard.toggleDiffMark(cur.id); e.accepted = true }
                                else if (e.key === Qt.Key_R && win.isClipMode && cur.kind === "clip") { if (cur.isImage) Clipboard.runOcr(cur.id, null); else if (clipPrevLoader.item) clipPrevLoader.item.toggleQr(); e.accepted = true }
                                else if (e.key === Qt.Key_O && cur.kind === "clip" && cur.isUrl && cur.unlocked && cur.text) { Clipboard.openUrl(cur.text); ShellState.closePanel(); e.accepted = true }
                                else if (e.key === Qt.Key_D) {
                                    if (cur.kind === "clip") Clipboard.removeEntry(cur.id)
                                    else if (cur.kind === "window") Compositor.closeToplevel(cur.toplevel)
                                    e.accepted = true
                                } else if (win.isClipMode && e.key >= Qt.Key_1 && e.key <= Qt.Key_8) {
                                    const fd = win.clipFilterDefs[e.key - Qt.Key_1]
                                    if (fd) { win.clipFilter = fd.id; win.selected = 0; win.quietRebuild() }
                                    e.accepted = true
                                }
                            }
                        }
                    }

                    Text {
                        visible: input.text.length === 0
                        anchors.left: input.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Search apps, @win, f files, =math, :emoji, clip, >cmd, !g"
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 13
                        color: Theme.muted
                        opacity: 0.65
                        elide: Text.ElideRight
                        width: input.width
                    }

                    ManiaButton {
                        id: clearBtn
                        visible: input.text.length > 0
                        width: visible ? implicitWidth : 0
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: "CLR"
                        danger: true
                        fontSize: 12
                        barHeight: 22
                        popRoom: 10
                        minWidth: 52
                        hPadding: 8
                        slant: 7
                        shadowSize: 3
                        onClicked: win.setQuickMode("")
                    }
                }
            }

            // ---------------- INLINE PASSWORD MODAL ----------------
            SpotlightPasswordModal {
                id: pwBarWrap
                visible: win.pwModalOpen
                x: 18
                y: 84
                width: parent.width - 36
                height: 54
                kind: win.pwModalKind
                errorText: win.pwError
                shakeX: win.pwShakeX
                onSubmitted: (pw) => win.submitPwModal(pw)
                onCancelled: win.closePwModal()
            }

            // ---------------- 2) SLANT MODE / CLIP FILTER + TAG CHIPS ----------------
            Flickable {
                id: chipStrip
                x: 18
                y: win.pwModalOpen ? 148 : 84
                width: parent.width - 36
                height: 26
                contentWidth: chipRow.implicitWidth
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: chipRow
                    spacing: 6

                    // Clipboard Studio filter chips
                    Repeater {
                        model: win.isClipMode ? win.clipFilterDefs : []
                        Slant {
                            required property var modelData
                            readonly property bool active: win.clipFilter === modelData.id
                            width: cfLbl.implicitWidth + 18
                            height: 22
                            slant: 6
                            fill: active ? Theme.crimson : (cfm.containsMouse ? Theme.blue : Theme.ink)
                            borderColor: active ? Theme.gold : (cfm.containsMouse ? Theme.gold : Theme.ink)
                            borderWidth: 1.5
                            shadowVisible: false

                            Text {
                                id: cfLbl
                                anchors.centerIn: parent
                                text: modelData.label
                                color: active || cfm.containsMouse ? Theme.gold : Theme.white
                                font.family: Theme.monoFamily
                                font.pixelSize: 10
                                font.bold: true
                            }
                            MouseArea {
                                id: cfm
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    win.clipFilter = modelData.id
                                    win.selected = 0
                                    win.quietRebuild()
                                    input.forceActiveFocus()
                                }
                            }
                        }
                    }

                    // Clipboard #tag chips
                    Repeater {
                        model: {
                            void Clipboard.metaVersion
                            return win.isClipMode ? Clipboard.allTags() : []
                        }
                        Slant {
                            required property string modelData
                            readonly property bool active: win.clipFilter === ("tag:" + modelData)
                            width: tgLbl.implicitWidth + 18
                            height: 22
                            slant: 6
                            fill: active ? Theme.gold : (tgm.containsMouse ? Theme.cyan : Theme.tagFill)
                            borderColor: Theme.ink
                            borderWidth: 1.5
                            shadowVisible: false

                            Text {
                                id: tgLbl
                                anchors.centerIn: parent
                                text: "#" + modelData.toUpperCase()
                                color: active || tgm.containsMouse ? Theme.ink : Theme.white
                                font.family: Theme.monoFamily
                                font.pixelSize: 10
                                font.bold: true
                            }
                            MouseArea {
                                id: tgm
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    win.clipFilter = active ? "all" : ("tag:" + modelData)
                                    win.selected = 0
                                    win.quietRebuild()
                                    input.forceActiveFocus()
                                }
                            }
                        }
                    }

                    // Spotlight mode chips
                    Repeater {
                        model: !win.isClipMode ? SpotlightEngine.modes : []
                        Slant {
                            required property var modelData
                            readonly property bool active: win.mode === modelData.id
                            width: smLbl.implicitWidth + 18
                            height: 22
                            slant: 6
                            fill: active ? Theme.crimson : (smm.containsMouse ? Theme.blue : Theme.ink)
                            borderColor: active ? Theme.gold : (smm.containsMouse ? Theme.gold : Theme.ink)
                            borderWidth: 1.5
                            shadowVisible: false

                            Text {
                                id: smLbl
                                anchors.centerIn: parent
                                text: String(modelData.label || "").toUpperCase()
                                color: active || smm.containsMouse ? Theme.gold : Theme.white
                                font.family: Theme.monoFamily
                                font.pixelSize: 10
                                font.bold: true
                            }
                            MouseArea {
                                id: smm
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.setQuickMode(modelData.prefix)
                            }
                        }
                    }
                }
            }

            // Crisp ink divider bar
            Rectangle {
                x: 16
                y: chipStrip.y + chipStrip.height + 6
                width: parent.width - 32
                height: 3
                color: Theme.ink
            }

            // ---------------- 3) MAIN STAGE ----------------
            Item {
                id: stage
                x: 16
                y: chipStrip.y + chipStrip.height + 12
                width: parent.width - 32
                height: win.targetStageH
                clip: true

                Behavior on height {
                    enabled: !Config.reducedMotion
                    NumberAnimation { duration: 210; easing.type: Easing.OutCubic }
                }

                // Mode B: Two-Pane Clipboard & Vault Studio (hidden when empty so Empty State never overlaps!)
                Row {
                    visible: win.isClipMode && win.results.length > 0
                    anchors.fill: parent
                    spacing: 10

                    ClipboardListPane {
                        width: Config.clipboardPreviewPane ? Math.floor((parent.width - 10) * 0.56) : parent.width
                        height: parent.height
                        items: win.isClipMode ? win.results : []
                        selectedIndex: win.selected
                        suppressStagger: win.suppressRowStagger || win._initialRevealDone
                        onRowHovered: (i) => { if (!win._kbNavActive) win.selected = i }
                        onRowClicked: (i, dp) => win.activateItem(i, { directPaste: dp })
                        onRequestLock: (id, m) => win.openPwModal(m, id)
                        onRequestEdit: (id) => {
                            for (let i = 0; i < win.results.length; i++) {
                                if (win.results[i].id === id) { win.selected = i; break }
                            }
                            if (clipPrevLoader.item) clipPrevLoader.item.toggleEdit()
                        }
                    }

                    Loader {
                        id: clipPrevLoader
                        active: win.isClipMode && Config.clipboardPreviewPane
                        visible: active
                        width: Math.floor((parent.width - 10) * 0.44)
                        height: parent.height
                        sourceComponent: Component {
                            ClipboardPreviewPane {
                                item: win.isClipMode ? win.currentItem : null
                                onRequestPwModal: (k, tid) => win.openPwModal(k, tid)
                            }
                        }
                    }
                }

                // Mode C: Visual Emoji & Kaomoji Grid
                EmojiGridPane {
                    visible: win.isEmojiMode && win.results.length > 0
                    anchors.fill: parent
                    items: win.isEmojiMode ? win.results : []
                    selectedIndex: win.selected
                    isKaomoji: win.mode === "kaomoji"
                    onItemHovered: (i) => win.selected = i
                    onItemActivated: (i, dp) => win.activateItem(i, { directPaste: dp })
                }

                // Mode A: Expressive Mania Spotlight List (+ optional Ctrl+Y Quick Look)
                Row {
                    visible: !win.isClipMode && !win.isEmojiMode && win.results.length > 0
                    anchors.fill: parent
                    spacing: 10

                    Item {
                        width: win.quickLookOpen ? Math.floor((parent.width - 10) * 0.56) : parent.width
                        height: parent.height

                        ManiaScrollBar { flick: spotList }

                        ListView {
                            id: spotList
                            anchors.fill: parent
                            clip: true
                            spacing: 10
                            model: (!win.isClipMode && !win.isEmojiMode) ? win.results : []
                            currentIndex: win.selected
                            cacheBuffer: 80
                            boundsBehavior: Flickable.StopAtBounds
                            header: Item { height: 14 }
                            footer: Item { height: 6 }

                            add: Transition {
                                ParallelAnimation {
                                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
                                    NumberAnimation { property: "scale"; from: 0.94; to: 1.0; duration: 190; easing.type: Easing.OutBack; easing.overshoot: 1.25 }
                                }
                            }
                            displaced: Transition {
                                NumberAnimation { property: "y"; duration: 180; easing.type: Easing.OutCubic }
                            }

                            delegate: Item {
                                id: srWrap
                                required property var modelData
                                required property int index
                                readonly property bool elevated: srWrap.index === win.selected || srM.containsMouse
                                width: spotList.width
                                height: 60

                                property bool rowShown: Config.reducedMotion || win.suppressRowStagger || win._initialRevealDone
                                Timer {
                                    interval: Math.min(srWrap.index, 6) * 26
                                    running: !Config.reducedMotion && !win.suppressRowStagger && !win._initialRevealDone && !srWrap.rowShown
                                    onTriggered: srWrap.rowShown = true
                                }

                                opacity: rowShown ? 1.0 : 0.0
                                transform: Translate {
                                    x: srWrap.rowShown ? 0 : -24
                                    Behavior on x {
                                        enabled: !Config.reducedMotion
                                        NumberAnimation { duration: 210; easing.type: Easing.OutCubic }
                                    }
                                }
                                Behavior on opacity {
                                    enabled: !Config.reducedMotion
                                    NumberAnimation { duration: 165; easing.type: Easing.OutCubic }
                                }

                                Slant {
                                    id: itemBar
                                    x: srWrap.elevated ? 10 : 2
                                    anchors.bottom: parent.bottom
                                    width: srWrap.width - 20
                                    height: 40
                                    slant: 14
                                    fill: srWrap.modelData.kind === "calc" ? Theme.blue : (srWrap.elevated ? Theme.blue : Theme.ink)
                                    borderColor: srWrap.modelData.kind === "calc" ? Theme.gold : (srWrap.elevated ? Theme.gold : Theme.ink)
                                    borderWidth: (srWrap.elevated || srWrap.modelData.kind === "calc") ? 2.5 : 0
                                    shadowVisible: srWrap.elevated || srWrap.modelData.kind === "calc"
                                    shadowColor: srWrap.modelData.kind === "calc" ? Theme.green : Theme.crimson
                                    shadowX: 5
                                    shadowY: 5
                                    lift: srWrap.elevated ? 2 : 0
                                    padLeft: 14
                                    padRight: 12

                                    Behavior on x { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.36 } }

                                    // Lead icon / swatch
                                    Item {
                                        id: leadSlot
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 30
                                        height: 30

                                        IconImage {
                                            visible: !!(srWrap.modelData.icon) && (srWrap.modelData.kind === "app" || srWrap.modelData.kind === "window")
                                            anchors.centerIn: parent
                                            source: (srWrap.modelData.icon && (srWrap.modelData.kind === "app" || srWrap.modelData.kind === "window")) ? SpotlightEngine.iconSource(srWrap.modelData.icon) : ""
                                            implicitSize: 26
                                        }
                                        Rectangle {
                                            visible: !!(srWrap.modelData.colorHex)
                                            anchors.centerIn: parent
                                            width: 26; height: 26; radius: 5
                                            color: srWrap.modelData.colorHex || "transparent"
                                            border.color: Theme.white; border.width: 2
                                        }
                                        PixelIcon {
                                            visible: !srWrap.modelData.colorHex && !(srWrap.modelData.icon && (srWrap.modelData.kind === "app" || srWrap.modelData.kind === "window"))
                                            anchors.centerIn: parent
                                            kind: srWrap.modelData.kind === "calc" ? "ring" : (srWrap.modelData.kind === "file" ? "clipboard" : (srWrap.modelData.icon || "star"))
                                            size: 24
                                            color: srWrap.modelData.kind === "calc" ? Theme.gold : Theme.cyan
                                            accentColor: srWrap.modelData.kind === "calc" ? Theme.goldDeep : Theme.blue
                                        }
                                    }

                                    // Subtitle
                                    Text {
                                        visible: !!(srWrap.modelData.sub && String(srWrap.modelData.sub).length > 0)
                                        anchors.left: leadSlot.right
                                        anchors.leftMargin: 12
                                        anchors.right: badgeSlot.left
                                        anchors.rightMargin: 10
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 4
                                        text: String(srWrap.modelData.sub || "")
                                        elide: Text.ElideRight
                                        font.family: Theme.bodyFamily
                                        font.pixelSize: 11
                                        color: srWrap.elevated ? Theme.gold : Theme.muted
                                        opacity: srWrap.elevated ? 0.96 : 0.78
                                        textFormat: Text.PlainText
                                    }

                                    // Expressive 3D CutoutText Title with spring pop!
                                    CutoutText {
                                        readonly property bool hasSub: !!(srWrap.modelData.sub && String(srWrap.modelData.sub).length > 0)
                                        anchors.left: leadSlot.right
                                        anchors.leftMargin: 11
                                        anchors.right: badgeSlot.left
                                        anchors.rightMargin: 10
                                        y: srWrap.elevated ? (hasSub ? -22 : -18) : (hasSub ? -15 : -11)
                                        scale: srWrap.elevated ? 1.04 : 1.0
                                        transformOrigin: Item.BottomLeft
                                        text: String(srWrap.modelData.name || "")
                                        uppercase: srWrap.modelData.kind !== "file" && srWrap.modelData.kind !== "snippet" && srWrap.modelData.kind !== "note"
                                        elide: Text.ElideRight
                                        color: srWrap.modelData.kind === "calc" ? Theme.gold : (srWrap.elevated ? Theme.gold : Theme.white)
                                        bottomColor: (srWrap.elevated || srWrap.modelData.kind === "calc") ? Theme.goldDeep : "transparent"
                                        outlineColor: Theme.ink
                                        shadowColor: Theme.ink
                                        outlineWidth: 2.5
                                        shadowX: 1.8
                                        shadowY: 2.5
                                        shadowSteps: 2
                                        font.family: srWrap.modelData.kind === "calc" ? Theme.titleFamily : (srWrap.modelData.kind === "file" ? Theme.uiMonoFamily : Theme.displayFamily)
                                        font.pixelSize: srWrap.modelData.kind === "calc" ? 28 : (srWrap.modelData.kind === "file" ? 16 : 21)
                                        font.letterSpacing: srWrap.modelData.kind === "file" ? 0.2 : 0.9

                                        Behavior on y { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.2; damping: 0.34; mass: 0.6 } }
                                        Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.32 } }
                                    }

                                    // Right action / toggle / context Slant pill
                                    Item {
                                        id: badgeSlot
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: pill.visible ? pill.width : 0
                                        height: 22

                                        Slant {
                                            id: pill
                                            visible: srWrap.modelData.toggleOn !== undefined || !!(srWrap.modelData.badge) || srWrap.elevated || srWrap.modelData.kind === "calc"
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: bLbl.implicitWidth + 16
                                            height: 20
                                            slant: 6
                                            fill: srWrap.modelData.toggleOn === true ? Theme.green
                                                : (srWrap.modelData.toggleOn === false ? Theme.red
                                                : (srWrap.modelData.kind === "calc" ? Theme.green : Theme.gold))
                                            borderColor: Theme.ink
                                            borderWidth: 1.5
                                            shadowVisible: false

                                            Text {
                                                id: bLbl
                                                anchors.centerIn: parent
                                                text: {
                                                    if (srWrap.modelData.toggleOn !== undefined) return srWrap.modelData.toggleOn ? "ON" : "OFF"
                                                    if (srWrap.modelData.badge) return String(srWrap.modelData.badge).toUpperCase()
                                                    if (srWrap.modelData.kind === "calc") return "COPY"
                                                    if (srWrap.modelData.kind === "cmd") return "RUN"
                                                    return "OPEN"
                                                }
                                                color: Theme.ink
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: srM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onPositionChanged: { if (win._kbNavActive) win._kbNavActive = false; win.selected = srWrap.index }
                                        onEntered: { if (!win._kbNavActive) win.selected = srWrap.index }
                                        onClicked: (m) => win.activateItem(srWrap.index, {
                                            keepOpen: !!(m.modifiers & Qt.ControlModifier),
                                            inTerminal: !!(m.modifiers & Qt.ShiftModifier)
                                        })
                                    }
                                }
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

                // Expressive Mania Empty State
                Column {
                    anchors.centerIn: parent
                    visible: win.results.length === 0
                    spacing: 8

                    PixelIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        kind: win.mode === "fav" ? "star" : (win.mode === "clipboard" ? "clipboard" : "ring")
                        size: 34
                        color: Theme.gold
                        accentColor: Theme.goldDeep
                    }
                    CutoutText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: win.mode === "fav" ? "NO FAVORITES YET"
                            : (win.mode === "clipboard" ? "CLIPBOARD EMPTY"
                            : (win.mode === "files" ? (SpotlightEngine.fileBusy ? "SEARCHING..." : "TYPE TO SEARCH")
                            : "NO MATCH"))
                        color: Theme.gold
                        bottomColor: Theme.goldDeep
                        outlineColor: Theme.ink
                        shadowColor: Theme.ink
                        outlineWidth: 2.5
                        shadowX: 2
                        shadowY: 2.5
                        shadowSteps: 2
                        font.family: Theme.logoFamily
                        font.pixelSize: 20
                    }
                }
            }

            // ---------------- 4) CONTEXTUAL FOOTER + PASTE STACK ----------------
            SpotlightFooterBar {
                id: footerBar
                x: 16
                y: stage.y + stage.height + 6
                width: parent.width - 32
                mode: win.mode
                currentItem: win.currentItem
                quickLookOpen: win.quickLookOpen
            }

            // ---------------- Ctrl+K UNIVERSAL ACTION PANEL ----------------
            SpotlightActionPanel {
                z: 90
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.bottom: footerBar.top
                anchors.bottomMargin: 6
                open: win.actionPanelOpen
                actions: win.actionPanelOpen ? SpotlightEngine.buildActions(win.currentItem) : []
                onClosed: { win.actionPanelOpen = false; input.forceActiveFocus() }
            }
        }
    }
}
