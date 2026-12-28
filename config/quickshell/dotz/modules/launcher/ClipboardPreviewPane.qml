import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services
import "../../utils/clipUtils.js" as ClipUtils

// Rich live preview pane for the selected Clipboard item (Image, Link + og:image,
// Color swatch converter, Code/Text transforms, OCR extractor, and inline QR code).
Rectangle {
    id: root
    property var item: null
    signal requestPwModal(string kind, int targetId)

    property string qrPath: ""
    property bool qrLoading: false
    property bool ocrLoading: false
    property string ocrStatus: ""
    property int _lastItemId: -1

    readonly property bool hasItem: !!root.item
    readonly property bool isLockedMasked: hasItem && !!item.locked && !item.unlocked
    readonly property bool isImg: hasItem && !!item.isImage
    readonly property bool isUrl: hasItem && !!item.isUrl && !isLockedMasked
    readonly property bool isColor: hasItem && item.clipType === "color" && !!item.colorInfo && !isLockedMasked
    readonly property bool isJson: hasItem && item.clipType === "json" && !isLockedMasked
    readonly property var textStats: (!isImg && !isLockedMasked && hasItem) ? ClipUtils.statsFor(String(item.text || "")) : ({ chars: 0, words: 0, lines: 0 })

    color: Theme.ink
    border.color: (hasItem && item.sensitive && !isLockedMasked) ? Theme.red : (hasItem && item.favorite ? Theme.gold : Theme.blue)
    border.width: 2
    radius: 0
    clip: true

    onItemChanged: {
        const curId = root.item ? Number(root.item.id) : -1
        if (curId !== root._lastItemId) {
            root._lastItemId = curId
            root.qrPath = ""
            root.qrLoading = false
            root.ocrLoading = false
            root.ocrStatus = ""
        }
    }

    function toggleQr() {
        if (!root.item || root.isImg || root.isLockedMasked) return
        if (root.qrPath.length > 0) {
            root.qrPath = ""
            return
        }
        const txt = String(root.item.text || "")
        if (!txt) return
        root.qrLoading = true
        Clipboard.generateQr(txt, function(res) {
            root.qrLoading = false
            if (res && res.ok && res.path) {
                root.qrPath = String(res.path)
            } else {
                Notifs.notifySystem("CLIPBOARD", "QR ERROR", "qrencode unavailable or text too long.", 1)
            }
        })
    }

    function triggerOcr() {
        if (!root.item || !root.isImg || root.ocrLoading) return
        root.ocrLoading = true
        root.ocrStatus = "SCANNING..."
        Clipboard.runOcr(root.item.id, function(res) {
            root.ocrLoading = false
            if (res && res.ok) {
                const t = String(res.text || "").trim()
                root.ocrStatus = t.length > 0 ? "" : "NO TEXT FOUND"
            } else {
                root.ocrStatus = (res && res.error === "tesseract_missing") ? "INSTALL TESSERACT" : "OCR FAILED"
            }
        })
    }

    // Small reusable inline action pill
    component ActionPill: Rectangle {
        property string label: ""
        property color bg: Theme.tagFill
        property color fg: Theme.white
        property color borderCol: Theme.cyan
        signal triggered()

        width: pTxt.implicitWidth + 14
        height: 22
        radius: 3
        color: pMouse.containsMouse ? Theme.gold : bg
        border.color: pMouse.containsMouse ? Theme.ink : borderCol
        border.width: 1

        Text {
            id: pTxt
            anchors.centerIn: parent
            text: parent.label
            color: pMouse.containsMouse ? Theme.ink : parent.fg
            font.family: Theme.monoFamily
            font.pixelSize: 9
            font.bold: true
        }
        MouseArea {
            id: pMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.triggered()
        }
    }

    // Empty fallback
    Text {
        visible: !root.hasItem
        anchors.centerIn: parent
        text: "SELECT AN ITEM"
        color: Theme.muted
        font.family: Theme.monoFamily
        font.pixelSize: 11
    }

    Column {
        visible: root.hasItem
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        // ---- Header badge strip ----
        Row {
            width: parent.width
            spacing: 6

            Rectangle {
                height: 18
                width: typeTxt.implicitWidth + 12
                radius: 2
                color: {
                    if (!root.hasItem) return Theme.blue
                    if (root.isLockedMasked) return Theme.red
                    if (root.isImg) return Theme.green
                    if (root.isColor) return root.item.colorInfo.hex
                    if (root.isUrl) return Theme.cyan
                    if (root.item.clipType === "code" || root.item.clipType === "json") return Theme.gold
                    return Theme.blue
                }
                border.color: Theme.ink
                border.width: 1

                Text {
                    id: typeTxt
                    anchors.centerIn: parent
                    text: {
                        if (!root.hasItem) return ""
                        if (root.isLockedMasked) return "LOCKED"
                        if (root.isImg) return (root.item.imgFormat || "IMAGE")
                        if (root.isColor) return "COLOR"
                        if (root.isUrl) return "LINK"
                        if (root.item.codeLang) return root.item.codeLang
                        return String(root.item.clipType || "TEXT").toUpperCase()
                    }
                    color: (root.isColor && !root.item.colorInfo.isLight) ? Theme.white : Theme.ink
                    font.family: Theme.monoFamily
                    font.pixelSize: 9
                    font.bold: true
                }
            }

            Rectangle {
                visible: root.hasItem && root.item.sensitive && !root.isLockedMasked
                height: 18
                width: sTxt.implicitWidth + 10
                radius: 2
                color: Theme.red
                Text {
                    id: sTxt
                    anchors.centerIn: parent
                    text: "SECRET?"
                    color: Theme.white
                    font.family: Theme.monoFamily
                    font.pixelSize: 9
                    font.bold: true
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.hasItem ? (root.item.timestamp > 0 ? ClipUtils.relativeTime(root.item.timestamp, Date.now()) : String(root.item.stamp || "")) : ""
                color: Theme.muted
                font.family: Theme.monoFamily
                font.pixelSize: 9
            }
        }

        // ---- LOCKED VAULT VIEW ----
        Column {
            visible: root.isLockedMasked
            width: parent.width
            spacing: 10

            Item { width: 1; height: 22 }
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
            ActionPill {
                anchors.horizontalCenter: parent.horizontalCenter
                label: "UNLOCK"
                bg: Theme.red
                fg: Theme.white
                borderCol: Theme.gold
                onTriggered: root.requestPwModal("unlock", root.item.id)
            }
        }

        // ---- QR CODE OVERLAY ----
        Column {
            visible: root.qrPath.length > 0 && !root.isLockedMasked
            width: parent.width
            spacing: 8

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width - 20, 176)
                height: width
                color: "#FFFFFF"
                border.color: Theme.gold
                border.width: 2

                Image {
                    anchors.fill: parent
                    anchors.margins: 6
                    source: root.qrPath.length > 0 ? PluginManager.fileUrl(root.qrPath) : ""
                    fillMode: Image.PreserveAspectFit
                    smooth: false
                    cache: true
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "SCAN TO SEND TO PHONE"
                color: Theme.gold
                font.family: Theme.monoFamily
                font.pixelSize: 9
                font.bold: true
            }
            ActionPill {
                anchors.horizontalCenter: parent.horizontalCenter
                label: "BACK TO PREVIEW"
                onTriggered: root.qrPath = ""
            }
        }

        // ---- IMAGE PREVIEW ----
        Column {
            visible: root.isImg && root.qrPath.length === 0
            width: parent.width
            spacing: 8

            Rectangle {
                width: parent.width
                height: Math.max(120, root.height - (root.item && root.item.ocrText ? 185 : 132))
                color: "#0F111A"
                border.color: Theme.gridLine
                border.width: 1

                Image {
                    anchors.fill: parent
                    anchors.margins: 6
                    source: (root.isImg && root.item.thumbPath) ? PluginManager.fileUrl(root.item.thumbPath) : ""
                    sourceSize.width: 480
                    sourceSize.height: 360
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    asynchronous: true
                    cache: true
                }
            }

            Row {
                spacing: 8
                Rectangle {
                    visible: root.isImg && root.item.dominantColor && root.item.dominantColor.length > 0
                    width: 12; height: 12; radius: 6
                    anchors.verticalCenter: parent.verticalCenter
                    color: (root.isImg && root.item.dominantColor) ? root.item.dominantColor : "transparent"
                    border.color: Theme.white; border.width: 1
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.isImg
                        ? ((root.item.imgWidth && root.item.imgHeight ? (root.item.imgWidth + "×" + root.item.imgHeight + "  •  ") : "") + ClipUtils.formatBytes(root.item.imgBytes))
                        : ""
                    color: Theme.gold
                    font.family: Theme.monoFamily
                    font.pixelSize: 10
                    font.bold: true
                }
                Text {
                    visible: root.ocrStatus.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: "• " + root.ocrStatus
                    color: Theme.cyan
                    font.family: Theme.monoFamily
                    font.pixelSize: 9
                }
            }

            Rectangle {
                visible: root.isImg && root.item.ocrText && String(root.item.ocrText).trim().length > 0
                width: parent.width
                height: 56
                color: "#141826"
                border.color: Theme.gridLine
                border.width: 1
                clip: true

                Text {
                    anchors.fill: parent
                    anchors.margins: 6
                    text: (root.isImg && root.item.ocrText) ? String(root.item.ocrText).trim() : ""
                    color: Theme.white
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 9
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            Flow {
                width: parent.width
                spacing: 5

                ActionPill {
                    label: "COPY IMG"
                    bg: Theme.blue
                    borderCol: Theme.gold
                    onTriggered: Clipboard.copyImage(root.item.id)
                }
                ActionPill {
                    label: root.ocrLoading ? "..." : "OCR"
                    onTriggered: root.triggerOcr()
                }
                ActionPill {
                    visible: root.isImg && root.item.ocrText && String(root.item.ocrText).trim().length > 0
                    label: "COPY OCR"
                    bg: Theme.green
                    fg: Theme.ink
                    borderCol: Theme.ink
                    onTriggered: Clipboard.copyText(String(root.item.ocrText), "OCR TEXT", false)
                }
                ActionPill {
                    label: "SAVE"
                    onTriggered: Clipboard.saveImageToPictures(root.item.id)
                }
                ActionPill {
                    label: "OPEN"
                    onTriggered: Clipboard.openFile(root.item.imagePath)
                }
            }
        }

        // ---- COLOR SWATCH PREVIEW ----
        Column {
            visible: root.isColor && root.qrPath.length === 0
            width: parent.width
            spacing: 8

            Rectangle {
                width: parent.width
                height: 92
                color: root.isColor ? root.item.colorInfo.hex : "transparent"
                border.color: Theme.white
                border.width: 2

                Column {
                    anchors.centerIn: parent
                    spacing: 2
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.isColor ? root.item.colorInfo.hex : ""
                        color: (root.isColor && root.item.colorInfo.isLight) ? "#111111" : "#FFFFFF"
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 22
                        font.bold: true
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.isColor ? (root.item.colorInfo.isLight ? "LIGHT • USE DARK TEXT" : "DARK • USE LIGHT TEXT") : ""
                        color: (root.isColor && root.item.colorInfo.isLight) ? "#222222" : "#E6E6E6"
                        font.family: Theme.monoFamily
                        font.pixelSize: 9
                        font.bold: true
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 4
                Text {
                    text: root.isColor ? ("HEX   " + root.item.colorInfo.hex) : ""
                    color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }
                Text {
                    text: root.isColor ? ("RGB   " + root.item.colorInfo.rgb) : ""
                    color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }
                Text {
                    text: root.isColor ? ("HSL   " + root.item.colorInfo.hsl) : ""
                    color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }
            }

            Flow {
                width: parent.width
                spacing: 5
                ActionPill { label: "COPY HEX"; bg: Theme.blue; borderCol: Theme.gold; onTriggered: Clipboard.copyText(root.item.colorInfo.hex, "HEX", false) }
                ActionPill { label: "COPY RGB"; onTriggered: Clipboard.copyText(root.item.colorInfo.rgb, "RGB", false) }
                ActionPill { label: "COPY HSL"; onTriggered: Clipboard.copyText(root.item.colorInfo.hsl, "HSL", false) }
            }
        }

        // ---- URL / RICH LINK CARD PREVIEW ----
        Column {
            visible: root.isUrl && root.qrPath.length === 0
            width: parent.width
            spacing: 8

            // Aspect-preserved og:image banner (NEVER cropped into a circle!)
            Rectangle {
                visible: root.isUrl && root.item.linkPreviewPath && root.item.linkPreviewPath.length > 0
                width: parent.width
                height: 112
                color: "#0F111A"
                border.color: Theme.gridLine
                border.width: 1
                clip: true

                Image {
                    anchors.fill: parent
                    source: (root.isUrl && root.item.linkPreviewPath) ? PluginManager.fileUrl(root.item.linkPreviewPath) : ""
                    sourceSize.width: 520
                    sourceSize.height: 300
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    mipmap: true
                    asynchronous: true
                    cache: true
                }
            }

            Row {
                width: parent.width
                spacing: 8

                Rectangle {
                    width: 28; height: 28; radius: 6
                    color: (root.isUrl && root.item.darkIcon) ? "#F4F6FA" : Theme.tagFill
                    border.color: Theme.cyan; border.width: 1

                    Image {
                        anchors.fill: parent
                        anchors.margins: 3
                        source: (root.isUrl && root.item.previewPath) ? PluginManager.fileUrl(root.item.previewPath) : ""
                        onStatusChanged: {
                            if (status === Image.Error && root.isUrl && root.item && root.item.previewPath) {
                                Clipboard.markPreviewMissing(root.item.id)
                            }
                        }
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        asynchronous: true
                        cache: true
                    }
                }

                Column {
                    width: parent.width - 36
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    Text {
                        width: parent.width
                        text: root.isUrl ? (root.item.linkSite || root.item.domain || "LINK").toUpperCase() : ""
                        color: Theme.gold
                        font.family: Theme.monoFamily
                        font.pixelSize: 10
                        font.bold: true
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                    Text {
                        width: parent.width
                        visible: root.isUrl && root.item.linkTitle && root.item.linkTitle.length > 0
                        text: root.isUrl ? String(root.item.linkTitle || "") : ""
                        color: Theme.white
                        font.family: Theme.bodyFamily
                        font.pixelSize: 11
                        font.bold: true
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: Math.min(54, urlText.implicitHeight + 12)
                color: "#141826"
                border.color: Theme.gridLine
                border.width: 1
                clip: true

                Text {
                    id: urlText
                    anchors.fill: parent
                    anchors.margins: 6
                    text: root.isUrl ? String(root.item.text || "") : ""
                    color: Theme.cyan
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 9
                    wrapMode: Text.WrapAnywhere
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            Flow {
                width: parent.width
                spacing: 5
                ActionPill { label: "OPEN"; bg: Theme.blue; borderCol: Theme.gold; onTriggered: Clipboard.openUrl(root.item.text) }
                ActionPill { label: "COPY"; onTriggered: Clipboard.copyText(root.item.text, "LINK", false) }
                ActionPill { label: "CLEAN URL"; onTriggered: Clipboard.copyTransformed(root.item.text, "clean_url", "CLEAN LINK") }
                ActionPill { label: root.qrLoading ? "..." : "QR"; onTriggered: root.toggleQr() }
            }
        }

        // ---- TEXT / CODE / JSON PREVIEW + TRANSFORMS ----
        Column {
            visible: root.hasItem && !root.isImg && !root.isUrl && !root.isColor && !root.isLockedMasked && root.qrPath.length === 0
            width: parent.width
            spacing: 8

            Rectangle {
                width: parent.width
                height: Math.max(96, root.height - 138)
                color: "#141826"
                border.color: Theme.gridLine
                border.width: 1
                clip: true

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 8
                    contentWidth: width
                    contentHeight: bodyCol.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    Column {
                        id: bodyCol
                        width: parent.width
                        spacing: 6
                        readonly property int fullLen: (root.hasItem && !root.isImg && !root.isLockedMasked) ? String(root.item.text || "").length : 0

                        Text {
                            id: bodyTxt
                            width: parent.width
                            text: (root.hasItem && !root.isImg && !root.isLockedMasked) ? String(root.item.text || "").slice(0, 4000) : ""
                            color: Theme.white
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 10
                            wrapMode: Text.WrapAnywhere
                            textFormat: Text.PlainText
                        }

                        Text {
                            visible: bodyCol.fullLen > 4000
                            width: parent.width
                            text: "TRUNCATED (4,000 / " + String(bodyCol.fullLen).replace(/\B(?=(\d{3})+(?!\d))/g, ",") + " chars)"
                            color: Theme.gold
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 9
                            font.bold: true
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                        }
                    }
                }
            }

            Text {
                text: root.textStats.lines + " LN  •  " + root.textStats.words + " W  •  " + root.textStats.chars + " CH"
                color: Theme.muted
                font.family: Theme.monoFamily
                font.pixelSize: 9
            }

            Flow {
                width: parent.width
                spacing: 4
                ActionPill { label: "UPPER"; onTriggered: Clipboard.copyTransformed(root.item.text, "upper", "UPPERCASE") }
                ActionPill { label: "lower"; onTriggered: Clipboard.copyTransformed(root.item.text, "lower", "lowercase") }
                ActionPill { label: "1-LINE"; onTriggered: Clipboard.copyTransformed(root.item.text, "strip", "PLAIN LINE") }
                ActionPill { visible: root.isJson; label: "PRETTY"; bg: Theme.gold; fg: Theme.ink; borderCol: Theme.ink; onTriggered: Clipboard.copyTransformed(root.item.text, "json_pretty", "JSON") }
                ActionPill { visible: root.isJson; label: "MINI"; onTriggered: Clipboard.copyTransformed(root.item.text, "json_mini", "JSON MINI") }
                ActionPill { label: "B64+"; onTriggered: Clipboard.copyTransformed(root.item.text, "b64_encode", "BASE64") }
                ActionPill { label: "B64-"; onTriggered: Clipboard.copyTransformed(root.item.text, "b64_decode", "DECODED") }
                ActionPill { label: root.qrLoading ? "..." : "QR"; onTriggered: root.toggleQr() }
                ActionPill {
                    visible: root.hasItem && root.item.sensitive && !root.item.locked
                    label: "LOCK!"
                    bg: Theme.red
                    fg: Theme.white
                    borderCol: Theme.gold
                    onTriggered: root.requestPwModal("set", root.item.id)
                }
            }
        }
    }
}
