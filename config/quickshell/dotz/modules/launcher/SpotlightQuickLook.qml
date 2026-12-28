import QtQuick
import Quickshell.Io
import Quickshell.Widgets
import qs.theme
import qs.services

// Ctrl+Y Quick Look side preview pane for Files, Images, Notes, Windows, and Settings.
// Zero network requests, clamped image sourceSize (480x360, cache: false), bounded text read.
Rectangle {
    id: ql

    property var item: null
    readonly property bool isImageFile: {
        if (!item || item.kind !== "file" || !item.path) return false
        return /\.(png|jpe?g|webp|gif|bmp|svg)$/i.test(String(item.path))
    }
    readonly property bool isTextFile: !!item && item.kind === "file" && !isImageFile

    color: Theme.surfaceDark
    border.color: Theme.gridLine
    border.width: 1.5
    radius: Theme.chromeIsSlanted ? 0 : 8
    clip: true

    FileView {
        id: filePeek
        path: ql.isTextFile ? String(ql.item.path) : ""
        blockLoading: false
        printErrors: false
    }

    Column {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            width: parent.width
            text: ql.item ? String(ql.item.kind || "ITEM").toUpperCase() + "  ·  QUICK LOOK" : "QUICK LOOK"
            color: Theme.gold
            font.family: Theme.uiMonoFamily
            font.pixelSize: 10
            font.bold: true
        }

        Text {
            width: parent.width
            text: ql.item ? String(ql.item.name || "") : "Select an item"
            color: Theme.uiText
            font.family: Theme.uiMonoFamily
            font.pixelSize: 13
            font.bold: true
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        Rectangle { width: parent.width; height: 1; color: Theme.gridLine }

        // Image file preview
        Rectangle {
            visible: ql.isImageFile
            width: parent.width
            height: Math.max(120, parent.height - 96)
            color: Theme.ink
            border.color: Theme.gridLine
            border.width: 1
            Image {
                anchors.fill: parent; anchors.margins: 4
                source: ql.isImageFile ? PluginManager.fileUrl(ql.item.path) : ""
                sourceSize.width: 480
                sourceSize.height: 360
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
            }
        }

        // Text / Code file preview (first 8 KB)
        Flickable {
            visible: ql.isTextFile
            width: parent.width
            height: Math.max(80, parent.height - 96)
            contentWidth: width
            contentHeight: fileTxt.implicitHeight
            clip: true
            Text {
                id: fileTxt
                width: parent.width
                wrapMode: Text.WrapAnywhere
                text: {
                    if (!ql.isTextFile) return ""
                    const t = String(filePeek.text() || "")
                    return t ? t.slice(0, 8192) : "(empty or binary file)"
                }
                color: Theme.uiText
                font.family: Theme.uiMonoFamily
                font.pixelSize: 10
                textFormat: Text.PlainText
            }
        }

        // Note body preview
        Flickable {
            visible: !!ql.item && ql.item.kind === "note"
            width: parent.width
            height: Math.max(80, parent.height - 96)
            contentWidth: width
            contentHeight: noteTxt.implicitHeight
            clip: true
            Text {
                id: noteTxt
                width: parent.width
                wrapMode: Text.Wrap
                text: (ql.item && ql.item.body) ? String(ql.item.body) : "(empty note)"
                color: Theme.uiText
                font.family: Theme.uiMonoFamily
                font.pixelSize: 11
                textFormat: Text.PlainText
            }
        }

        // Window / Setting / Generic metadata
        Column {
            visible: !!ql.item && !ql.isImageFile && !ql.isTextFile && ql.item.kind !== "note"
            width: parent.width
            spacing: 6

            IconImage {
                visible: !!(ql.item && ql.item.icon)
                source: (ql.item && ql.item.icon) ? SpotlightEngine.iconSource(ql.item.icon) : ""
                implicitSize: 42
            }

            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: ql.item ? String(ql.item.sub || "") : ""
                color: Theme.uiTextSub
                font.family: Theme.uiMonoFamily
                font.pixelSize: 11
                textFormat: Text.PlainText
            }
        }
    }
}
