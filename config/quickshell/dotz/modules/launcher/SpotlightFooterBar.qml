import QtQuick
import qs.theme
import qs.components
import qs.services

// Expressive Sonic Mania bottom shortcut hint bar + interactive Paste Stack pills.
Slant {
    id: bar

    property string mode: "apps"
    property var currentItem: null
    property bool quickLookOpen: false

    signal requestActionPanel()
    signal requestQuickLook()

    height: 28
    slant: 8
    fill: Theme.ink
    borderColor: Theme.gold
    borderWidth: 1.5
    shadowVisible: false
    padLeft: 12
    padRight: 10

    readonly property string hintText: {
        const it = bar.currentItem
        if (bar.mode === "clipboard" || bar.mode === "fav") {
            return "↵ COPY · ⇧↵ PASTE · ^SPACE STACK · ^E EDIT · ^M DIFF · ^T TAG · ^S STAR · ^L LOCK · ^K ACT"
        }
        if (it && it.kind === "window") return "↵ FOCUS · ^D CLOSE · ^K ACTIONS · TAB MODE · ESC CLOSE"
        if (it && it.kind === "file") return "↵ OPEN · ⇧↵ FOLDER · ^Y PREVIEW · ^K ACTIONS · TAB MODE"
        if (it && it.kind === "calc") return "↵ COPY · ⇧↵ CHAIN · ^K ACTIONS · ESC CLOSE"
        if (bar.mode === "emoji" || bar.mode === "kaomoji") return "↵ COPY · ⇧↵ PASTE · ^↵ KEEP OPEN · TAB MODE · ESC CLOSE"
        return "↵ LAUNCH · ⇧↵ TERM · ^↵ KEEP OPEN · ^Y PREVIEW · ^K ACTIONS · TAB MODE"
    }

    Text {
        anchors.left: parent.left
        anchors.right: stackRow.visible ? stackRow.left : parent.right
        anchors.rightMargin: stackRow.visible ? 8 : 0
        anchors.verticalCenter: parent.verticalCenter
        text: bar.hintText
        color: Theme.gold
        font.family: Theme.monoFamily
        font.pixelSize: 9
        font.bold: true
        elide: Text.ElideRight
        textFormat: Text.PlainText
    }

    Row {
        id: stackRow
        visible: Clipboard.stackIds.length > 0
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5

        Slant {
            height: 20
            width: stLbl.implicitWidth + 14
            slant: 5
            fill: Theme.gold
            borderColor: Theme.ink
            borderWidth: 1
            shadowVisible: false
            Text {
                id: stLbl
                anchors.centerIn: parent
                text: "STACK " + Clipboard.stackIds.length
                color: Theme.ink
                font.family: Theme.monoFamily
                font.pixelSize: 9
                font.bold: true
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.pasteNext() }
        }

        Slant {
            height: 20
            width: mgLbl.implicitWidth + 14
            slant: 5
            fill: Theme.blue
            borderColor: Theme.gold
            borderWidth: 1
            shadowVisible: false
            Text { id: mgLbl; anchors.centerIn: parent; text: "MERGE"; color: Theme.white; font.family: Theme.monoFamily; font.pixelSize: 9; font.bold: true }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.pasteStackMerged("\n") }
        }

        Rectangle {
            height: 20
            width: 20
            radius: 10
            color: Theme.red
            border.color: Theme.ink
            border.width: 1
            Text { anchors.centerIn: parent; text: "X"; color: Theme.ink; font.family: Theme.displayFamily; font.pixelSize: 10 }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.clearStack() }
        }
    }
}
