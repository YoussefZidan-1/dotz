import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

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

            CutoutText {
                text: "SPOTLIGHT & CLIPBOARD"
                color: Theme.gold; outlineColor: Theme.ink; shadowColor: Theme.ink
                outlineWidth: 2.5; shadowX: 2; shadowY: 2.5; shadowSteps: 2
                font.family: Theme.titleFamily; font.pixelSize: 28
            }

            SettingCard {
                SettingRow {
                    title: "Spotlight Max Width"
                    desc: "Maximum horizontal width of the Smart Spotlight bar."
                    Stepper { value: Config.spotlightMaxWidth; step: 40; minVal: 480; maxVal: 1200; suffix: " px"; onStepped: (v) => tabRoot.host.setCfg("spotlight.maxWidth", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Max Visible Rows"
                    desc: "Rows displayed before scrolling."
                    Stepper { value: Config.spotlightMaxVisibleRows; step: 1; minVal: 3; maxVal: 10; onStepped: (v) => tabRoot.host.setCfg("spotlight.maxVisibleRows", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Emoji Result Cap"
                    desc: "Maximum emojis shown per query (keeps scrolling instant)."
                    Stepper { value: Config.spotlightEmojiResultLimit; step: 20; minVal: 40; maxVal: 400; onStepped: (v) => tabRoot.host.setCfg("spotlight.emojiResultLimit", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Link Preview Circle Size"
                    desc: "Diameter of circular website icons in Clipboard mode."
                    Stepper { value: Config.spotlightLinkBadgeSize; step: 2; minVal: 20; maxVal: 44; suffix: " px"; onStepped: (v) => tabRoot.host.setCfg("spotlight.linkBadgeSize", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Clipboard History Limit"
                    desc: "Max non-favorite entries saved across reboots."
                    Stepper { value: Config.clipboardMaxEntries; step: 50; minVal: 100; maxVal: 2000; onStepped: (v) => tabRoot.host.setCfg("clipboard.maxEntries", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Save Copied Images"
                    desc: "Store screenshots & copied images in history with thumbnails."
                    TogglePill { checked: Config.clipboardSaveImages; onToggled: tabRoot.host.setCfg("clipboard.saveImages", !Config.clipboardSaveImages) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Max Saved Images"
                    desc: "Maximum non-favorite images retained on disk."
                    Stepper { value: Config.clipboardMaxImages; step: 10; minVal: 20; maxVal: 500; onStepped: (v) => tabRoot.host.setCfg("clipboard.maxImages", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Auto OCR on Images"
                    desc: "Index text inside copied screenshots locally via tesseract."
                    TogglePill { checked: Config.clipboardAutoOcr; onToggled: tabRoot.host.setCfg("clipboard.autoOcr", !Config.clipboardAutoOcr) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Clipboard Preview Pane"
                    desc: "Show live image, link card, color swatch, OCR, QR & transforms."
                    TogglePill { checked: Config.clipboardPreviewPane; onToggled: tabRoot.host.setCfg("clipboard.previewPane", !Config.clipboardPreviewPane) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Clear General Clipboard"
                    desc: "Removes history while keeping Favorites & locked vault items."
                    ManiaButton {
                        text: "CLEAR HISTORY"
                        danger: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 124; slant: 6; shadowSize: 2
                        onClicked: { Clipboard.clearAll(); Notifs.notifySystem("CLIPBOARD", "CLEANED", "Favorites & locked items kept safe.", 1) }
                    }
                }
            }
        }
    }
}
