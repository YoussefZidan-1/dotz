import QtQuick
import qs.theme
import qs.core.kit
import "components"
import qs.services

// Persistent Sonic Mania Notes editor backed by Notes singleton (~/.local/share/dotz/notes.json).
// - Per-note countdown timers (5M / 15M / 30M / 1H / custom min) ticking in the background
// - Expressive spring add/displaced/remove animations when adding or deleting notes
// - Auto-saves smoothly as you type and survives reboots until deleted.
Item {
    id: root

    property real framePadding: 26
    property int token: 0
    property int dir: 1
    property bool active: false
    property bool syncing: false
    property double selectedDueAt: 0
    property double selectedTotalMs: 0
    property real editorSwapY: 0
    property real editorSwapOp: 1
    property string noteFilter: ""

    readonly property real leftW: Math.round(width * 0.39)
    readonly property bool compact: height < 480
    readonly property double selRemaining: Notes.remainingMs(root.selectedDueAt)
    readonly property bool hasSelectedTimer: root.selectedDueAt > 0 && root.selRemaining > 0

    function loadSelected() {
        const n = Notes.getSelected()
        syncing = true
        if (n) {
            titleInput.text = n.title
            bodyInput.text = n.body
            root.selectedDueAt = Number(n.timerDueAt) || 0
            root.selectedTotalMs = Number(n.timerTotalMs) || 0
        } else {
            titleInput.text = ""
            bodyInput.text = ""
            root.selectedDueAt = 0
            root.selectedTotalMs = 0
        }
        syncing = false
    }

    function applyCustomMinutes() {
        if (Notes.selectedId < 0) return
        const mins = parseInt(customMinInput.text, 10)
        if (!isNaN(mins) && mins > 0) {
            Notes.setNoteTimer(Notes.selectedId, mins)
            customMinInput.text = ""
            root.loadSelected()
        }
    }

    function flushSave() {
        if (saveTimer.running) {
            saveTimer.stop()
            if (Notes.selectedId >= 0) {
                Notes.updateNote(Notes.selectedId, titleInput.text.trim() || "UNTITLED", bodyInput.text)
            }
        }
    }

    Component.onCompleted: loadSelected()
    Component.onDestruction: flushSave()
    onActiveChanged: if (!active) flushSave()
    onVisibleChanged: if (!visible) flushSave()

    Connections {
        target: Notes
        function onSelectedIdChanged() {
            root.flushSave()
            root.loadSelected()
            editorSwapAnim.restart()
        }
        function onActiveTimerCountChanged() {
            const n = Notes.getSelected()
            root.selectedDueAt = n ? (Number(n.timerDueAt) || 0) : 0
            root.selectedTotalMs = n ? (Number(n.timerTotalMs) || 0) : 0
        }
    }

    ParallelAnimation {
        id: editorSwapAnim
        NumberAnimation { target: root; property: "editorSwapY"; from: 14; to: 0; duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.35 }
        NumberAnimation { target: root; property: "editorSwapOp"; from: 0.45; to: 1.0; duration: 170; easing.type: Easing.OutCubic }
    }

    Timer {
        id: saveTimer
        interval: 350
        onTriggered: {
            if (Notes.selectedId >= 0) {
                Notes.updateNote(Notes.selectedId, titleInput.text.trim() || "UNTITLED", bodyInput.text)
            }
        }
    }

    // Left: Notes list inside starry SpaceViewport (slides in fastest!)
    ManiaSlideItem {
        x: -root.framePadding + 3
        y: 0
        width: root.leftW + root.framePadding
        height: root.height
        token: root.token; dir: root.dir; active: root.active
        delay: 0; duration: 240; distance: 84

        SpaceViewport {
            anchors.fill: parent
            cut: 76
            padding: 20

            Column {
                width: parent.width - 10
                height: parent.height
                spacing: 12

                Item {
                    width: parent.width
                    height: 44

                    CutoutText {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "NOTES (" + Notes.model.count + ")"
                        color: Theme.gold
                        outlineColor: Theme.ink
                        shadowColor: Theme.ink
                        outlineWidth: 2
                        shadowX: 1.5
                        shadowY: 2
                        shadowSteps: 1
                        font.family: Theme.logoFamily
                        font.pixelSize: 16
                    }

                    ManiaButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: "+ NEW"
                        accent: true
                        fontSize: 14
                        barHeight: 26
                        popRoom: 12
                        hPadding: 10
                        slant: 8
                        shadowSize: 3
                        onClicked: {
                            Notes.createNote("NEW NOTE", "")
                            notesList.positionViewAtBeginning()
                            bodyInput.forceActiveFocus()
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 26
                    visible: Notes.model.count > 0
                    color: Theme.ink
                    border.color: noteFilterIn.activeFocus ? Theme.gold : Theme.blue
                    border.width: 1.5

                    TextInput {
                        id: noteFilterIn
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 22
                        verticalAlignment: Text.AlignVCenter
                        color: Theme.white
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 10
                        clip: true
                        onTextChanged: root.noteFilter = text

                        Text {
                            visible: noteFilterIn.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Search notes..."
                            color: Theme.textPlaceholder
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 10
                        }
                    }

                    Text {
                        visible: root.noteFilter.length > 0
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: "✕"
                        color: Theme.red
                        font.pixelSize: 10
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor
                            onClicked: { noteFilterIn.text = ""; root.noteFilter = "" }
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: Math.max(80, parent.height - (Notes.model.count > 0 ? 94 : 56))

                    ListView {
                        id: notesList
                        anchors.fill: parent
                        clip: true
                        spacing: 0
                        model: Notes.model
                        boundsBehavior: Flickable.StopAtBounds
                        header: Item { height: 6 }
                        footer: Item { height: 8 }

                    // Expressive Mania animations when adding, shifting, or deleting notes!
                    add: Transition {
                        ParallelAnimation {
                            NumberAnimation { property: "x"; from: -72; to: 0; duration: 290; easing.type: Easing.OutBack; easing.overshoot: 1.45 }
                            NumberAnimation { property: "scale"; from: 0.80; to: 1.0; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.35 }
                            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 170; easing.type: Easing.OutCubic }
                        }
                    }
                    displaced: Transition {
                        NumberAnimation { property: "y"; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.15 }
                    }
                    remove: Transition {
                        ParallelAnimation {
                            NumberAnimation { property: "x"; to: 96; duration: 190; easing.type: Easing.InCubic }
                            NumberAnimation { property: "scale"; to: 0.86; duration: 190; easing.type: Easing.InCubic }
                            NumberAnimation { property: "opacity"; to: 0; duration: 165; easing.type: Easing.InQuad }
                        }
                    }

                    delegate: Item {
                        id: row
                        required property int id
                        required property string title
                        required property string body
                        required property string updated
                        required property double timerDueAt
                        readonly property bool selected: row.id === Notes.selectedId
                        readonly property double remMs: Notes.remainingMs(row.timerDueAt)
                        readonly property bool timerActive: row.timerDueAt > 0 && remMs > 0
                        readonly property string _fq: root.noteFilter.trim().toLowerCase()
                        readonly property bool matchesFilter: _fq.length === 0
                            || (row.title || "").toLowerCase().indexOf(_fq) >= 0
                            || (row.body || "").toLowerCase().indexOf(_fq) >= 0
                        visible: matchesFilter
                        width: notesList.width
                        height: matchesFilter ? 68 : 0
                        transformOrigin: Item.Center

                        Slant {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.bottom: parent.bottom
                            height: 48
                            slant: 12
                            fill: row.selected ? Theme.blue : Theme.ink
                            borderColor: row.selected ? Theme.gold : (row.timerActive ? Theme.green : Theme.blue)
                            borderWidth: row.selected ? 2.5 : (row.timerActive ? 2 : 1)
                            shadowVisible: row.selected || rm.containsMouse
                            shadowColor: Theme.crimson
                            shadowX: 4
                            shadowY: 4
                            lift: row.selected ? 2 : 0
                            padLeft: 12
                            padRight: 28

                            Column {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2

                                Row {
                                    width: parent.width
                                    spacing: 6

                                    Text {
                                        width: Math.max(40, parent.width - (rowTimerBadge.visible ? rowTimerBadge.width + 6 : 0))
                                        text: row.title || "UNTITLED"
                                        elide: Text.ElideRight
                                        color: row.selected ? Theme.gold : Theme.white
                                        font.family: Theme.displayFamily
                                        font.pixelSize: 15
                                    }

                                    // Compact countdown badge if note has an active timer
                                    Rectangle {
                                        id: rowTimerBadge
                                        visible: row.timerActive
                                        width: badgeTxt.implicitWidth + 10
                                        height: 16
                                        color: row.remMs <= 60000 ? Theme.red : Theme.green
                                        border.color: Theme.ink
                                        border.width: 1.5
                                        anchors.verticalCenter: parent.verticalCenter

                                        Text {
                                            id: badgeTxt
                                            anchors.centerIn: parent
                                            text: Notes.formatRemaining(row.remMs)
                                            color: Theme.white
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 10
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    text: row.updated
                                    color: Theme.muted
                                    font.family: Theme.monoFamily
                                    font.pixelSize: 10
                                }
                            }

                            MouseArea {
                                id: rm
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Notes.selectedId = row.id
                            }

                            Rectangle {
                                anchors.right: parent.right
                                anchors.rightMargin: -16
                                anchors.verticalCenter: parent.verticalCenter
                                width: 20
                                height: 20
                                radius: 10
                                color: dm.containsMouse ? Theme.gold : Theme.red
                                border.color: Theme.ink
                                border.width: 2

                                Text {
                                    anchors.centerIn: parent
                                    text: "X"
                                    color: Theme.ink
                                    font.family: Theme.displayFamily
                                    font.pixelSize: 10
                                }
                                MouseArea {
                                    id: dm
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Notes.removeNote(row.id)
                                }
                            }
                        }
                    }

                    ManiaScrollBar { flick: notesList }
                }
                }
            }
        }
    }

    // Right: Slanted black editor card with staggered slide-in + Timer strip!
    ManiaSlideItem {
        x: root.leftW + 24
        y: 0
        width: root.width - x
        height: root.height
        token: root.token; dir: root.dir; active: root.active
        delay: 60; duration: 310; distance: 118

        Card {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: parent.height - 12
            slant: 10
            padding: root.compact ? 16 : 22
            shadowVisible: true
            shadowColor: Theme.crimson
            shadowX: 6
            shadowY: 6

            Column {
                anchors.fill: parent
                spacing: root.compact ? 8 : 11
                visible: Notes.selectedId >= 0
                opacity: root.editorSwapOp
                transform: Translate { y: root.editorSwapY }

                // Title & saved badge row
                Item {
                    width: parent.width
                    height: 34

                    TextInput {
                        id: titleInput
                        anchors.left: parent.left
                        anchors.right: copyNoteBtn.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.gold
                        selectionColor: Theme.blue
                        selectedTextColor: Theme.white
                        font.family: Theme.displayFamily
                        font.pixelSize: root.compact ? 20 : 22
                        clip: true
                        selectByMouse: true
                        onTextChanged: if (!root.syncing) saveTimer.restart()
                    }

                    ManiaButton {
                        id: copyNoteBtn
                        anchors.right: savedBadge.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: "COPY"
                        quiet: true
                        popOut: false
                        fontSize: 9
                        barHeight: 20
                        minWidth: 50
                        slant: 5
                        shadowSize: 1
                        onClicked: {
                            const txt = (titleInput.text || "") + (bodyInput.text ? ("\n\n" + bodyInput.text) : "")
                            Clipboard.copyText(txt, "NOTE", false)
                        }
                    }

                    Text {
                        id: savedBadge
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: saveTimer.running ? "TYPING..." : (Notes.lastSavedText.length > 0 ? Notes.lastSavedText : "AUTO-SAVE")
                        color: saveTimer.running ? Theme.cyan : Theme.green
                        font.family: Theme.monoFamily
                        font.pixelSize: 11
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 3
                    color: Theme.blue
                }

                // Per-note countdown timer bar (presets + custom minutes + live readout!)
                Item {
                    id: timerStrip
                    width: parent.width
                    height: root.hasSelectedTimer ? 44 : 34

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        visible: !root.hasSelectedTimer

                        CutoutText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "TIMER"
                            color: Theme.cyan
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 1.6
                            shadowX: 1
                            shadowY: 1
                            shadowSteps: 1
                            font.family: Theme.logoFamily
                            font.pixelSize: 11
                        }

                        Repeater {
                            model: [
                                { lbl: "5M",  m: 5 },
                                { lbl: "15M", m: 15 },
                                { lbl: "30M", m: 30 },
                                { lbl: "1H",  m: 60 }
                            ]
                            ManiaButton {
                                required property var modelData
                                text: modelData.lbl
                                quiet: true
                                fontSize: 11
                                barHeight: 22
                                popRoom: 8
                                hPadding: 8
                                minWidth: 42
                                slant: 6
                                shadowSize: 2
                                onClicked: {
                                    if (Notes.selectedId >= 0) {
                                        Notes.setNoteTimer(Notes.selectedId, modelData.m)
                                        root.loadSelected()
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: 48
                            height: 24
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.tagFill
                            border.color: customMinInput.activeFocus ? Theme.gold : Theme.blue
                            border.width: 2

                            TextInput {
                                id: customMinInput
                                anchors.fill: parent
                                anchors.leftMargin: 4
                                anchors.rightMargin: 4
                                verticalAlignment: Text.AlignVCenter
                                horizontalAlignment: Text.AlignHCenter
                                color: Theme.white
                                font.family: Theme.monoFamily
                                font.pixelSize: 11
                                inputMethodHints: Qt.ImhDigitsOnly
                                maximumLength: 4
                                validator: IntValidator { bottom: 1; top: 1440 }
                                onAccepted: root.applyCustomMinutes()
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: customMinInput.text.length === 0 && !customMinInput.activeFocus
                                text: "MIN"
                                color: Theme.textSub
                                font.family: Theme.monoFamily
                                font.pixelSize: 10
                            }
                        }

                        ManiaButton {
                            text: "SET"
                            accent: true
                            fontSize: 11
                            barHeight: 22
                            popRoom: 8
                            hPadding: 8
                            minWidth: 42
                            slant: 6
                            shadowSize: 2
                            onClicked: root.applyCustomMinutes()
                        }
                    }

                    // Active running countdown display + progress bar + STOP
                    Item {
                        anchors.fill: parent
                        visible: root.hasSelectedTimer

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: -4
                            spacing: 10

                            PixelIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                kind: "bell"
                                size: 20
                                color: root.selRemaining <= 60000 ? Theme.red : Theme.gold
                                accentColor: root.selRemaining <= 60000 ? Theme.crimson : Theme.goldDeep
                            }
                            CutoutText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Notes.formatRemaining(root.selRemaining)
                                color: root.selRemaining <= 60000 ? Theme.red : Theme.gold
                                outlineColor: Theme.ink
                                shadowColor: Theme.ink
                                outlineWidth: 2
                                shadowX: 1.5
                                shadowY: 2
                                shadowSteps: 1
                                font.family: Theme.monoFamily
                                font.pixelSize: 20
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.selRemaining <= 60000 ? "ALMOST DONE!" : "COUNTING DOWN"
                                color: root.selRemaining <= 60000 ? Theme.red : Theme.cyan
                                font.family: Theme.monoFamily
                                font.pixelSize: 10
                            }
                        }

                        ManiaButton {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: -4
                            text: "STOP"
                            danger: true
                            fontSize: 11
                            barHeight: 22
                            popRoom: 8
                            hPadding: 10
                            slant: 6
                            shadowSize: 2
                            onClicked: {
                                Notes.clearNoteTimer(Notes.selectedId)
                                root.loadSelected()
                            }
                        }

                        // Progress strip under active countdown
                        Item {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 5
                            Rectangle { anchors.fill: parent; color: Theme.tagFill }
                            Rectangle {
                                width: parent.width * (root.selectedTotalMs > 0 ? Math.max(0, Math.min(1, root.selRemaining / root.selectedTotalMs)) : 0)
                                height: parent.height
                                color: root.selRemaining <= 60000 ? Theme.red : Theme.green
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 2
                    color: Theme.tagFill
                }

                Item {
                    width: parent.width
                    height: Math.max(96, parent.height - (root.hasSelectedTimer ? 124 : 114))

                    Flickable {
                        id: editorFlick
                        anchors.fill: parent
                        contentWidth: width
                        contentHeight: Math.max(height, bodyInput.paintedHeight + 24)
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                    TextEdit {
                        id: bodyInput
                        width: editorFlick.width
                        height: Math.max(editorFlick.height, paintedHeight + 24)
                        color: Theme.white
                        selectionColor: Theme.gold
                        selectedTextColor: Theme.ink
                        font.family: Theme.bodyFamily
                        font.pixelSize: 15
                        wrapMode: TextEdit.Wrap
                        selectByMouse: true
                        onTextChanged: if (!root.syncing) saveTimer.restart()
                        onCursorRectangleChanged: {
                            const r = cursorRectangle
                            if (r.y < editorFlick.contentY) {
                                editorFlick.contentY = Math.max(0, r.y - 12)
                            } else if (r.y + r.height > editorFlick.contentY + editorFlick.height) {
                                editorFlick.contentY = Math.max(0, r.y + r.height - editorFlick.height + 16)
                            }
                        }
                    }
                }

                ManiaScrollBar { flick: editorFlick }
                }
            }

            Column {
                anchors.centerIn: parent
                visible: Notes.selectedId < 0
                spacing: 14

                PixelIcon { anchors.horizontalCenter: parent.horizontalCenter; kind: "star"; size: 48 }
                CutoutText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "CREATE A NOTE"
                    color: Theme.gold
                    outlineColor: Theme.ink
                    shadowColor: Theme.ink
                    outlineWidth: 2.5
                    shadowX: 2
                    shadowY: 2.5
                    shadowSteps: 2
                    font.family: Theme.logoFamily
                    font.pixelSize: 22
                }
                ManiaButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "+ NEW NOTE"
                    accent: true
                    fontSize: 15
                    barHeight: 30
                    popRoom: 14
                    slant: 10
                    shadowSize: 4
                    onClicked: {
                        Notes.createNote("NEW NOTE", "")
                        notesList.positionViewAtBeginning()
                    }
                }
            }
        }

        CutoutText {
            x: 28
            y: -4
            text: "EDITOR"
            color: Theme.white
            outlineColor: Theme.ink
            shadowColor: Theme.ink
            outlineWidth: 2.5
            shadowX: 2
            shadowY: 2.5
            shadowSteps: 2
            font.family: Theme.displayFamily
            font.pixelSize: 22
        }
    }
}
