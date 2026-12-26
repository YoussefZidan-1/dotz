import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services
import "launcher"

// Sonic Mania SMART SPOTLIGHT Skin Renderer powered by unified `SpotlightEngine`.
// Shares 100% of data, fuzzy matching, lazy Emoji/Kaomoji loading, Vault, Calc,
// and Command logic with Minecraft Classic and every future UI skin plugin!
Item {
    id: win
    anchors.fill: parent
    visible: win.shown || win.keepOpen

    readonly property bool shown: ShellState.panel === "launcher"
    property string query: ""
    property bool browseAll: false
    property int selected: 0
    property string mode: "apps"   // "apps", "emoji", "kaomoji", "clipboard", "fav", "calc", "cmd"
    property var results: []
    property bool entered: false
    property bool keepOpen: false

    // Password modal state for locking / unlocking sensitive clipboard favorites
    property bool pwModalOpen: false
    property string pwModalKind: "unlock"  // "set", "unlock", "removelock"
    property int pwModalTargetId: -1
    property string pwError: ""
    property real pwShakeX: 0
    property bool suppressRowStagger: false

    Timer {
        id: staggerResetTimer
        interval: 80
        onTriggered: win.suppressRowStagger = false
    }

    function quietRebuild() {
        win.suppressRowStagger = true
        win.rebuild()
        staggerResetTimer.restart()
    }

    readonly property bool showResults: win.query.trim().length > 0 || win.browseAll
    readonly property bool isClipMode: mode === "clipboard" || mode === "fav"
    readonly property real rowH: isClipMode ? 68 : 60
    readonly property int maxVisibleRows: Math.max(Config.spotlightMinVisibleRows, Math.min(Config.spotlightMaxVisibleRows, Math.floor((win.height - 300) / (rowH + 10))))
    readonly property real barW: Math.min(Config.spotlightMaxWidth, Math.max(Config.spotlightMinWidth, win.width - 40))
    readonly property real targetListH: showResults
        ? (results.length > 0
            ? Math.min(maxVisibleRows, results.length) * rowH + (Math.min(maxVisibleRows, results.length) - 1) * 10 + 36
            : 112)
        : 0

    readonly property string headerLabel: SpotlightEngine.headerFor(win.mode)

    function openPwModal(kind, id) {
        win.pwModalKind = kind
        win.pwModalTargetId = id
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
        if (pw.length === 0) {
            win.pwError = "ENTER A PASSWORD"
            pwShakeAnim.restart()
            return
        }
        if (win.pwModalKind === "set") {
            Clipboard.lockWithPassword(win.pwModalTargetId, pw)
            Notifs.pushTest("VAULT", "ITEM LOCKED", "Saved forever in Favorites behind your password.", 1)
            win.closePwModal()
        } else if (win.pwModalKind === "unlock") {
            if (Clipboard.unlockForSession(win.pwModalTargetId, pw)) {
                win.closePwModal()
            } else {
                win.pwError = "WRONG PASSWORD!"
                pwBarWrap.clear()
                pwShakeAnim.restart()
            }
        } else if (win.pwModalKind === "removelock") {
            if (Clipboard.removeLock(win.pwModalTargetId, pw)) {
                Notifs.pushTest("VAULT", "LOCK REMOVED", "Password protection removed.", 1)
                win.closePwModal()
            } else {
                win.pwError = "WRONG PASSWORD!"
                pwBarWrap.clear()
                pwShakeAnim.restart()
            }
        }
    }

    SequentialAnimation {
        id: pwShakeAnim
        NumberAnimation { target: win; property: "pwShakeX"; to: -12; duration: 42 }
        NumberAnimation { target: win; property: "pwShakeX"; to: 12; duration: 46 }
        NumberAnimation { target: win; property: "pwShakeX"; to: -8; duration: 42 }
        NumberAnimation { target: win; property: "pwShakeX"; to: 5; duration: 40 }
        NumberAnimation { target: win; property: "pwShakeX"; to: 0; duration: 45 }
    }

    Timer { id: pwFocusTimer; interval: 25; onTriggered: pwBarWrap.focusInput() }

    Connections {
        target: SpotlightEngine
        function onDataVersionChanged() {
            if (win.shown || win.keepOpen) win.rebuild()
        }
    }
    property bool _kbNavActive: false
    Timer {
        id: emojiSearchDebounce
        interval: 60
        onTriggered: {
            win.selected = 0
            win.rebuild()
        }
    }
    onQueryChanged: {
        if (win.mode === "emoji" || win.mode === "kaomoji") {
            emojiSearchDebounce.restart()
        } else {
            selected = 0
            rebuild()
        }
    }
    onSelectedChanged: {
        if (showResults && results.length > 0)
            list.positionViewAtIndex(selected, ListView.Contain)
    }
    Component.onCompleted: {
        rebuild()
        if (ShellState.panel === "launcher") win.triggerOpen()
    }

    Connections {
        target: Clipboard.model
        function onCountChanged() { if (win.isClipMode) win.quietRebuild() }
        function onDataChanged() { if (win.isClipMode) win.quietRebuild() }
    }
    Connections {
        target: Clipboard
        function onUnlockVersionChanged() { if (win.isClipMode) win.quietRebuild() }
    }

    function rebuild() {
        const res = SpotlightEngine.query(win.query)
        win.mode = res.mode
        win.results = res.results
        if (win.selected >= win.results.length) win.selected = 0
    }

    function iconSource(name) {
        return SpotlightEngine.iconSource(name)
    }

    function setQuickMode(prefix) {
        win.pwModalOpen = false
        input.text = prefix
        input.cursorPosition = prefix.length
        win.browseAll = true
        input.forceActiveFocus()
    }

    function move(delta) {
        if (!win.showResults) {
            win.browseAll = true
            win.selected = 0
            return
        }
        if (win.results.length === 0) return
        win.selected = (win.selected + delta + win.results.length) % win.results.length
    }

    function launchSelected() {
        if (!win.showResults) {
            win.browseAll = true
            win.selected = 0
            return
        }
        if (win.results.length === 0) return
        SpotlightEngine.activate(win.results[win.selected], (id) => win.openPwModal("unlock", id))
    }

    function triggerOpen() {
        closeTimer.stop()
        Clipboard.lockAll()
        win.pwModalOpen = false
        win.keepOpen = true
        const pref = String(ShellState.launcherPrefix || "")
        input.text = pref
        input.cursorPosition = pref.length
        win.query = pref
        win.browseAll = pref.length > 0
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

    Connections {
        target: ShellState
        function onLauncherPrefixChanged() {
            if (ShellState.panel === "launcher" && ShellState.launcherPrefix.length > 0) {
                const p = ShellState.launcherPrefix
                win.pwModalOpen = false
                input.text = p
                input.cursorPosition = p.length
                win.query = p
                win.browseAll = true
                win.selected = 0
                win.rebuild()
                if (p.indexOf("clip") === 0 || p.indexOf("fav") === 0) {
                    Clipboard.refreshMissingPreviews()
                }
                input.forceActiveFocus()
            }
        }
        function onPanelChanged() {
            if (ShellState.panel === "launcher") {
                win.triggerOpen()
            } else if (win.keepOpen) {
                ShellState.launcherPrefix = ""
                win.pwModalOpen = false
                Clipboard.lockAll()   // auto re-lock all vault items on close!
                win.entered = false
                closeTimer.restart()
            }
        }
    }

    Timer { id: closeTimer; interval: 340; onTriggered: { if (!win.shown) win.keepOpen = false } }
    Timer { id: focusTimer; interval: 30; onTriggered: { if (win.visible && !win.pwModalOpen) input.forceActiveFocus() } }

    Item {
        id: overlay
        anchors.fill: parent
        Keys.onEscapePressed: {
            if (win.pwModalOpen) win.closePwModal()
            else ShellState.closePanel()
        }

        Rectangle {
            anchors.fill: parent
            color: Theme.dim
            opacity: win.entered ? 0.50 : 0
            Behavior on opacity { NumberAnimation { duration: 165; easing.type: Easing.OutCubic } }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (win.pwModalOpen) win.closePwModal()
                else ShellState.closePanel()
            }
        }

        // Centered-upper Spotlight floating container
        Item {
            id: spot
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(Math.max(84, win.height * 0.17)) + (win.entered ? 0 : -44)
            width: win.barW
            height: bodyRect.height + 28
            scale: win.entered ? 1.0 : 0.90
            opacity: win.entered ? 1.0 : 0.0
            transformOrigin: Item.Top

            Behavior on y { SpringAnimation { spring: 6.0; damping: 0.36; mass: 0.62 } }
            Behavior on scale { SpringAnimation { spring: 6.0; damping: 0.35; mass: 0.60 } }
            Behavior on opacity { NumberAnimation { duration: 165; easing.type: Easing.OutCubic } }

            MouseArea { anchors.fill: parent }

            // Lagging offset shadow
            Rectangle {
                x: win.entered ? 8 : 20
                y: 28 + (win.entered ? 8 : 24)
                width: bodyRect.width
                height: bodyRect.height
                color: win.mode === "fav" ? Theme.gold : (win.showResults ? Theme.crimson : Theme.ink)
                border.color: Theme.ink
                border.width: 3

                Behavior on x { SpringAnimation { spring: 3.0; damping: 0.42; mass: 1.08 } }
                Behavior on y { SpringAnimation { spring: 3.0; damping: 0.42; mass: 1.08 } }
                Behavior on color { ColorAnimation { duration: 180 } }
            }

            // Main golden-yellow Mania Spotlight shell (locked 1:1 to resultsSlot.height!)
            Rectangle {
                id: bodyRect
                y: 28
                width: spot.width
                height: 108 + (win.pwModalOpen ? 64 : 0) + resultsSlot.height
                color: Theme.canvas
                border.color: Theme.ink
                border.width: 4
                clip: false

                // Dynamic cobalt hexagonal mini header
                ManiaHeader {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: -30
                    text: win.headerLabel
                    minRibbonWidth: 0
                    maxRibbonWidth: spot.width - 80
                    fontSize: 22
                    ribbonHeight: 26
                    pointSize: 16
                    trimThickness: 5
                    sidePadding: 20
                    toothCount: 4
                }

                // Count pill on top-right while showing results
                Slant {
                    visible: win.showResults
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    y: -14
                    width: countTxt.implicitWidth + 24
                    height: 22
                    slant: 6
                    fill: Theme.ink
                    borderColor: Theme.gold
                    borderWidth: 1.5
                    shadowVisible: false

                    CutoutText {
                        id: countTxt
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -1
                        text: {
                            if (win.mode === "calc") return "CALC"
                            if (win.mode === "emoji") return win.results.length + " MATCH" + (win.results.length === 1 ? "" : "ES")
                            if (win.mode === "fav") return win.results.length + " FAVS"
                            if (win.mode === "clipboard") return win.results.length + " SAVED"
                            if (win.mode === "cmd") return win.results.length + " CMDS"
                            return win.results.length + " APPS"
                        }
                        color: Theme.gold
                        outlineColor: Theme.ink
                        shadowColor: Theme.ink
                        outlineWidth: 1.5
                        shadowX: 1
                        shadowY: 1
                        shadowSteps: 1
                        font.family: Theme.logoFamily
                        font.pixelSize: 11
                    }
                }

                // ---------------- SPOTLIGHT SEARCH BAR (crisp Sonic Mania font!) ----------------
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
                            kind: win.mode === "emoji" || win.mode === "fav" ? "star" : (win.mode === "clipboard" ? "note" : (win.mode === "cmd" ? "power" : "ring"))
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
                            onAccepted: win.launchSelected()
                            Keys.onUpPressed: (e) => { win._kbNavActive = true; win.move(-1); e.accepted = true }
                            Keys.onDownPressed: (e) => { win._kbNavActive = true; win.move(1); e.accepted = true }
                            Keys.onEscapePressed: (e) => {
                                if (win.pwModalOpen) win.closePwModal()
                                else ShellState.closePanel()
                                e.accepted = true
                            }
                        }

                        Text {
                            visible: input.text.length === 0
                            anchors.left: input.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Search apps, :emoji, kao, clip, fav, =calc, >cmd"
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 14
                            color: Theme.muted
                            opacity: 0.65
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
                            onClicked: {
                                win.pwModalOpen = false
                                input.text = ""
                                win.browseAll = false
                                input.forceActiveFocus()
                            }
                        }
                    }
                }

                // Inline PASSWORD modal for locking / unlocking sensitive Favorites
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

                // Clickable shortcut chips while collapsed
                SpotlightChips {
                    visible: !win.showResults && !win.pwModalOpen
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 7
                    onModeSelected: (prefix) => win.setQuickMode(prefix)
                    onBrowseAllRequested: { win.browseAll = true; input.forceActiveFocus() }
                }

                // ---------------- EXPANDING RESULTS DRAWER ----------------
                Item {
                    id: resultsSlot
                    x: 16
                    y: win.pwModalOpen ? 152 : 90
                    width: parent.width - 32
                    height: win.targetListH
                    clip: true
                    opacity: win.showResults ? 1.0 : 0.0

                    Behavior on height {
                        NumberAnimation {
                            duration: win.showResults ? 230 : 175
                            easing.type: win.showResults ? Easing.OutCubic : Easing.InCubic
                        }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: win.showResults ? 170 : 120; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 3
                        color: Theme.ink
                        visible: win.showResults
                    }

                    ManiaScrollBar { flick: list }

                    ListView {
                        id: list
                        anchors.fill: parent
                        anchors.topMargin: 10
                        anchors.bottomMargin: 10
                        visible: resultsSlot.height > 2 || win.showResults
                        clip: true
                        spacing: 10
                        model: win.results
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
                            id: rowItem
                            required property var modelData
                            required property int index
                            readonly property bool current: index === win.selected
                            readonly property bool elevated: current || rowMouse.containsMouse
                            readonly property bool isClip: rowItem.modelData.kind === "clip"
                            readonly property bool isLockedMasked: isClip && rowItem.modelData.locked && !rowItem.modelData.unlocked
                            width: list.width
                            height: isClip ? 68 : 60

                            property bool rowShown: win.suppressRowStagger
                            property bool rowExiting: false
                            property real exitX: 0
                            property real exitScale: 1.0
                            property real exitOp: 1.0

                            function deleteAnimated() {
                                if (rowItem.rowExiting) return
                                rowItem.rowExiting = true
                                clipExitAnim.start()
                            }

                            Timer {
                                interval: Math.min(rowItem.index, 6) * 26
                                running: !win.suppressRowStagger && !rowItem.rowShown
                                onTriggered: rowItem.rowShown = true
                            }

                            SequentialAnimation {
                                id: clipExitAnim
                                ParallelAnimation {
                                    NumberAnimation { target: rowItem; property: "exitX"; to: -12; duration: 65; easing.type: Easing.OutCubic }
                                    NumberAnimation { target: rowItem; property: "exitScale"; to: 1.02; duration: 65; easing.type: Easing.OutCubic }
                                }
                                ParallelAnimation {
                                    NumberAnimation { target: rowItem; property: "exitX"; to: rowItem.width * 0.45; duration: 195; easing.type: Easing.InCubic }
                                    NumberAnimation { target: rowItem; property: "exitScale"; to: 0.90; duration: 195; easing.type: Easing.InCubic }
                                    NumberAnimation { target: rowItem; property: "exitOp"; to: 0; duration: 175; easing.type: Easing.InQuad }
                                }
                                ScriptAction {
                                    script: Clipboard.removeEntry(rowItem.modelData.id)
                                }
                            }

                            opacity: rowExiting ? exitOp : (rowShown ? 1.0 : 0.0)
                            scale: rowExiting ? exitScale : 1.0
                            transformOrigin: Item.Center
                            transform: Translate {
                                x: rowItem.rowExiting ? rowItem.exitX : (rowItem.rowShown ? 0 : -24)
                                Behavior on x {
                                    enabled: !rowItem.rowExiting
                                    NumberAnimation { duration: 210; easing.type: Easing.OutCubic }
                                }
                            }
                            Behavior on opacity {
                                enabled: !rowItem.rowExiting
                                NumberAnimation { duration: 165; easing.type: Easing.OutCubic }
                            }

                            Slant {
                                id: itemBar
                                x: rowItem.elevated ? 10 : 2
                                anchors.bottom: parent.bottom
                                width: rowItem.width - 20
                                height: rowItem.isClip ? 50 : 40
                                slant: 14
                                fill: rowItem.modelData.kind === "calc" ? Theme.blue : (rowItem.elevated ? Theme.blue : Theme.ink)
                                borderColor: rowItem.isLockedMasked ? Theme.red : (rowItem.isClip && rowItem.modelData.favorite ? Theme.gold : (rowItem.modelData.kind === "calc" ? Theme.gold : (rowItem.elevated ? Theme.gold : Theme.ink)))
                                borderWidth: (rowItem.elevated || rowItem.modelData.kind === "calc" || (rowItem.isClip && (rowItem.modelData.favorite || rowItem.modelData.locked))) ? 2.5 : 0
                                shadowVisible: rowItem.elevated || rowItem.modelData.kind === "calc"
                                shadowColor: rowItem.modelData.kind === "calc" ? Theme.green : (rowItem.isClip && rowItem.modelData.favorite ? Theme.gold : Theme.crimson)
                                shadowX: 5
                                shadowY: 5
                                lift: rowItem.elevated ? 2 : 0
                                padLeft: 14
                                padRight: 12

                                Behavior on x { SpringAnimation { spring: 6.0; damping: 0.36 } }

                                // ---- LEFT ICON / EMOJI / LINK PREVIEW / LOCK ----
                                Item {
                                    id: leadSlot
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: (rowItem.isClip && rowItem.modelData.isUrl && !rowItem.isLockedMasked) ? Config.spotlightLinkBadgeSize : 32
                                    height: (rowItem.isClip && rowItem.modelData.isUrl && !rowItem.isLockedMasked) ? Config.spotlightLinkBadgeSize : 30

                                    IconImage {
                                        visible: rowItem.modelData.kind === "app"
                                        anchors.centerIn: parent
                                        source: rowItem.modelData.kind === "app" ? win.iconSource(rowItem.modelData.icon) : ""
                                        implicitSize: 26
                                    }

                                    PixelIcon {
                                        visible: rowItem.modelData.kind === "cmd" || rowItem.modelData.kind === "calc" || rowItem.modelData.kind === "kaomoji"
                                        anchors.centerIn: parent
                                        kind: rowItem.modelData.kind === "cmd" ? (rowItem.modelData.icon || "star") : (rowItem.modelData.kind === "kaomoji" ? "star" : "ring")
                                        size: 26
                                        color: (rowItem.modelData.kind === "calc" || rowItem.modelData.kind === "kaomoji") ? Theme.gold : Theme.cyan
                                        accentColor: (rowItem.modelData.kind === "calc" || rowItem.modelData.kind === "kaomoji") ? Theme.goldDeep : Theme.blue
                                    }

                                    Text {
                                        visible: rowItem.modelData.kind === "emoji"
                                        anchors.centerIn: parent
                                        text: rowItem.modelData.kind === "emoji" ? rowItem.modelData.emoji : ""
                                        font.pixelSize: 24
                                    }

                                    // Locked vault icon
                                    PixelIcon {
                                        visible: rowItem.isLockedMasked
                                        anchors.centerIn: parent
                                        kind: "lock"
                                        size: 24
                                        color: Theme.red
                                        accentColor: Theme.crimson
                                    }

                                    // Crisp small circular link preview badge (hidden when locked!)
                                    ClippingRectangle {
                                        visible: rowItem.isClip && rowItem.modelData.isUrl && !rowItem.isLockedMasked
                                        anchors.fill: parent
                                        radius: Math.round(Config.spotlightLinkBadgeSize / 2)
                                        color: Theme.tagFill
                                        border.color: rowItem.elevated ? Theme.gold : Theme.cyan
                                        border.width: 1
                                        contentInsideBorder: true

                                        Image {
                                            id: linkThumb
                                            anchors.fill: parent
                                            source: (rowItem.isClip && !rowItem.isLockedMasked && rowItem.modelData.previewPath && rowItem.modelData.previewPath.length > 0)
                                                ? ("file://" + rowItem.modelData.previewPath)
                                                : ""
                                            sourceSize.width: Config.spotlightLinkDecodeSize
                                            sourceSize.height: Config.spotlightLinkDecodeSize
                                            fillMode: Image.PreserveAspectCrop
                                            smooth: true
                                            mipmap: true
                                            asynchronous: true
                                            cache: true
                                            visible: status === Image.Ready
                                        }

                                        PixelIcon {
                                            visible: !linkThumb.visible
                                            anchors.centerIn: parent
                                            kind: "star"
                                            size: 14
                                            color: Theme.cyan
                                            accentColor: Theme.blue
                                        }
                                    }

                                    // Unlocked plain text clipboard icon
                                    PixelIcon {
                                        visible: rowItem.isClip && !rowItem.modelData.isUrl && !rowItem.isLockedMasked
                                        anchors.centerIn: parent
                                        kind: rowItem.modelData.favorite ? "star" : "note"
                                        size: 22
                                        color: Theme.gold
                                        accentColor: Theme.goldDeep
                                    }
                                }

                                // ---- SUBTITLE / STAMP ----
                                Text {
                                    visible: rowItem.isClip || !!(rowItem.modelData.sub && String(rowItem.modelData.sub).length > 0)
                                    anchors.left: leadSlot.right
                                    anchors.leftMargin: 12
                                    anchors.right: rightCtrl.left
                                    anchors.rightMargin: 10
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 4
                                    text: {
                                        if (rowItem.isLockedMasked) return rowItem.modelData.stamp + "  •  PASSWORD PROTECTED (CLICK LOCK OR ENTER)"
                                        if (rowItem.isClip) return rowItem.modelData.stamp + (rowItem.modelData.favorite ? "  •  FAVORITE" : "") + (rowItem.modelData.isUrl ? ("  •  " + rowItem.modelData.text) : "")
                                        return String(rowItem.modelData.sub || "")
                                    }
                                    elide: Text.ElideRight
                                    font.family: Theme.bodyFamily
                                    font.pixelSize: 11
                                    color: rowItem.isLockedMasked ? Theme.red : (rowItem.elevated ? Theme.gold : Theme.muted)
                                    opacity: rowItem.elevated ? 0.96 : 0.78
                                    textFormat: Text.PlainText
                                }

                                // ---- MAIN 3D CUTOUT TITLE ----
                                CutoutText {
                                    readonly property bool hasSub: rowItem.isClip || !!(rowItem.modelData.sub && String(rowItem.modelData.sub).length > 0)
                                    anchors.left: leadSlot.right
                                    anchors.leftMargin: 11
                                    anchors.right: rightCtrl.left
                                    anchors.rightMargin: 10
                                    y: rowItem.isClip
                                        ? (rowItem.elevated ? -12 : -7)
                                        : (rowItem.elevated ? (hasSub ? -22 : -18) : (hasSub ? -15 : -11))
                                    scale: rowItem.elevated ? 1.04 : 1.0
                                    transformOrigin: Item.BottomLeft
                                    text: {
                                        if (rowItem.isLockedMasked) return "••••••••••"
                                        if (rowItem.isClip) return rowItem.modelData.isUrl ? (rowItem.modelData.domain || "LINK").toUpperCase() : String(rowItem.modelData.text).replace(/\s+/g, " ")
                                        return String(rowItem.modelData.name || "")
                                    }
                                    uppercase: (!rowItem.isClip || rowItem.modelData.isUrl) && rowItem.modelData.kind !== "kaomoji"
                                    elide: Text.ElideRight
                                    color: rowItem.isLockedMasked ? Theme.gold : (rowItem.modelData.kind === "calc" ? Theme.gold : (rowItem.elevated ? Theme.gold : Theme.white))
                                    bottomColor: (rowItem.elevated || rowItem.modelData.kind === "calc") ? Theme.goldDeep : "transparent"
                                    outlineColor: Theme.ink
                                    shadowColor: Theme.ink
                                    outlineWidth: rowItem.modelData.kind === "kaomoji" ? 2.0 : 2.5
                                    shadowX: 1.8
                                    shadowY: 2.5
                                    shadowSteps: rowItem.modelData.kind === "kaomoji" ? 1 : 2
                                    font.family: rowItem.modelData.kind === "calc" ? Theme.titleFamily : ((rowItem.modelData.kind === "kaomoji" || (rowItem.isClip && !rowItem.isLockedMasked)) ? Theme.uiMonoFamily : Theme.displayFamily)
                                    font.pixelSize: rowItem.modelData.kind === "calc" ? 28 : (rowItem.modelData.kind === "kaomoji" ? 19 : (rowItem.isClip ? 14 : 21))
                                    font.bold: rowItem.isClip || rowItem.modelData.kind === "kaomoji"
                                    font.letterSpacing: (rowItem.isClip || rowItem.modelData.kind === "kaomoji") ? 0.2 : 0.9

                                    Behavior on y { SpringAnimation { spring: 6.2; damping: 0.34; mass: 0.6 } }
                                    Behavior on scale { SpringAnimation { spring: 6.0; damping: 0.32 } }
                                }

                                // Background row click area sits strictly BEHIND rightCtrl so
                                // ★ / 🔒 / X buttons ALWAYS receive clicks with zero overlap!
                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    anchors.rightMargin: rowItem.isClip ? (rightCtrl.width + 10) : 0
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPositionChanged: (m) => {
                                        if (win._kbNavActive) win._kbNavActive = false
                                        win.selected = rowItem.index
                                    }
                                    onEntered: {
                                        if (!win._kbNavActive) win.selected = rowItem.index
                                    }
                                    onClicked: {
                                        if (rowItem.rowExiting) return
                                        win.selected = rowItem.index
                                        win.launchSelected()
                                    }
                                }

                                // ---- RIGHT CONTROLS: action pill + FAVORITE ★ + LOCK + DELETE X ----
                                Row {
                                    id: rightCtrl
                                    z: 10
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8

                                    Slant {
                                        visible: !rowItem.isClip && (rowItem.elevated || rowItem.modelData.kind === "calc")
                                        width: actTxt.implicitWidth + 16
                                        height: 20
                                        slant: 6
                                        fill: rowItem.modelData.kind === "calc" ? Theme.green : Theme.gold
                                        borderColor: Theme.ink
                                        borderWidth: 1.5
                                        shadowVisible: false

                                        Text {
                                            id: actTxt
                                            anchors.centerIn: parent
                                            text: (rowItem.modelData.kind === "emoji" || rowItem.modelData.kind === "kaomoji" || rowItem.modelData.kind === "calc")
                                                ? "COPY"
                                                : (rowItem.modelData.kind === "cmd" ? "RUN" : "OPEN")
                                            color: Theme.ink
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 10
                                        }
                                    }

                                    // ★ Favorite toggle button (bigger crisp hit target!)
                                    Rectangle {
                                        visible: rowItem.isClip
                                        width: 28
                                        height: 28
                                        radius: 5
                                        color: favM.containsMouse ? Theme.gold : (rowItem.modelData.favorite ? Theme.gold : Theme.tagFill)
                                        border.color: Theme.ink
                                        border.width: 1.5
                                        scale: favM.containsMouse ? 1.12 : 1.0
                                        Behavior on scale { SpringAnimation { spring: 6; damping: 0.34 } }

                                        PixelIcon {
                                            anchors.centerIn: parent
                                            kind: "star"
                                            size: 18
                                            color: rowItem.modelData.favorite ? Theme.ink : Theme.muted
                                            accentColor: rowItem.modelData.favorite ? Theme.goldDeep : Theme.tagFill
                                        }
                                        MouseArea {
                                            id: favM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            preventStealing: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (rowItem.modelData.locked) {
                                                    win.openPwModal("removelock", rowItem.modelData.id)
                                                } else {
                                                    Clipboard.toggleFavorite(rowItem.modelData.id)
                                                }
                                            }
                                        }
                                    }

                                    // 🔒 Password Lock / Unlock button (bigger crisp hit target!)
                                    Rectangle {
                                        visible: rowItem.isClip
                                        width: 28
                                        height: 28
                                        radius: 5
                                        color: lockM.containsMouse ? Theme.cyan : (rowItem.modelData.locked ? (rowItem.modelData.unlocked ? Theme.green : Theme.red) : Theme.tagFill)
                                        border.color: Theme.ink
                                        border.width: 1.5
                                        scale: lockM.containsMouse ? 1.12 : 1.0
                                        Behavior on scale { SpringAnimation { spring: 6; damping: 0.34 } }

                                        PixelIcon {
                                            anchors.centerIn: parent
                                            kind: "lock"
                                            size: 18
                                            color: rowItem.modelData.locked ? Theme.white : Theme.cyan
                                            accentColor: rowItem.modelData.locked ? Theme.gold : Theme.blue
                                        }
                                        MouseArea {
                                            id: lockM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            preventStealing: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (!rowItem.modelData.locked) {
                                                    win.openPwModal("set", rowItem.modelData.id)
                                                } else if (!rowItem.modelData.unlocked) {
                                                    win.openPwModal("unlock", rowItem.modelData.id)
                                                } else {
                                                    win.openPwModal("removelock", rowItem.modelData.id)
                                                }
                                            }
                                        }
                                    }

                                    // Delete X (animated slide-out! Disabled while locked & masked)
                                    Rectangle {
                                        visible: rowItem.isClip && !rowItem.isLockedMasked
                                        width: 26
                                        height: 26
                                        radius: 13
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: cDelM.containsMouse ? Theme.gold : Theme.red
                                        border.color: Theme.ink
                                        border.width: 1.5
                                        scale: cDelM.containsMouse ? 1.12 : 1.0
                                        Behavior on scale { SpringAnimation { spring: 6; damping: 0.34 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "X"
                                            color: Theme.ink
                                            font.family: Theme.displayFamily
                                            font.pixelSize: 11
                                        }
                                        MouseArea {
                                            id: cDelM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            preventStealing: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: rowItem.deleteAnimated()
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Empty state
                    Column {
                        anchors.centerIn: parent
                        visible: win.showResults && win.results.length === 0
                        spacing: 8

                        PixelIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            kind: win.mode === "fav" ? "star" : (win.mode === "clipboard" ? "note" : "ring")
                            size: 34
                            color: Theme.gold
                            accentColor: Theme.goldDeep
                        }
                        CutoutText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: win.mode === "fav" ? "NO FAVORITES YET" : (win.mode === "clipboard" ? "CLIPBOARD EMPTY" : (win.apps.length === 0 ? "LOADING APPS..." : "NO MATCH"))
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
            }
        }
    }
}
