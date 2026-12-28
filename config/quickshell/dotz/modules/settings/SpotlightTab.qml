import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

// Launcher & Clipboard settings split into 3 calm cards with inline 2-step wipe confirm.
Item {
    id: tabRoot
    required property var host
    width: parent ? parent.width : 600
    implicitHeight: innerSlide.height
    height: implicitHeight

    ManiaSlideItem {
        id: innerSlide
        visible: true
        width: tabRoot.width
        height: spCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: spCol
            width: parent.width
            spacing: 14

            PageHeader {
                title: "Launcher & Clipboard"
                subtitle: "Tune Smart Spotlight sizing, clipboard image retention, OCR, and Vault cleanup."
            }

            // 1) SPOTLIGHT SEARCH
            SettingCard {
                title: "SPOTLIGHT SEARCH"
                subtitle: "Appearance and result caps for the Smart Spotlight bar."
                titleColor: Theme.gold

                SettingRow {
                    title: "Panel Width"
                    desc: "Maximum horizontal width of the Spotlight launcher."
                    rowId: "spot_width"
                    highlighted: tabRoot.host.highlightRowId === "spot_width"
                    Stepper { value: Config.spotlightMaxWidth; step: 40; minVal: 480; maxVal: 1200; suffix: " px"; onStepped: (v) => tabRoot.host.setCfg("spotlight.maxWidth", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Visible Rows"
                    desc: "Results displayed before scrolling begins."
                    rowId: "spot_rows"
                    highlighted: tabRoot.host.highlightRowId === "spot_rows"
                    Stepper { value: Config.spotlightMaxVisibleRows; step: 1; minVal: 3; maxVal: 10; onStepped: (v) => tabRoot.host.setCfg("spotlight.maxVisibleRows", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Emoji Result Cap"
                    desc: "Maximum emojis shown per query to keep scrolling snappy."
                    rowId: "spot_emoji"
                    highlighted: tabRoot.host.highlightRowId === "spot_emoji"
                    Stepper { value: Config.spotlightEmojiResultLimit; step: 20; minVal: 40; maxVal: 400; onStepped: (v) => tabRoot.host.setCfg("spotlight.emojiResultLimit", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Website Icon Size"
                    desc: "Diameter of circular site favicons in Clipboard mode."
                    rowId: "spot_link_sz"
                    highlighted: tabRoot.host.highlightRowId === "spot_link_sz"
                    Stepper { value: Config.spotlightLinkBadgeSize; step: 2; minVal: 20; maxVal: 44; suffix: " px"; onStepped: (v) => tabRoot.host.setCfg("spotlight.linkBadgeSize", Math.round(v)) }
                }
            }

            // 2) CLIPBOARD HISTORY
            SettingCard {
                title: "CLIPBOARD HISTORY"
                subtitle: "Persistent text, link previews, screenshots, and offline OCR indexing."
                titleColor: Theme.cyan

                SettingRow {
                    title: "History Limit"
                    desc: "Maximum non-favorite items saved across reboots."
                    rowId: "clip_limit"
                    highlighted: tabRoot.host.highlightRowId === "clip_limit"
                    Stepper { value: Config.clipboardMaxEntries; step: 50; minVal: 100; maxVal: 2000; onStepped: (v) => tabRoot.host.setCfg("clipboard.maxEntries", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Show Preview Pane"
                    desc: "Side preview for images, links, color swatches, OCR text, QR codes, and transforms."
                    rowId: "clip_preview"
                    highlighted: tabRoot.host.highlightRowId === "clip_preview"
                    TogglePill { checked: Config.clipboardPreviewPane; onToggled: tabRoot.host.setCfg("clipboard.previewPane", !Config.clipboardPreviewPane) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Save Copied Images"
                    desc: "Store screenshots and copied images locally with cached thumbnails."
                    rowId: "clip_images"
                    highlighted: tabRoot.host.highlightRowId === "clip_images"
                    TogglePill { checked: Config.clipboardSaveImages; onToggled: tabRoot.host.setCfg("clipboard.saveImages", !Config.clipboardSaveImages) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    opacity: Config.clipboardSaveImages ? 1.0 : 0.45
                    enabled: Config.clipboardSaveImages
                    title: "Max Saved Images"
                    desc: Config.clipboardSaveImages
                        ? "Maximum non-favorite images retained on disk."
                        : "Enable Save Copied Images above to configure."
                    rowId: "clip_max_img"
                    highlighted: tabRoot.host.highlightRowId === "clip_max_img"
                    Stepper { value: Config.clipboardMaxImages; step: 10; minVal: 20; maxVal: 500; onStepped: (v) => tabRoot.host.setCfg("clipboard.maxImages", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    opacity: Config.clipboardSaveImages ? 1.0 : 0.45
                    enabled: Config.clipboardSaveImages
                    title: "Auto-Read Text in Images (OCR)"
                    desc: "Index text inside copied screenshots locally via tesseract so they are searchable."
                    rowId: "clip_ocr"
                    highlighted: tabRoot.host.highlightRowId === "clip_ocr"
                    TogglePill { checked: Config.clipboardAutoOcr; onToggled: tabRoot.host.setCfg("clipboard.autoOcr", !Config.clipboardAutoOcr) }
                }
            }

            // 3) PRIVACY & CLEANUP
            SettingCard {
                title: "PRIVACY & CLEANUP"
                subtitle: "Encrypted Favorites Vault protection and one-click history cleanup."
                titleColor: Theme.green

                SettingRow {
                    title: "Favorites Vault Encryption"
                    desc: "Locked items use native Argon2id + XChaCha20-Poly1305. Copied secrets auto-clear after "
                        + Math.round(Config.clipboardSecretClearMs / 1000) + " s."
                    Rectangle {
                        width: vStatTxt.implicitWidth + 14; height: 22
                        radius: Theme.chromeIsSlanted ? 0 : 4
                        color: Qt.alpha(Theme.green, 0.18)
                        border.color: Theme.green; border.width: 1
                        Text {
                            id: vStatTxt; anchors.centerIn: parent
                            text: "Protected"
                            color: Theme.isDark ? Theme.green : Theme.uiText
                            font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Clear Clipboard History"
                    desc: Clipboard.model.count + " items currently stored. Favorites and locked Vault items stay untouched."
                    rowId: "clip_clear"
                    highlighted: tabRoot.host.highlightRowId === "clip_clear"
                    ConfirmButton {
                        text: "Clear History"
                        confirmText: "Click Again to Clear"
                        onConfirmed: {
                            Clipboard.clearAll()
                            Notifs.notifySystem("CLIPBOARD", "CLEANED", "Favorites & locked items kept safe.", 1)
                            tabRoot.host.flashSaved()
                        }
                    }
                }
            }
        }
    }
}
