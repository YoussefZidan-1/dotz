import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services
import qs.core.kit

// Rich Next-Level Clipboard Studio Inspector:
//   - Secret Shield 1-click LOCK NOW banner
//   - Inline Edit mode (Ctrl+E) + Save as Snippet
//   - Tag Picker (Ctrl+T)
//   - Color-coded Line Diff viewer (Ctrl+M)
//   - Image preview + OCR + Dominant color copy
//   - Link og:image + Favicon + Interactive Query Param cleaner
//   - Color swatch + WCAG AA/AAA contrast badges + 5-step clickable shade strip
//   - JWT offline Header/Payload decoder + exp badge
//   - Unix Epoch converter (local / UTC ISO / relative)
//   - Code/Text transforms (Sort, Dedupe, MD->Plain, JSON, B64, URL, QR, Create Note)
Rectangle {
    id: root

    property var item: null
    property bool editMode: false
    property bool tagMode: false
    property bool diffMode: false
    property string qrPath: ""
    property bool qrBusy: false
    property var _skipParams: ({})

    signal requestPwModal(string kind, int targetId)

    readonly property bool hasItem: !!root.item
    readonly property bool lockedMasked: hasItem && !!item.locked && !item.unlocked
    readonly property bool isImg: hasItem && !lockedMasked && !!item.isImage
    readonly property bool isUrl: hasItem && !lockedMasked && !!item.isUrl && !isImg
    readonly property bool isColor: hasItem && !lockedMasked && item.clipType === "color" && !!item.colorInfo
    readonly property bool isJwt: hasItem && !lockedMasked && item.clipType === "jwt"
    readonly property bool isEpoch: hasItem && !lockedMasked && item.clipType === "epoch"
    readonly property string rawText: (hasItem && !lockedMasked && !isImg) ? (Clipboard.fullTextFor(item.id) || String(item.text || "")) : ""
    readonly property var jwtInfo: isJwt ? Clipboard.decodeJwt(rawText) : null
    readonly property var epochInfo: isEpoch ? Clipboard.parseEpoch(rawText) : null
    readonly property var queryParams: isUrl ? Clipboard.parseQueryParams(rawText) : []
    readonly property var wcagInfo: isColor ? Clipboard.wcagBadges(item.colorInfo) : null
    readonly property var shades: isColor ? Clipboard.colorShades(item.colorInfo) : []
    readonly property var textStats: (!isImg && !lockedMasked) ? Clipboard.statsFor(rawText) : ({ chars: 0, words: 0, lines: 0 })
    readonly property var diffLines: {
        if (!root.diffMode || !root.hasItem || root.lockedMasked || root.isImg) return []
        const mid = Clipboard.diffMarkId
        if (mid < 0 || mid === root.item.id) return []
        const idx = Clipboard.indexOfId(mid)
        if (idx < 0) return []
        const aTxt = Clipboard.fullTextFor(mid)
        return Clipboard.computeLineDiff(aTxt, root.rawText)
    }

    onItemChanged: {
        root.qrPath = ""
        root.editMode = false
        root.tagMode = false
        root._skipParams = ({})
        if (Clipboard.diffMarkId < 0 || (root.item && Clipboard.diffMarkId === root.item.id)) root.diffMode = false
    }

    color: Theme.ink
    border.color: (hasItem && !!item.sensitive && !lockedMasked) ? Theme.red : (hasItem && !!item.favorite ? Theme.gold : Theme.blue)
    border.width: 2.5
    radius: 0
    clip: true

    function toggleEdit() {
        if (!root.hasItem || root.lockedMasked || root.isImg) return
        root.editMode = !root.editMode
        if (root.editMode) {
            editBox.text = root.rawText
            editBox.forceActiveFocus()
        }
    }

    function toggleTag() {
        if (!root.hasItem) return
        root.tagMode = !root.tagMode
        if (root.tagMode) tagIn.forceActiveFocus()
    }

    function toggleDiff() {
        if (Clipboard.diffMarkId >= 0 && root.item && Clipboard.diffMarkId !== root.item.id) {
            root.diffMode = !root.diffMode
        }
    }

    function toggleQr() {
        if (root.qrPath) { root.qrPath = ""; return }
        if (!root.rawText) return
        root.qrBusy = true
        Clipboard.generateQr(root.rawText, (res) => {
            root.qrBusy = false
            if (res && res.ok && res.path) root.qrPath = String(res.path)
        })
    }

    component PillBtn: Rectangle {
        id: pb
        property string label: ""
        property bool active: false
        property bool danger: false
        signal clicked()
        height: 22
        width: pbTxt.implicitWidth + 14
        radius: 3
        color: pbM.containsMouse ? Theme.gold : (pb.danger ? Theme.red : (pb.active ? Theme.blue : Theme.tagFill))
        border.color: pbM.containsMouse ? Theme.ink : (pb.danger ? Theme.gold : (pb.active ? Theme.gold : Theme.cyan))
        border.width: 1
        scale: pbM.containsMouse ? 1.05 : 1.0
        Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6; damping: 0.36 } }
        Text {
            id: pbTxt
            anchors.centerIn: parent
            text: pb.label
            color: pbM.containsMouse ? Theme.ink : (pb.danger ? Theme.white : Theme.white)
            font.family: Theme.monoFamily
            font.pixelSize: 9
            font.bold: true
        }
        MouseArea { id: pbM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pb.clicked() }
    }

    // Empty state
    Text {
        visible: !root.hasItem
        anchors.centerIn: parent
        text: "SELECT AN ITEM"
        color: Theme.muted
        font.family: Theme.monoFamily
        font.pixelSize: 11
    }

    // Locked Vault state
    Column {
        visible: root.lockedMasked
        anchors.centerIn: parent
        spacing: 10
        width: parent.width - 32
        PixelIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            kind: "lock"
            size: 46
            color: Theme.red
            accentColor: Theme.crimson
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "ENCRYPTED VAULT ITEM"
            color: Theme.gold
            font.family: Theme.uiMonoFamily
            font.pixelSize: 12
            font.bold: true
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: "Protected with Argon2id + XChaCha20-Poly1305. Unlock to inspect or copy."
            color: Theme.muted
            font.family: Theme.bodyFamily
            font.pixelSize: 10
        }
        PillBtn {
            anchors.horizontalCenter: parent.horizontalCenter
            label: "UNLOCK"
            danger: true
            onClicked: if (root.item) root.requestPwModal("unlock", root.item.id)
        }
    }

    // Main inspector scroll
    ManiaScrollBar { flick: pFlick; visible: root.hasItem && !root.lockedMasked }

    Flickable {
        id: pFlick
        visible: root.hasItem && !root.lockedMasked
        anchors.fill: parent
        anchors.margins: 10
        contentWidth: width
        contentHeight: pCol.implicitHeight + 12
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: pCol
            width: parent.width
            spacing: 8

            // ---- Header type badge strip ----
            Row {
                width: parent.width
                spacing: 6

                Slant {
                    height: 18
                    width: typeTxt.implicitWidth + 14
                    slant: 5
                    fill: {
                        if (!root.hasItem) return Theme.blue
                        if (root.isImg) return Theme.green
                        if (root.isColor) return root.item.colorInfo.hex
                        if (root.isUrl) return Theme.cyan
                        if (root.isJwt) return Theme.gold
                        if (root.isEpoch) return Theme.cyan
                        if (root.item.clipType === "code" || root.item.clipType === "json") return Theme.gold
                        return Theme.blue
                    }
                    borderColor: Theme.ink
                    borderWidth: 1
                    shadowVisible: false

                    Text {
                        id: typeTxt
                        anchors.centerIn: parent
                        text: {
                            if (!root.hasItem) return ""
                            if (root.isImg) return String(root.item.imgFormat || "IMAGE")
                            if (root.isColor) return "COLOR"
                            if (root.isUrl) return "LINK"
                            if (root.isJwt) return "JWT"
                            if (root.isEpoch) return "EPOCH"
                            if (root.item.codeLang) return String(root.item.codeLang)
                            return String(root.item.clipType || "TEXT").toUpperCase()
                        }
                        color: (root.isColor && !root.item.colorInfo.isLight) ? Theme.white : Theme.ink
                        font.family: Theme.monoFamily
                        font.pixelSize: 9
                        font.bold: true
                    }
                }

                Slant {
                    visible: root.hasItem && !!root.item.sensitive && !root.lockedMasked
                    height: 18
                    width: sTxt.implicitWidth + 14
                    slant: 5
                    fill: Theme.red
                    borderColor: Theme.gold
                    borderWidth: 1
                    shadowVisible: false
                    Text { id: sTxt; anchors.centerIn: parent; text: "SECRET?"; color: Theme.white; font.family: Theme.monoFamily; font.pixelSize: 9; font.bold: true }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.hasItem ? (root.item.timestamp > 0 ? Clipboard.relativeTime(root.item.timestamp, Date.now()) : String(root.item.stamp || "")) : ""
                    color: Theme.muted
                    font.family: Theme.monoFamily
                    font.pixelSize: 9
                }
            }

            // ---- Secret Shield Banner ----
            Rectangle {
                visible: root.hasItem && !root.lockedMasked && !!root.item.sensitive && !root.item.locked
                width: parent.width
                height: 30
                radius: 4
                color: Qt.alpha(Theme.red, 0.24)
                border.color: Theme.red; border.width: 1
                Row {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 6; spacing: 6
                    DotzIcon { anchors.verticalCenter: parent.verticalCenter; kind: "warning"; size: 12; color: Theme.warning }
                    Text {
                        width: Math.max(60, parent.width - 100)
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Potential API key / secret detected"
                        color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                        elide: Text.ElideRight
                    }
                    PillBtn {
                        anchors.verticalCenter: parent.verticalCenter
                        label: "LOCK NOW"; danger: true
                        onClicked: root.requestPwModal("set", root.item.id)
                    }
                }
            }

            // ---- Tag Picker (Ctrl+T) ----
            Column {
                visible: root.tagMode && root.hasItem
                width: parent.width; spacing: 6
                Text { text: "TAGS / COLLECTIONS"; color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                Flow {
                    width: parent.width; spacing: 4
                    Repeater {
                        model: root.hasItem ? Clipboard.tagsOf(root.item.id) : []
                        PillBtn {
                            required property string modelData
                            label: "#" + modelData + " ×"
                            active: true
                            onClicked: Clipboard.removeTag(root.item.id, modelData)
                        }
                    }
                }
                Row {
                    width: parent.width; spacing: 6
                    Rectangle {
                        width: Math.max(80, parent.width - 62); height: 24
                        color: Theme.ink; border.color: Theme.gridLine; border.width: 1
                        TextInput {
                            id: tagIn
                            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                            verticalAlignment: Text.AlignVCenter
                            color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                            onAccepted: { Clipboard.addTag(root.item.id, text); text = "" }
                            Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Add tag (work, code...)"; color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 9 }
                        }
                    }
                    PillBtn { label: "ADD"; onClicked: { Clipboard.addTag(root.item.id, tagIn.text); tagIn.text = "" } }
                }
            }

            // ---- Inline Edit Mode (Ctrl+E) ----
            Column {
                visible: root.editMode && !root.isImg
                width: parent.width; spacing: 8
                Text { text: "INLINE EDIT"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                Rectangle {
                    width: parent.width; height: 180
                    color: Theme.ink; border.color: Theme.gold; border.width: 1.5
                    Flickable {
                        anchors.fill: parent; anchors.margins: 8
                        contentWidth: width; contentHeight: Math.max(height, editBox.implicitHeight)
                        clip: true
                        TextEdit {
                            id: editBox
                            width: parent.width; wrapMode: TextEdit.Wrap
                            color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                        }
                    }
                }
                Row {
                    spacing: 6
                    PillBtn { label: "SAVE UPDATE"; active: true; onClicked: { Clipboard.updateEntryText(root.item.id, editBox.text); root.editMode = false } }
                    PillBtn { label: "SAVE AS SNIPPET"; onClicked: { Clipboard.addSnippet("snip" + root.item.id, "Saved Clip", editBox.text); Notifs.notifySystem("SNIPPET", "SAVED", "Use s  in Spotlight", 1); root.editMode = false } }
                    PillBtn { label: "CANCEL"; onClicked: root.editMode = false }
                }
            }

            // ---- Diff Mode (Ctrl+M) ----
            Column {
                visible: root.diffMode && root.diffLines.length > 0
                width: parent.width; spacing: 4
                Row {
                    width: parent.width; spacing: 6
                    Text { text: "LINE DIFF (MARKED → SELECTED)"; color: Theme.green; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                    PillBtn { label: "CLOSE DIFF"; onClicked: root.diffMode = false }
                }
                Repeater {
                    model: root.diffLines
                    Rectangle {
                        required property var modelData
                        width: parent.width
                        height: dlTxt.implicitHeight + 4
                        color: modelData.op === "add" ? Qt.alpha(Theme.green, 0.20) : (modelData.op === "del" ? Qt.alpha(Theme.red, 0.22) : "transparent")
                        Text {
                            id: dlTxt
                            width: parent.width - 8; x: 4; y: 2; wrapMode: Text.WrapAnywhere
                            text: (modelData.op === "add" ? "+ " : (modelData.op === "del" ? "- " : "  ")) + modelData.text
                            color: modelData.op === "add" ? Theme.green : (modelData.op === "del" ? Theme.red : Theme.uiTextSub)
                            font.family: Theme.uiMonoFamily; font.pixelSize: 9
                            textFormat: Text.PlainText
                        }
                    }
                }
            }

            // ---- QR Code Overlay ----
            Column {
                visible: root.qrPath.length > 0
                width: parent.width; spacing: 8
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 176; height: 176; color: Theme.white; border.color: Theme.gold; border.width: 2
                    Image { anchors.fill: parent; anchors.margins: 6; source: root.qrPath ? PluginManager.fileUrl(root.qrPath) : ""; fillMode: Image.PreserveAspectFit; smooth: false; cache: false }
                }
                PillBtn { anchors.horizontalCenter: parent.horizontalCenter; label: "BACK TO PREVIEW"; onClicked: root.qrPath = "" }
            }

            // ---- IMAGE INSPECTOR ----
            Column {
                visible: root.isImg && !root.qrPath
                width: parent.width; spacing: 8
                Rectangle {
                    width: parent.width; height: 196; color: Theme.ink; border.color: Theme.gridLine; border.width: 1
                    Image {
                        anchors.fill: parent; anchors.margins: 4
                        source: (root.isImg && root.item.thumbPath) ? PluginManager.fileUrl(root.item.thumbPath) : ""
                        sourceSize.width: 480; sourceSize.height: 360
                        fillMode: Image.PreserveAspectFit; asynchronous: true; cache: false
                    }
                }
                Flow {
                    width: parent.width; spacing: 6
                    Rectangle {
                        visible: !!(root.item && root.item.dominantColor)
                        width: 22; height: 22; radius: 4; color: (root.item && root.item.dominantColor) ? root.item.dominantColor : "transparent"; border.color: Theme.white; border.width: 1
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.copyText(root.item.dominantColor, "COLOR", false) }
                    }
                    PillBtn { label: "COPY IMG"; active: true; onClicked: Clipboard.copyImage(root.item.id) }
                    PillBtn { label: "SAVE"; onClicked: Clipboard.saveImageToPictures(root.item.id) }
                    PillBtn { label: Clipboard.ocrBusy ? "OCR..." : "RUN OCR"; onClicked: Clipboard.runOcr(root.item.id, null) }
                    PillBtn { visible: !!(root.item && root.item.ocrText); label: "COPY OCR"; onClicked: Clipboard.copyText(root.item.ocrText, "OCR TEXT", false) }
                }
                Text {
                    visible: !!(root.item && root.item.ocrText)
                    width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText
                    text: root.item ? String(root.item.ocrText || "") : ""
                    color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }
            }

            // ---- COLOR INSPECTOR (WCAG + 5-step Shade Strip!) ----
            Column {
                visible: root.isColor && !root.editMode && !root.qrPath && !root.diffMode
                width: parent.width; spacing: 8
                Rectangle {
                    width: parent.width; height: 64; radius: 6
                    color: root.isColor ? root.item.colorInfo.hex : "transparent"
                    border.color: Theme.white; border.width: 1.5
                    Text {
                        anchors.centerIn: parent
                        text: root.isColor ? root.item.colorInfo.hex : ""
                        color: root.isColor && root.item.colorInfo.isLight ? Theme.ink : Theme.white
                        font.family: Theme.uiMonoFamily; font.pixelSize: 16; font.bold: true
                    }
                }
                Flow {
                    width: parent.width; spacing: 6
                    PillBtn { label: root.isColor ? root.item.colorInfo.hex : ""; onClicked: Clipboard.copyText(root.item.colorInfo.hex, "HEX", false) }
                    PillBtn { label: root.isColor ? root.item.colorInfo.rgb : ""; onClicked: Clipboard.copyText(root.item.colorInfo.rgb, "RGB", false) }
                    PillBtn { label: root.isColor ? root.item.colorInfo.rgba : ""; onClicked: Clipboard.copyText(root.item.colorInfo.rgba, "RGBA", false) }
                    PillBtn { label: root.isColor ? root.item.colorInfo.hsl : ""; onClicked: Clipboard.copyText(root.item.colorInfo.hsl, "HSL", false) }
                }
                Row {
                    visible: !!root.wcagInfo
                    spacing: 8
                    Text { text: root.wcagInfo ? ("vs #FFF: " + root.wcagInfo.whiteRatio + " (" + root.wcagInfo.whiteTag + ")") : ""; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                    Text { text: root.wcagInfo ? ("vs #000: " + root.wcagInfo.blackRatio + " (" + root.wcagInfo.blackTag + ")") : ""; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                }
                Row {
                    width: parent.width; spacing: 4
                    readonly property real sw: Math.floor((width - 16) / 5)
                    Repeater {
                        model: root.shades
                        Rectangle {
                            required property string modelData
                            width: parent.sw; height: 28; radius: 4; color: modelData; border.color: Theme.ink; border.width: 1
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.copyText(modelData, "SHADE", false) }
                        }
                    }
                }
            }

            // ---- JWT DECODER ----
            Column {
                visible: root.isJwt && !!root.jwtInfo && !root.editMode && !root.qrPath
                width: parent.width; spacing: 6
                Row {
                    spacing: 6
                    PillBtn { label: root.jwtInfo ? ("ALG: " + root.jwtInfo.alg) : ""; active: true }
                    PillBtn { visible: !!(root.jwtInfo && root.jwtInfo.hasExp); label: root.jwtInfo ? root.jwtInfo.expText : ""; danger: !!(root.jwtInfo && root.jwtInfo.expired) }
                }
                Text { text: "PAYLOAD (OFFLINE DECODE)"; color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                Rectangle {
                    width: parent.width; height: jwtPay.implicitHeight + 12; color: Theme.ink; border.color: Theme.gridLine; border.width: 1
                    Text { id: jwtPay; anchors.fill: parent; anchors.margins: 6; wrapMode: Text.WrapAnywhere; text: root.jwtInfo ? root.jwtInfo.payloadJson : ""; color: Theme.green; font.family: Theme.uiMonoFamily; font.pixelSize: 9; textFormat: Text.PlainText }
                }
            }

            // ---- EPOCH CONVERTER ----
            Column {
                visible: root.isEpoch && !!root.epochInfo && !root.editMode
                width: parent.width; spacing: 6
                Text { text: root.epochInfo ? root.epochInfo.relative : ""; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true }
                Text { text: root.epochInfo ? ("UTC: " + root.epochInfo.iso) : ""; color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                Text { text: root.epochInfo ? ("Local: " + root.epochInfo.local) : ""; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                Row {
                    spacing: 6
                    PillBtn { label: "COPY ISO"; onClicked: Clipboard.copyText(root.epochInfo.iso, "ISO", false) }
                    PillBtn { label: "COPY LOCAL"; onClicked: Clipboard.copyText(root.epochInfo.local, "LOCAL TIME", false) }
                }
            }

            // ---- LINK INSPECTOR + INTERACTIVE QUERY PARAMS ----
            Column {
                visible: root.isUrl && !root.editMode && !root.qrPath && !root.diffMode
                width: parent.width; spacing: 8
                Rectangle {
                    visible: !!(root.item && root.item.linkPreviewPath)
                    width: parent.width; height: 112; color: Theme.ink; border.color: Theme.gridLine; border.width: 1; clip: true
                    Image {
                        anchors.fill: parent
                        source: (root.isUrl && root.item.linkPreviewPath) ? PluginManager.fileUrl(root.item.linkPreviewPath) : ""
                        sourceSize.width: 520; sourceSize.height: 300
                        fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false
                        onStatusChanged: if (status === Image.Error && root.isUrl && root.item && root.item.linkPreviewPath) Clipboard.markPreviewMissing(root.item.id, "linkPreviewPath")
                    }
                }
                Row {
                    width: parent.width; spacing: 8
                    Rectangle {
                        width: 28; height: 28; radius: 6
                        color: (root.isUrl && root.item.darkIcon) ? Theme.white : Theme.tagFill
                        border.color: Theme.cyan; border.width: 1
                        Image {
                            anchors.fill: parent; anchors.margins: 3
                            source: (root.isUrl && root.item.previewPath) ? PluginManager.fileUrl(root.item.previewPath) : ""
                            fillMode: Image.PreserveAspectFit; asynchronous: true; cache: false
                            onStatusChanged: if (status === Image.Error && root.isUrl && root.item && root.item.previewPath) Clipboard.markPreviewMissing(root.item.id)
                        }
                    }
                    Column {
                        width: Math.max(60, parent.width - 36); anchors.verticalCenter: parent.verticalCenter
                        Text { width: parent.width; elide: Text.ElideRight; text: root.isUrl ? (root.item.linkTitle || root.item.domain || "LINK") : ""; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true; textFormat: Text.PlainText }
                        Text { width: parent.width; elide: Text.ElideRight; text: root.isUrl ? (root.item.linkSite || root.item.domain || "") : ""; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 9; textFormat: Text.PlainText }
                    }
                }
                // Interactive Query Params table
                Column {
                    visible: root.queryParams.length > 0
                    width: parent.width; spacing: 3
                    Text { text: "QUERY PARAMS (click to toggle out)"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                    Flow {
                        width: parent.width; spacing: 4
                        Repeater {
                            model: root.queryParams
                            PillBtn {
                                required property var modelData
                                readonly property bool skipped: !!root._skipParams[modelData.key]
                                label: (skipped ? "✕ " : "") + modelData.key
                                danger: modelData.tracking && !skipped
                                active: !skipped && !modelData.tracking
                                onClicked: {
                                    const next = Object.assign({}, root._skipParams)
                                    if (next[modelData.key]) delete next[modelData.key]
                                    else next[modelData.key] = true
                                    root._skipParams = next
                                }
                            }
                        }
                    }
                }
                Flow {
                    spacing: 6
                    PillBtn { label: "OPEN URL"; active: true; onClicked: { Clipboard.openUrl(root.rawText); ShellState.closePanel() } }
                    PillBtn { label: "CLEAN URL"; onClicked: Clipboard.copyTransformed(root.rawText, "clean_url", "CLEAN URL") }
                    PillBtn { visible: Object.keys(root._skipParams).length > 0; label: "COPY FILTERED"; onClicked: Clipboard.copyText(Clipboard.buildUrlWithoutParams(root.rawText, root._skipParams), "FILTERED URL", false) }
                    PillBtn { label: "QR"; onClicked: root.toggleQr() }
                }
            }

            // ---- TEXT / CODE PREVIEW & TRANSFORMS ----
            Column {
                id: bodyCol
                visible: !root.isImg && !root.editMode && !root.qrPath && !root.diffMode
                readonly property int fullLen: (root.item && root.item.fullLen > 0) ? Number(root.item.fullLen) : root.rawText.length
                width: parent.width; spacing: 8

                Text {
                    text: bodyCol.fullLen + " chars · " + root.textStats.words + " words · " + root.textStats.lines + " lines · ~" + Clipboard.tokenEstimate(root.rawText) + " tok"
                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 9
                }

                Rectangle {
                    visible: !root.isColor && !root.isJwt && !root.isEpoch
                    width: parent.width
                    height: Math.min(220, Math.max(54, bodyTxt.implicitHeight + 12))
                    color: Theme.ink; border.color: Theme.gridLine; border.width: 1
                    Flickable {
                        anchors.fill: parent; anchors.margins: 6
                        contentWidth: width; contentHeight: bodyTxt.implicitHeight; clip: true
                        Text {
                            id: bodyTxt; width: parent.width; wrapMode: Text.WrapAnywhere
                            text: root.rawText.slice(0, 4000)
                            color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                            textFormat: Text.PlainText
                        }
                    }
                }

                Text {
                    visible: bodyCol.fullLen > 4000
                    text: "TRUNCATED (4,000 / " + String(bodyCol.fullLen).replace(/\B(?=(\d{3})+(?!\d))/g, ",") + " chars)"
                    color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                }

                // Instant Transform Studio Pills
                Flow {
                    width: parent.width; spacing: 4
                    PillBtn { label: "COPY FULL"; active: true; onClicked: Clipboard.copyText(root.item ? Clipboard.fullTextFor(root.item.id) : root.rawText, "COPIED", false) }
                    PillBtn { label: "PASTE"; onClicked: { Clipboard.pasteTextDirect(root.item ? Clipboard.fullTextFor(root.item.id) : root.rawText, "PASTED", false); ShellState.closePanel() } }
                    PillBtn { label: "EDIT"; onClicked: root.toggleEdit() }
                    PillBtn { label: "TAG"; onClicked: root.toggleTag() }
                    PillBtn { label: root.item && Clipboard.diffMarkId === root.item.id ? "DIFF A ✓" : (Clipboard.diffMarkId >= 0 ? "COMPARE DIFF" : "DIFF A"); onClicked: { if (!root.item) return; if (Clipboard.diffMarkId >= 0 && Clipboard.diffMarkId !== root.item.id) root.diffMode = true; else Clipboard.toggleDiffMark(root.item.id) } }
                    PillBtn { label: "NOTE"; onClicked: { if (root.item) Clipboard.sendToNote(root.item.id) } }
                    PillBtn { label: "QR"; onClicked: root.toggleQr() }
                    PillBtn { label: "UPPER"; onClicked: Clipboard.copyTransformed(root.rawText, "upper", "UPPERCASE") }
                    PillBtn { label: "lower"; onClicked: Clipboard.copyTransformed(root.rawText, "lower", "lowercase") }
                    PillBtn { label: "Title"; onClicked: Clipboard.copyTransformed(root.rawText, "title", "TITLE") }
                    PillBtn { label: "1-LINE"; onClicked: Clipboard.copyTransformed(root.rawText, "strip", "1-LINE") }
                    PillBtn { label: "TRIM"; onClicked: Clipboard.copyTransformed(root.rawText, "trim", "TRIMMED") }
                    PillBtn { label: "SORT"; onClicked: Clipboard.copyTransformed(root.rawText, "sort_lines", "SORTED") }
                    PillBtn { label: "DEDUPE"; onClicked: Clipboard.copyTransformed(root.rawText, "dedupe_lines", "DEDUPED") }
                    PillBtn { label: "MD→TXT"; onClicked: Clipboard.copyTransformed(root.rawText, "strip_md", "PLAIN TEXT") }
                    PillBtn { label: "JSON+"; onClicked: Clipboard.copyTransformed(root.rawText, "json_pretty", "JSON PRETTY") }
                    PillBtn { label: "JSON-"; onClicked: Clipboard.copyTransformed(root.rawText, "json_mini", "JSON MINI") }
                    PillBtn { label: "B64+"; onClicked: Clipboard.copyTransformed(root.rawText, "b64_encode", "BASE64") }
                    PillBtn { label: "B64-"; onClicked: Clipboard.copyTransformed(root.rawText, "b64_decode", "DECODED") }
                    PillBtn { label: "URL+"; onClicked: Clipboard.copyTransformed(root.rawText, "url_encode", "URL ENC") }
                    PillBtn { label: "URL-"; onClicked: Clipboard.copyTransformed(root.rawText, "url_decode", "URL DEC") }
                }
            }
        }
    }
}
