import QtQuick
import qs.theme
import qs.services

// Contextual bottom shortcut hint bar + interactive Paste Stack counter pill.
Rectangle {
    id: bar

    property string mode: "apps"
    property var currentItem: null
    property bool quickLookOpen: false

    signal requestActionPanel()
    signal requestQuickLook()

    height: 28
    color: Theme.surfaceDeep
    border.color: Theme.gridLine
    border.width: 1
    radius: Theme.chromeIsSlanted ? 0 : 6

    readonly property string hintText: {
        const it = bar.currentItem
        if (bar.mode === "clipboard" || bar.mode === "fav") {
            return "↵ Copy · ⇧↵ Paste · ^Space Stack · ^E Edit · ^M Diff · ^T Tag · ^S Star · ^L Lock · ^K Actions"
        }
        if (it && it.kind === "window") return "↵ Focus · ^D Close · ^K Actions · Tab Mode · Esc Close"
        if (it && it.kind === "file") return "↵ Open · ⇧↵ Folder · ^Y Preview · ^K Actions · Tab Mode"
        if (it && it.kind === "calc") return "↵ Copy · ⇧↵ Chain · ^K Actions · Esc Close"
        if (bar.mode === "emoji" || bar.mode === "kaomoji") return "↵ Copy · ⇧↵ Paste · ^↵ Keep Open · Tab Mode · Esc Close"
        return "↵ Launch · ⇧↵ Terminal · ^↵ Keep Open · ^Y Preview · ^K Actions · Tab Mode"
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.right: stackRow.visible ? stackRow.left : parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Text {
            width: parent.width
            text: bar.hintText
            color: Theme.uiTextSub
            font.family: Theme.uiMonoFamily
            font.pixelSize: 10
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }

    Row {
        id: stackRow
        visible: Clipboard.stackIds.length > 0
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Rectangle {
            height: 20
            width: stLbl.implicitWidth + 12
            radius: Theme.chromeIsSlanted ? 0 : 4
            color: Theme.gold
            border.color: Theme.ink
            border.width: 1
            Text {
                id: stLbl
                anchors.centerIn: parent
                text: "STACK " + Clipboard.stackIds.length
                color: Theme.onSecondary
                font.family: Theme.uiMonoFamily
                font.pixelSize: 9
                font.bold: true
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.pasteNext() }
        }

        Rectangle {
            height: 20
            width: mgLbl.implicitWidth + 10
            radius: Theme.chromeIsSlanted ? 0 : 4
            color: Theme.blue
            Text { id: mgLbl; anchors.centerIn: parent; text: "MERGE"; color: Theme.onAccent; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.pasteStackMerged("\n") }
        }

        Rectangle {
            height: 20
            width: 20
            radius: Theme.chromeIsSlanted ? 0 : 4
            color: Theme.red
            Text { anchors.centerIn: parent; text: "×"; color: Theme.onDanger; font.pixelSize: 11; font.bold: true }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.clearStack() }
        }
    }
}
