import QtQuick
import qs.theme
import qs.services
import qs.core.kit

// Skin-neutral Notes & countdown timers surface powered by core/kit.
// Uses typed ListModel roles (timerDueAt) and debounced disk persistence.
Item {
    id: root

    property bool _syncing: false
    property int _loadedId: -1
    property double _loadedTimerDueAt: 0

    implicitWidth: 520
    implicitHeight: 340

    function loadSelected() {
        const n = Notes.getSelected()
        root._syncing = true
        if (n) {
            root._loadedId = n.id
            root._loadedTimerDueAt = Number(n.timerDueAt) || 0
            titleEdit.text = String(n.title || "")
            bodyEdit.text = String(n.body || "")
        } else {
            root._loadedId = -1
            root._loadedTimerDueAt = 0
            titleEdit.text = ""
            bodyEdit.text = ""
        }
        root._syncing = false
    }

    function flushSave() {
        if (saveTimer.running) {
            saveTimer.stop()
            if (root._loadedId >= 0) Notes.updateNote(root._loadedId, titleEdit.text, bodyEdit.text)
        }
    }

    Timer {
        id: saveTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (root._loadedId >= 0) Notes.updateNote(root._loadedId, titleEdit.text, bodyEdit.text)
        }
    }

    Connections {
        target: Notes
        function onSelectedIdChanged() {
            root.flushSave()
            root.loadSelected()
        }
        function onActiveTimerCountChanged() {
            root.loadSelected()
        }
    }

    Component.onCompleted: root.loadSelected()
    onVisibleChanged: if (!visible) root.flushSave()
    Component.onDestruction: root.flushSave()

    Row {
        anchors.fill: parent
        spacing: 12

        // Left: note list + new button
        DotzCard {
            width: Math.min(200, Math.max(140, parent.width * 0.36))
            height: parent.height
            padding: 10

            Column {
                anchors.fill: parent
                spacing: 8

                DotzButton {
                    width: parent.width
                    text: "+ New Note"
                    variant: "primary"
                    compact: true
                    onClicked: {
                        root.flushSave()
                        Notes.createNote("New Note", "")
                    }
                }

                Flickable {
                    id: noteFlick
                    width: parent.width
                    height: Math.max(40, parent.height - 36)
                    contentWidth: width
                    contentHeight: noteListCol.implicitHeight
                    clip: true

                    Column {
                        id: noteListCol
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: Notes.model
                            Rectangle {
                                id: noteRow
                                required property int id
                                required property string title
                                required property string body
                                required property double timerDueAt
                                readonly property bool sel: Notes.selectedId === noteRow.id
                                width: parent.width
                                height: 44
                                radius: Theme.radius > 0 ? 6 : 0
                                color: sel ? Theme.surfaceHover : Theme.surface
                                border.color: sel ? Theme.accent : Theme.border
                                border.width: 1

                                Column {
                                    anchors.fill: parent
                                    anchors.margins: 7
                                    spacing: 1
                                    Text {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: noteRow.title || "Untitled"
                                        color: Theme.uiText
                                        font.family: Theme.uiMonoFamily
                                        font.pixelSize: 11
                                        font.bold: true
                                        textFormat: Text.PlainText
                                    }
                                    Text {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: noteRow.timerDueAt > 0
                                            ? Notes.formatRemaining(Notes.remainingMs(noteRow.timerDueAt))
                                            : (String(noteRow.body || "").split("\n")[0] || "Empty note")
                                        color: noteRow.timerDueAt > 0 ? Theme.warning : Theme.uiTextSub
                                        font.family: Theme.uiMonoFamily
                                        font.pixelSize: 10
                                        textFormat: Text.PlainText
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Notes.selectedId = noteRow.id
                                }
                            }
                        }
                    }

                    DotzScrollBar { flick: noteFlick }
                }
            }
        }

        // Right: note editor
        DotzCard {
            width: Math.max(160, parent.width - Math.min(200, Math.max(140, parent.width * 0.36)) - 12)
            height: parent.height
            padding: 12

            Text {
                visible: root._loadedId < 0
                anchors.centerIn: parent
                text: "Select or create a note."
                color: Theme.uiTextSub
                font.family: Theme.uiMonoFamily
                font.pixelSize: 12
            }

            Column {
                visible: root._loadedId >= 0
                anchors.fill: parent
                spacing: 8

                Rectangle {
                    width: parent.width
                    height: 30
                    radius: Theme.radius > 0 ? 6 : 0
                    color: Theme.surface
                    border.color: titleEdit.activeFocus ? Theme.accent : Theme.border
                    border.width: 1

                    TextInput {
                        id: titleEdit
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: Text.AlignVCenter
                        color: Theme.uiText
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 12
                        font.bold: true
                        onTextChanged: if (!root._syncing && root._loadedId >= 0) saveTimer.restart()
                    }
                }

                Rectangle {
                    width: parent.width
                    height: Math.max(80, parent.height - 82)
                    radius: Theme.radius > 0 ? 6 : 0
                    color: Theme.surface
                    border.color: bodyEdit.activeFocus ? Theme.accent : Theme.border
                    border.width: 1
                    clip: true

                    Flickable {
                        anchors.fill: parent
                        anchors.margins: 8
                        contentWidth: width
                        contentHeight: Math.max(height, bodyEdit.implicitHeight)
                        TextEdit {
                            id: bodyEdit
                            width: parent.width
                            wrapMode: TextEdit.Wrap
                            color: Theme.uiText
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 11
                            onTextChanged: if (!root._syncing && root._loadedId >= 0) saveTimer.restart()
                        }
                    }
                }

                Flow {
                    width: parent.width
                    spacing: 6
                    DotzButton {
                        text: "+5m"
                        compact: true
                        onClicked: {
                            if (root._loadedId >= 0) {
                                root.flushSave()
                                Notes.setNoteTimer(root._loadedId, 5)
                                root.loadSelected()
                            }
                        }
                    }
                    DotzButton {
                        text: "+15m"
                        compact: true
                        onClicked: {
                            if (root._loadedId >= 0) {
                                root.flushSave()
                                Notes.setNoteTimer(root._loadedId, 15)
                                root.loadSelected()
                            }
                        }
                    }
                    DotzButton {
                        visible: root._loadedTimerDueAt > 0
                        text: "Clear Timer"
                        compact: true
                        variant: "ghost"
                        onClicked: {
                            if (root._loadedId >= 0) {
                                Notes.clearNoteTimer(root._loadedId)
                                root.loadSelected()
                            }
                        }
                    }
                    DotzButton {
                        text: "Delete"
                        compact: true
                        variant: "danger"
                        onClicked: {
                            if (root._loadedId >= 0) {
                                saveTimer.stop()
                                Notes.removeNote(root._loadedId)
                                root.loadSelected()
                            }
                        }
                    }
                }
            }
        }
    }
}
