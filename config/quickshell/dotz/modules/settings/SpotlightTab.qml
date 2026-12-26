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
                    title: "Clear General Clipboard"
                    desc: "Removes history while keeping Favorites & locked vault items."
                    ManiaButton {
                        text: "CLEAR HISTORY"
                        danger: true; fontSize: 11; barHeight: 26; popRoom: 8; minWidth: 124; slant: 6; shadowSize: 2
                        onClicked: { Clipboard.clearAll(); Notifs.pushTest("CLIPBOARD", "CLEANED", "Favorites & locked items kept safe.", 1) }
                    }
                }
            }
        }
    }
}
