import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.services
import "../../utils/clipUtils.js" as ClipUtils

// Clean, scannable Two-Pane Clipboard Studio Left List:
//   - Inline group headers (PINNED & VAULT, PASTE STACK, TODAY, YESTERDAY, EARLIER)
//   - Rich visual glance per item type (image thumb, favicon w/ darkIcon backing, color swatch, code lang, JWT, epoch, secret)
//   - Generous hover quick rail (Star, Lock, +Q Stack, Delete)
//   - Zero Canvas FBOs, clamped 96x96 thumbs, URI-encoded file:// URLs
ListView {
    id: lv

    property var items: []
    property int selectedIndex: 0

    signal rowHovered(int idx)
    signal rowClicked(int idx, bool directPaste)
    signal requestLock(int id, string mode)
    signal requestEdit(int id)

    clip: true
    spacing: 4
    model: lv.items
    boundsBehavior: Flickable.StopAtBounds

    function groupLabel(row) {
        if (!row) return ""
        if (row.stackPos && row.stackPos > 0) return "PASTE STACK"
        if (row.favorite || row.locked) return "PINNED & VAULT"
        const ts = Number(row.timestamp) || 0
        if (ts <= 0) return "EARLIER"
        const d = new Date(ts)
        const now = new Date()
        const dk = d.getFullYear() + "-" + d.getMonth() + "-" + d.getDate()
        const tk = now.getFullYear() + "-" + now.getMonth() + "-" + now.getDate()
        if (dk === tk) return "TODAY"
        const y = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1)
        const yk = y.getFullYear() + "-" + y.getMonth() + "-" + y.getDate()
        if (dk === yk) return "YESTERDAY"
        return "EARLIER"
    }

    onSelectedIndexChanged: {
        if (lv.selectedIndex >= 0 && lv.selectedIndex < lv.count) {
            lv.positionViewAtIndex(lv.selectedIndex, ListView.Contain)
        }
    }

    delegate: Column {
        id: wrap
        required property var modelData
        required property int index
        readonly property string myGroup: lv.groupLabel(wrap.modelData)
        readonly property string prevGroup: wrap.index > 0 ? lv.groupLabel(lv.items[wrap.index - 1]) : ""
        readonly property bool showHeader: myGroup !== prevGroup
        readonly property bool sel: wrap.index === lv.selectedIndex
        readonly property bool lockedMasked: !!wrap.modelData.locked && !wrap.modelData.unlocked
        readonly property bool isDiffMark: Clipboard.diffMarkId === wrap.modelData.id
        width: lv.width
        spacing: 2

        Text {
            visible: wrap.showHeader
            topPadding: wrap.index === 0 ? 2 : 8
            leftPadding: 4
            text: wrap.myGroup
            color: wrap.myGroup === "PASTE STACK" ? Theme.gold : (wrap.myGroup === "PINNED & VAULT" ? Theme.cyan : Theme.uiTextDim)
            font.family: Theme.uiMonoFamily
            font.pixelSize: 9
            font.bold: true
        }

        Rectangle {
            width: wrap.width
            height: wrap.modelData.isImage ? 58 : 52
            radius: Theme.chromeIsSlanted ? 0 : 6
            color: wrap.sel ? Qt.alpha(Theme.blue, 0.34) : (rowM.containsMouse ? Theme.surfaceHover : Theme.surfaceDeep)
            border.color: wrap.isDiffMark ? Theme.green : (wrap.sel ? Theme.gold : (wrap.modelData.sensitive && !wrap.lockedMasked ? Theme.red : Theme.gridLine))
            border.width: (wrap.sel || wrap.isDiffMark) ? 2 : 1

            // Left accent bar
            Rectangle {
                visible: wrap.sel
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: 3; color: Theme.gold
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 10

                // Stack number badge
                Rectangle {
                    visible: !!(wrap.modelData.stackPos > 0)
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20; height: 20; radius: 10
                    color: Theme.gold
                    Text { anchors.centerIn: parent; text: String(wrap.modelData.stackPos); color: Theme.onSecondary; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                }

                // Lead visual slot
                Rectangle {
                    id: lead
                    anchors.verticalCenter: parent.verticalCenter
                    width: wrap.modelData.isImage ? 44 : 30
                    height: wrap.modelData.isImage ? 40 : 30
                    radius: wrap.modelData.isUrl ? 15 : 5
                    color: (wrap.modelData.isUrl && wrap.modelData.darkIcon)
                        ? Theme.white
                        : (wrap.modelData.clipType === "color" && wrap.modelData.colorInfo && !wrap.lockedMasked ? wrap.modelData.colorInfo.hex : Theme.ink)
                    border.color: wrap.lockedMasked ? Theme.red : (wrap.modelData.isUrl ? Theme.cyan : Theme.gridLine)
                    border.width: 1
                    clip: true

                    Image {
                        visible: !!wrap.modelData.isImage && !wrap.lockedMasked && !!(wrap.modelData.thumbPath)
                        anchors.fill: parent
                        source: (wrap.modelData.isImage && wrap.modelData.thumbPath) ? PluginManager.fileUrl(wrap.modelData.thumbPath) : ""
                        sourceSize.width: 96; sourceSize.height: 96
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true; cache: true
                    }
                    Image {
                        visible: !!wrap.modelData.isUrl && !wrap.lockedMasked && !!(wrap.modelData.previewPath)
                        anchors.fill: parent; anchors.margins: 4
                        source: (wrap.modelData.isUrl && wrap.modelData.previewPath) ? PluginManager.fileUrl(wrap.modelData.previewPath) : ""
                        sourceSize.width: 64; sourceSize.height: 64
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true; cache: true
                        onStatusChanged: if (status === Image.Error && wrap.modelData.previewPath) Clipboard.markPreviewMissing(wrap.modelData.id)
                    }
                    Text {
                        visible: wrap.lockedMasked || (!wrap.modelData.isImage && !(wrap.modelData.isUrl && wrap.modelData.previewPath) && wrap.modelData.clipType !== "color")
                        anchors.centerIn: parent
                        text: wrap.lockedMasked ? "🔒"
                            : (wrap.modelData.isUrl ? (wrap.modelData.domain || "L").charAt(0).toUpperCase()
                            : (wrap.modelData.clipType === "jwt" ? "JWT"
                            : (wrap.modelData.clipType === "epoch" ? "⏱"
                            : (wrap.modelData.codeLang ? wrap.modelData.codeLang.slice(0, 3) : (wrap.modelData.favorite ? "★" : "T")))))
                        color: wrap.lockedMasked ? Theme.red : (wrap.modelData.favorite ? Theme.gold : Theme.cyan)
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: wrap.modelData.clipType === "jwt" || wrap.modelData.codeLang ? 9 : 12
                        font.bold: true
                    }
                }

                // Title + metadata line
                Column {
                    width: Math.max(80, parent.width - (wrap.modelData.stackPos > 0 ? 30 : 0) - lead.width - (quickRail.visible ? quickRail.width + 12 : 0) - 20)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: {
                            if (wrap.lockedMasked) return "••••••••  Argon2id Locked"
                            if (wrap.modelData.isImage) return (wrap.modelData.imgWidth && wrap.modelData.imgHeight ? (wrap.modelData.imgWidth + "×" + wrap.modelData.imgHeight + " ") : "") + (wrap.modelData.imgFormat || "IMAGE")
                            if (wrap.modelData.isUrl && wrap.modelData.linkTitle) return wrap.modelData.linkTitle
                            return String(wrap.modelData.text || "").replace(/\s+/g, " ").trim()
                        }
                        color: wrap.lockedMasked ? Theme.red : Theme.uiText
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 11
                        font.bold: wrap.sel || !!wrap.modelData.favorite
                    }

                    Row {
                        width: parent.width
                        spacing: 6
                        Text {
                            text: {
                                if (wrap.modelData.isImage) return ClipUtils.formatBytes(wrap.modelData.imgBytes) + (wrap.modelData.ocrText ? " · OCR" : "")
                                if (wrap.modelData.isUrl) return wrap.modelData.domain || "LINK"
                                if (wrap.modelData.sensitive && !wrap.lockedMasked) return "⚠ SECRET"
                                if (wrap.modelData.clipType === "jwt") return "JWT"
                                if (wrap.modelData.clipType === "epoch") return "EPOCH"
                                if (wrap.modelData.codeLang) return wrap.modelData.codeLang
                                return String(wrap.modelData.stamp || "")
                            }
                            color: wrap.modelData.sensitive && !wrap.lockedMasked ? Theme.red : Theme.uiTextSub
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 9
                            font.bold: !!wrap.modelData.sensitive
                        }
                        Text {
                            visible: !!(wrap.modelData.tagsCsv)
                            text: "#" + String(wrap.modelData.tagsCsv || "").split(",").join(" #")
                            color: Theme.cyan
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 9
                            elide: Text.ElideRight
                        }
                    }
                }

                // Hover/selection quick rail
                Row {
                    id: quickRail
                    visible: wrap.sel || rowM.containsMouse
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3

                    Rectangle {
                        width: 22; height: 22; radius: 4; color: wrap.modelData.favorite ? Theme.gold : Theme.tagFill
                        Text { anchors.centerIn: parent; text: "★"; color: wrap.modelData.favorite ? Theme.onSecondary : Theme.uiText; font.pixelSize: 10 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.toggleFavorite(wrap.modelData.id) }
                    }
                    Rectangle {
                        width: 22; height: 22; radius: 4; color: wrap.modelData.stackPos > 0 ? Theme.gold : Theme.tagFill
                        Text { anchors.centerIn: parent; text: "+Q"; color: wrap.modelData.stackPos > 0 ? Theme.onSecondary : Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 8; font.bold: true }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.toggleStack(wrap.modelData.id) }
                    }
                    Rectangle {
                        visible: !wrap.modelData.isImage && !wrap.lockedMasked
                        width: 22; height: 22; radius: 4; color: Theme.tagFill
                        Text { anchors.centerIn: parent; text: "✎"; color: Theme.uiText; font.pixelSize: 10 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: lv.requestEdit(wrap.modelData.id) }
                    }
                    Rectangle {
                        width: 22; height: 22; radius: 4; color: wrap.modelData.locked ? Theme.red : Theme.tagFill
                        Text { anchors.centerIn: parent; text: "🔒"; color: Theme.white; font.pixelSize: 9 }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: lv.requestLock(wrap.modelData.id, wrap.lockedMasked ? "unlock" : (wrap.modelData.locked ? "removelock" : "set"))
                        }
                    }
                    Rectangle {
                        visible: !wrap.lockedMasked
                        width: 22; height: 22; radius: 4; color: Qt.alpha(Theme.red, 0.75)
                        Text { anchors.centerIn: parent; text: "×"; color: Theme.onDanger; font.pixelSize: 12; font.bold: true }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.removeEntry(wrap.modelData.id) }
                    }
                }
            }

            MouseArea {
                id: rowM
                anchors.fill: parent
                z: -1
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: lv.rowHovered(wrap.index)
                onClicked: (m) => lv.rowClicked(wrap.index, !!(m.modifiers & Qt.ShiftModifier))
            }
        }
    }
}
