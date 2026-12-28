import QtQuick
import qs.theme
import qs.services
import qs.core.kit

// Skin-neutral Notes & countdown timers surface powered by core/kit.
Item {
    id: root

    property string searchQuery: ""
    readonly property var currentNote: Notes.getSelected()

    implicitWidth: 520
    implicitHeight: 340

    Row {
        anchors.fill: parent
        spacing: 12

        // Left: note list + search + new button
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
                        Notes.createNote("New Note", "")
                    }
                }

                Flickable {
                    id: noteFlick
                    width: parent.width
                    height: Math.max(40, parent.height - 36)
                    contentHeight: noteListCol.implicitHeight
                    clip: true

                    Column {
                        id: noteListCol
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: Notes.model
                            Rectangle {
                                required property var model
                                readonly property bool sel: Notes.selectedId === model.id
                                width: parent.width
                                height: 44
                                radius: 6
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
                                        text: model.title || "Untitled"
                                        color: Theme.uiText
                                        font.family: Theme.uiMonoFamily
                                        font.pixelSize: 11
                                        font.bold: true
                                        textFormat: Text.PlainText
                                    }
                                    Text {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: model.dueAt > 0
                                            ? Notes.formatRemaining(Notes.remainingMs(model.dueAt))
                                            : (String(model.body || "").split("\n")[0] || "Empty note")
                                        color: model.dueAt > 0 ? Theme.warning : Theme.uiTextSub
                                        font.family: Theme.uiMonoFamily
                                        font.pixelSize: 10
                                        textFormat: Text.PlainText
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Notes.selectedId = model.id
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
                visible: !root.currentNote
                anchors.centerIn: parent
                text: "Select or create a note."
                color: Theme.uiTextSub
                font.family: Theme.uiMonoFamily
                font.pixelSize: 12
            }

            Column {
                visible: !!root.currentNote
                anchors.fill: parent
                spacing: 8

                Rectangle {
                    width: parent.width
                    height: 30
                    radius: 6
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
                        text: root.currentNote ? String(root.currentNote.title || "") : ""
                        onTextEdited: {
                            if (root.currentNote) Notes.updateNote(root.currentNote.id, text, bodyEdit.text)
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: Math.max(80, parent.height - 82)
                    radius: 6
                    color: Theme.surface
                    border.color: bodyEdit.activeFocus ? Theme.accent : Theme.border
                    border.width: 1
                    clip: true

                    Flickable {
                        anchors.fill: parent
                        anchors.margins: 8
                        contentHeight: Math.max(height, bodyEdit.implicitHeight)
                        TextEdit {
                            id: bodyEdit
                            width: parent.width
                            wrapMode: TextEdit.Wrap
                            color: Theme.uiText
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 11
                            text: root.currentNote ? String(root.currentNote.body || "") : ""
                            onTextChanged: {
                                if (activeFocus && root.currentNote) {
                                    Notes.updateNote(root.currentNote.id, titleEdit.text, text)
                                }
                            }
                        }
                    }
                }

                Flow {
                    width: parent.width
                    spacing: 6
                    DotzButton {
                        text: "+5m"
                        compact: true
                        onClicked: if (root.currentNote) Notes.setNoteTimer(root.currentNote.id, 5)
                    }
                    DotzButton {
                        text: "+15m"
                        compact: true
                        onClicked: if (root.currentNote) Notes.setNoteTimer(root.currentNote.id, 15)
                    }
                    DotzButton {
                        visible: !!(root.currentNote && root.currentNote.dueAt > 0)
                        text: "Clear Timer"
                        compact: true
                        variant: "ghost"
                        onClicked: if (root.currentNote) Notes.clearNoteTimer(root.currentNote.id)
                    }
                    DotzButton {
                        text: "Delete"
                        compact: true
                        variant: "danger"
                        onClicked: if (root.currentNote) Notes.removeNote(root.currentNote.id)
                    }
                }
            }
        }
    }
}
