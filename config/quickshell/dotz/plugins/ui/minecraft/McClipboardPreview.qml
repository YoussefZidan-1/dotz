import QtQuick
import qs.theme
import qs.services
import qs.core.kit
import "components"

// Full-parity Minecraft Clipboard & Vault Studio Inspector!
// Zero hardcoded hexes, zero emojis, zero cross-plugin dependencies, zero relative escapes.
// Powered 100% by Clipboard.* facades, Theme.*, PluginManager.*, and Mc* primitives.
Rectangle {
    id: root

    property var item: null
    property bool editMode: false
    property bool tagMode: false
    property bool showDiff: false
    property string qrPath: ""
    property var _skipParams: ({})

    signal requestPw(string kind, int id)

    readonly property bool hasItem: !!root.item
    readonly property int itemId: root.item ? Number(root.item.id) : -1
    readonly property bool isLocked: !!(root.item && root.item.locked && !root.item.unlocked)
    readonly property bool isImage: !!(root.item && root.item.isImage)
    readonly property bool isUrl: !!(root.item && root.item.isUrl && !root.isLocked)
    readonly property bool isColor: !!(root.item && root.item.clipType === "color" && root.item.colorInfo && !root.isLocked)
    readonly property bool isJwt: !!(root.item && root.item.clipType === "jwt" && !root.isLocked)
    readonly property bool isEpoch: !!(root.item && root.item.clipType === "epoch" && !root.isLocked)
    readonly property bool isSensitive: !!(root.item && root.item.sensitive && !root.item.locked && !root.isImage)
    readonly property string rawText: {
        if (!root.item || root.isImage || root.isLocked) return ""
        return String(Clipboard.fullTextFor(root.itemId) || root.item.text || "")
    }
    readonly property var jwtInfo: root.isJwt ? Clipboard.decodeJwt(root.rawText) : null
    readonly property var epochInfo: root.isEpoch ? Clipboard.parseEpoch(root.rawText) : null
    readonly property var queryParams: root.isUrl ? Clipboard.parseQueryParams(root.rawText) : []
    readonly property var wcagInfo: root.isColor ? Clipboard.wcagBadges(root.item.colorInfo) : null
    readonly property var shades: root.isColor ? Clipboard.colorShades(root.item.colorInfo) : []
    readonly property var textStats: (!root.isImage && !root.isLocked) ? Clipboard.statsFor(root.rawText) : ({ chars: 0, words: 0, lines: 0 })
    readonly property var tags: {
        void Clipboard.metaVersion
        return root.itemId >= 0 ? Clipboard.tagsOf(root.itemId) : []
    }
    readonly property var diffRows: {
        void Clipboard.metaVersion
        if (!root.showDiff || Clipboard.diffMarkId < 0 || root.itemId < 0 || Clipboard.diffMarkId === root.itemId || root.isImage || root.isLocked)
            return []
        const aTxt = String(Clipboard.fullTextFor(Clipboard.diffMarkId) || "")
        return Clipboard.computeLineDiff(aTxt, root.rawText)
    }

    onItemIdChanged: {
        root.editMode = false
        root.tagMode = false
        root.showDiff = false
        root.qrPath = ""
        root._skipParams = ({})
    }

    function openEdit() {
        if (!root.item || root.isImage || root.item.locked) return
        editArea.text = root.rawText
        root.editMode = true
        root.tagMode = false
        editArea.forceActiveFocus()
    }

    function toggleTags() {
        if (!root.item || root.isLocked) return
        root.tagMode = !root.tagMode
        root.editMode = false
        if (root.tagMode) tagInput.forceActiveFocus()
    }

    color: Theme.bgAlt
    border.color: Theme.borderStrong
    border.width: 2
    clip: true

    Rectangle { x: 2; y: 2; width: parent.width - 4; height: 2; color: Theme.chromeInsetDark }
    Rectangle { x: 2; y: 2; width: 2; height: parent.height - 4; color: Theme.chromeInsetDark }
    Rectangle { x: 2; y: parent.height - 4; width: parent.width - 4; height: 2; color: Theme.chromeInsetLight }
    Rectangle { x: parent.width - 4; y: 2; width: 2; height: parent.height - 4; color: Theme.chromeInsetLight }

    // Empty state
    Column {
        visible: !root.hasItem
        anchors.centerIn: parent
        spacing: 8
        DotzIcon { anchors.horizontalCenter: parent.horizontalCenter; kind: "clipboard"; size: 28; color: Theme.uiTextSub }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Select a clipboard entry"
            color: Theme.uiTextSub
            font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true
        }
    }

    // Locked Vault state (single crisp pixel lock icon, zero emojis!)
    Column {
        visible: root.hasItem && root.isLocked
        anchors.centerIn: parent
        spacing: 10
        DotzIcon { anchors.horizontalCenter: parent.horizontalCenter; kind: "lock"; size: 36; color: Theme.secondary }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Vault Entry Locked"
            color: Theme.white
            font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Encrypted with Argon2id + XChaCha20-Poly1305"
            color: Qt.alpha(Theme.white, 0.72)
            font.family: Theme.uiMonoFamily; font.pixelSize: 9
        }
        McButton {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Unlock Vault Item"
            minWidth: 140; barHeight: 28; fontSize: 10; darkMode: true
            onClicked: root.requestPw("unlock", root.itemId)
        }
    }

    // Main Inspector content
    Flickable {
        visible: root.hasItem && !root.isLocked
        anchors.fill: parent
        anchors.margins: 12
        contentWidth: width
        contentHeight: pCol.implicitHeight + 12
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: pCol
            width: parent.width
            spacing: 9

            // Top metadata strip
            Item {
                width: parent.width
                height: 22

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Rectangle {
                        width: typeLbl.implicitWidth + 10; height: 18
                        color: root.isSensitive ? Theme.danger : Theme.track
                        border.color: Theme.border; border.width: 1
                        Text {
                            id: typeLbl; anchors.centerIn: parent
                            text: {
                                if (!root.item) return "TEXT"
                                if (root.isImage) return "IMAGE"
                                if (root.isJwt) return "JWT"
                                if (root.isEpoch) return "EPOCH"
                                if (root.isColor) return "COLOR"
                                if (root.isUrl) return "LINK"
                                if (root.item.codeLang) return String(root.item.codeLang).toUpperCase()
                                return "TEXT"
                            }
                            color: Theme.white
                            font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.hasItem ? (root.item.timestamp > 0 ? Clipboard.relativeTime(root.item.timestamp, Date.now()) : String(root.item.stamp || "")) : ""
                        color: Qt.alpha(Theme.white, 0.72)
                        font.family: Theme.uiMonoFamily; font.pixelSize: 9
                        textFormat: Text.PlainText
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    visible: root.itemId >= 0

                    Text {
                        visible: !root.isImage
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.textStats.chars + "c  •  " + root.textStats.words + "w  •  ~" + Clipboard.tokenEstimate(root.rawText) + " tok"
                        color: Qt.alpha(Theme.white, 0.65)
                        font.family: Theme.uiMonoFamily; font.pixelSize: 9
                    }
                }
            }

            // Secret Shield banner
            Rectangle {
                visible: root.isSensitive
                width: parent.width; height: 32
                color: Qt.alpha(Theme.danger, 0.25)
                border.color: Theme.danger; border.width: 1
                Row {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 6; spacing: 6
                    DotzIcon { anchors.verticalCenter: parent.verticalCenter; kind: "warning"; size: 12; color: Theme.secondary }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(60, parent.width - 104)
                        elide: Text.ElideRight
                        text: "Potential secret / API key detected"
                        color: Theme.white
                        font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                    }
                    McButton {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Lock Now"; minWidth: 70; barHeight: 22; fontSize: 9; darkMode: true
                        onClicked: root.requestPw("set", root.itemId)
                    }
                }
            }

            // Inline Tag Picker (Ctrl+T)
            Column {
                visible: root.tagMode
                width: parent.width; spacing: 6
                Row {
                    width: parent.width; spacing: 6
                    Rectangle {
                        width: Math.max(100, parent.width - 66); height: 26
                        color: Theme.track; border.color: Theme.border; border.width: 2
                        TextInput {
                            id: tagInput
                            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                            verticalAlignment: Text.AlignVCenter
                            color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                            Keys.onReturnPressed: {
                                if (text.trim()) { Clipboard.addTag(root.itemId, text); text = "" }
                            }
                            Text {
                                visible: tagInput.text.length === 0
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Add tag and press Enter..."
                                color: Qt.alpha(Theme.white, 0.5); font.family: Theme.uiMonoFamily; font.pixelSize: 9
                            }
                        }
                    }
                    McButton {
                        text: "Add"; minWidth: 60; barHeight: 26; fontSize: 10; darkMode: true
                        onClicked: { if (tagInput.text.trim()) { Clipboard.addTag(root.itemId, tagInput.text); tagInput.text = "" } }
                    }
                }
                Flow {
                    width: parent.width; spacing: 4
                    Repeater {
                        model: root.tags
                        McButton {
                            required property string modelData
                            text: modelData + " ×"; minWidth: 42; barHeight: 20; fontSize: 9
                            onClicked: Clipboard.removeTag(root.itemId, modelData)
                        }
                    }
                }
            }

            // Tag chips (read-only view)
            Flow {
                visible: !root.tagMode && root.tags.length > 0
                width: parent.width; spacing: 4
                Repeater {
                    model: root.tags
                    Rectangle {
                        required property string modelData
                        width: tgTxt.implicitWidth + 10; height: 18
                        color: Theme.track; border.color: Theme.border; border.width: 1
                        Text {
                            id: tgTxt; anchors.centerIn: parent
                            text: "#" + modelData
                            color: Theme.info; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                            textFormat: Text.PlainText
                        }
                    }
                }
            }

            // Inline Edit mode (Ctrl+E)
            Column {
                visible: root.editMode
                width: parent.width; spacing: 6
                Rectangle {
                    width: parent.width; height: 170
                    color: Theme.track; border.color: Theme.secondary; border.width: 2
                    Flickable {
                        anchors.fill: parent; anchors.margins: 6
                        contentWidth: width; contentHeight: editArea.implicitHeight + 12
                        clip: true
                        TextEdit {
                            id: editArea
                            width: parent.width
                            color: Theme.white
                            wrapMode: TextEdit.Wrap
                            font.family: Theme.uiMonoFamily; font.pixelSize: 11
                        }
                    }
                }
                Row {
                    spacing: 6
                    McButton { text: "Save Edit"; minWidth: 84; barHeight: 24; fontSize: 10; darkMode: true; onClicked: { if (Clipboard.updateEntryText(root.itemId, editArea.text)) root.editMode = false } }
                    McButton { text: "Cancel"; minWidth: 70; barHeight: 24; fontSize: 10; onClicked: root.editMode = false }
                }
            }

            // Image preview + OCR
            Column {
                visible: root.isImage && !root.editMode
                width: parent.width; spacing: 6
                Rectangle {
                    width: parent.width; height: 190
                    color: Theme.track; border.color: Theme.border; border.width: 2
                    Image {
                        anchors.fill: parent; anchors.margins: 4
                        source: (root.item && root.item.imagePath) ? PluginManager.fileUrl(root.item.imagePath) : ""
                        sourceSize.width: 480; sourceSize.height: 300
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true; cache: false
                    }
                }
                Text {
                    width: parent.width
                    text: root.item ? ((root.item.imgWidth ? (root.item.imgWidth + "×" + root.item.imgHeight) : "PNG") + "  •  " + Clipboard.formatBytes(root.item.imgBytes)) : ""
                    color: Qt.alpha(Theme.white, 0.78)
                    font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }
                Text {
                    visible: !!(root.item && root.item.ocrText)
                    width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight
                    text: root.item ? ("OCR: " + String(root.item.ocrText || "")) : ""
                    color: Theme.success
                    font.family: Theme.uiMonoFamily; font.pixelSize: 10; textFormat: Text.PlainText
                }
            }

            // Color swatch + WCAG badges + 5-step shades
            Column {
                visible: root.isColor && !root.editMode
                width: parent.width; spacing: 6
                Rectangle {
                    width: parent.width; height: 52
                    color: (root.item && root.item.colorInfo) ? root.item.colorInfo.hex : Theme.track
                    border.color: Theme.borderStrong; border.width: 2
                }
                Row {
                    spacing: 6
                    visible: !!root.wcagInfo
                    Text {
                        text: root.wcagInfo ? ("vs White: " + root.wcagInfo.whiteTag + "  •  vs Black: " + root.wcagInfo.blackTag) : ""
                        color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                    }
                }
                Row {
                    width: parent.width; spacing: 4
                    Repeater {
                        model: root.shades
                        Rectangle {
                            required property string modelData
                            width: Math.max(24, (parent.width - 16) / 5); height: 24
                            color: modelData; border.color: Theme.borderStrong; border.width: 1
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.copyText(modelData, "COLOR", false) }
                        }
                    }
                }
            }

            // JWT offline decoder
            Rectangle {
                visible: root.isJwt && !!root.jwtInfo && !root.editMode
                width: parent.width; height: jwtCol.implicitHeight + 14
                color: Theme.track; border.color: Theme.info; border.width: 1
                Column {
                    id: jwtCol; anchors.fill: parent; anchors.margins: 7; spacing: 3
                    Text { text: root.jwtInfo ? ("ALG: " + root.jwtInfo.alg + (root.jwtInfo.expText ? ("  •  " + root.jwtInfo.expText) : "")) : ""; color: Theme.secondary; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                    Text { width: parent.width; wrapMode: Text.Wrap; text: root.jwtInfo ? JSON.stringify(root.jwtInfo.payload, null, 2) : ""; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 9; textFormat: Text.PlainText }
                }
            }

            // Unix Epoch converter
            Rectangle {
                visible: root.isEpoch && !!root.epochInfo && !root.editMode
                width: parent.width; height: epCol.implicitHeight + 14
                color: Theme.track; border.color: Theme.success; border.width: 1
                Column {
                    id: epCol; anchors.fill: parent; anchors.margins: 7; spacing: 2
                    Text { text: root.epochInfo ? ("UTC: " + root.epochInfo.utc) : ""; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true; textFormat: Text.PlainText }
                    Text { text: root.epochInfo ? ("Local: " + root.epochInfo.local) : ""; color: Theme.success; font.family: Theme.uiMonoFamily; font.pixelSize: 9; textFormat: Text.PlainText }
                }
            }

            // Link query param cleaner
            Column {
                visible: root.isUrl && root.queryParams.length > 0 && !root.editMode
                width: parent.width; spacing: 5
                Text { text: "QUERY PARAMS (click to strip)"; color: Theme.info; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                Flow {
                    width: parent.width; spacing: 4
                    Repeater {
                        model: root.queryParams
                        McButton {
                            required property var modelData
                            readonly property bool skipped: !!root._skipParams[modelData.key]
                            text: (skipped ? "× " : "") + modelData.key
                            minWidth: 42; barHeight: 20; fontSize: 9
                            darkMode: skipped
                            onClicked: {
                                const next = Object.assign({}, root._skipParams)
                                if (next[modelData.key]) delete next[modelData.key]
                                else next[modelData.key] = true
                                root._skipParams = next
                            }
                        }
                    }
                }
                McButton {
                    visible: Object.keys(root._skipParams).length > 0
                    text: "Copy Filtered URL"; minWidth: 118; barHeight: 22; fontSize: 9; darkMode: true
                    onClicked: Clipboard.copyText(Clipboard.buildUrlWithoutParams(root.rawText, root._skipParams), "FILTERED URL", false)
                }
            }

            // Diff viewer
            Column {
                visible: root.showDiff && root.diffRows.length > 0 && !root.editMode
                width: parent.width; spacing: 2
                Text { text: "LINE DIFF (vs Marked Clip A)"; color: Theme.secondary; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                Repeater {
                    model: root.diffRows
                    Rectangle {
                        required property var modelData
                        width: pCol.width; height: 18
                        color: modelData.op === "add" ? Qt.alpha(Theme.success, 0.22) : (modelData.op === "del" ? Qt.alpha(Theme.danger, 0.22) : "transparent")
                        Text {
                            anchors.fill: parent; anchors.leftMargin: 4
                            verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
                            text: (modelData.op === "add" ? "+ " : (modelData.op === "del" ? "- " : "  ")) + String(modelData.text || "")
                            color: modelData.op === "add" ? Theme.success : (modelData.op === "del" ? Theme.danger : Qt.alpha(Theme.white, 0.7))
                            font.family: Theme.uiMonoFamily; font.pixelSize: 9; textFormat: Text.PlainText
                        }
                    }
                }
            }

            // Full text preview
            Rectangle {
                visible: !root.isImage && !root.editMode && !root.showDiff
                width: parent.width
                height: Math.min(180, Math.max(54, bodyTxt.implicitHeight + 14))
                color: Theme.track; border.color: Theme.border; border.width: 1
                clip: true
                Flickable {
                    anchors.fill: parent; anchors.margins: 7
                    contentWidth: width; contentHeight: bodyTxt.implicitHeight
                    clip: true
                    Text {
                        id: bodyTxt
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: root.rawText.slice(0, 6000)
                        color: Theme.white
                        font.family: Theme.uiMonoFamily; font.pixelSize: 10
                        textFormat: Text.PlainText
                    }
                }
            }

            // QR code output
            Rectangle {
                visible: root.qrPath.length > 0
                width: 120; height: 120
                color: Theme.white; border.color: Theme.borderStrong; border.width: 2
                Image {
                    anchors.fill: parent; anchors.margins: 6
                    source: root.qrPath ? PluginManager.fileUrl(root.qrPath) : ""
                    fillMode: Image.PreserveAspectFit; cache: false
                }
            }

            // Primary action bar (crisp DotzIcon pixel sprites + concise labels)
            Flow {
                width: parent.width; spacing: 5
                McButton { iconKind: "copy"; iconSize: 11; text: "Copy"; minWidth: 62; barHeight: 24; fontSize: 9; darkMode: true; onClicked: { if (root.isImage) Clipboard.copyImage(root.itemId); else Clipboard.copyText(root.rawText, "COPIED", false) } }
                McButton { visible: !root.isImage; iconKind: "paste"; iconSize: 11; text: "Paste"; minWidth: 64; barHeight: 24; fontSize: 9; onClicked: { Clipboard.pasteTextDirect(root.rawText, "PASTED", false); ShellState.closePanel() } }
                McButton { visible: !root.isImage && !root.item.locked; iconKind: "edit"; iconSize: 11; text: "Edit"; minWidth: 56; barHeight: 24; fontSize: 9; onClicked: root.openEdit() }
                McButton { iconKind: "tag"; iconSize: 11; text: "Tags"; minWidth: 58; barHeight: 24; fontSize: 9; darkMode: root.tagMode; onClicked: root.toggleTags() }
                McButton { visible: !root.isImage; iconKind: "diff"; iconSize: 11; text: Clipboard.diffMarkId === root.itemId ? "Diff A" : (Clipboard.diffMarkId >= 0 ? "Compare" : "Diff A"); minWidth: 70; barHeight: 24; fontSize: 9; darkMode: Clipboard.diffMarkId === root.itemId || root.showDiff; onClicked: { if (Clipboard.diffMarkId >= 0 && Clipboard.diffMarkId !== root.itemId) root.showDiff = !root.showDiff; else Clipboard.toggleDiffMark(root.itemId) } }
                McButton { iconKind: "stack"; iconSize: 11; text: root.item && Clipboard.stackPosition(root.itemId) > 0 ? ("#" + Clipboard.stackPosition(root.itemId)) : "Stack"; minWidth: 60; barHeight: 24; fontSize: 9; onClicked: Clipboard.toggleStack(root.itemId) }
                McButton { visible: !root.isImage; iconKind: "doc"; iconSize: 11; text: "Note"; minWidth: 58; barHeight: 24; fontSize: 9; onClicked: Clipboard.sendToNote(root.itemId) }
                McButton { visible: !root.isImage; iconKind: "qr"; iconSize: 11; text: "QR"; minWidth: 48; barHeight: 24; fontSize: 9; onClicked: Clipboard.generateQr(root.rawText, function(r) { if (r && r.ok && r.path) root.qrPath = r.path }) }
                McButton { visible: root.isUrl; iconKind: "clean"; iconSize: 11; text: "Clean"; minWidth: 62; barHeight: 24; fontSize: 9; onClicked: Clipboard.copyTransformed(root.rawText, "clean_url", "CLEAN URL") }
                McButton { visible: !root.isImage; iconKind: "sort"; iconSize: 11; text: "Sort"; minWidth: 54; barHeight: 24; fontSize: 9; onClicked: Clipboard.copyTransformed(root.rawText, "sort_lines", "SORTED") }
                McButton { visible: !root.isImage; iconKind: "dedupe"; iconSize: 11; text: "Dedupe"; minWidth: 66; barHeight: 24; fontSize: 9; onClicked: Clipboard.copyTransformed(root.rawText, "dedupe_lines", "DEDUPED") }
                McButton { visible: !root.isImage; iconKind: "clean"; iconSize: 11; text: "Plain"; minWidth: 58; barHeight: 24; fontSize: 9; onClicked: Clipboard.copyTransformed(root.rawText, "strip_md", "PLAIN TEXT") }
                McButton { visible: !root.isImage; iconKind: "code"; iconSize: 11; text: "JSON"; minWidth: 56; barHeight: 24; fontSize: 9; onClicked: Clipboard.copyTransformed(root.rawText, "json_pretty", "JSON") }
                McButton { visible: !root.isImage; iconKind: "code"; iconSize: 11; text: "B64"; minWidth: 50; barHeight: 24; fontSize: 9; onClicked: Clipboard.copyTransformed(root.rawText, "b64_encode", "BASE64") }
                McButton { visible: root.isImage; iconKind: "open"; iconSize: 11; text: "Open"; minWidth: 58; barHeight: 24; fontSize: 9; onClicked: { if (root.item && root.item.imagePath) Clipboard.openFile(root.item.imagePath) } }
                McButton { iconKind: "trash"; iconSize: 11; text: "Del"; minWidth: 50; barHeight: 24; fontSize: 9; onClicked: Clipboard.removeEntry(root.itemId) }
            }

            // Friendly one-line legend for power actions (always readable for new users!)
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: "Tip: Diff A marks Clip A to compare lines  •  Stack queues items to paste in order  •  Plain strips Markdown  •  B64 encodes Base64"
                color: Qt.alpha(Theme.white, 0.58)
                font.family: Theme.uiMonoFamily
                font.pixelSize: 9
            }
        }
    }
}
