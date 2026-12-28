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
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Default Web Search Engine"
                    desc: "Used for ? queries and fallback web search in Spotlight."
                    wrapControls: true
                    Flow {
                        spacing: 5
                        Repeater {
                            model: ["g", "ddg", "gh", "arch", "w", "yt"]
                            ManiaButton {
                                required property string modelData
                                text: "!" + modelData.toUpperCase()
                                popOut: false
                                accent: Config.spotlightDefaultBang === modelData
                                quiet: Config.spotlightDefaultBang !== modelData
                                fontSize: 10; barHeight: 22; hPadding: 10; minWidth: 46; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                                onClicked: tabRoot.host.setCfg("spotlight.defaultBang", modelData)
                            }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Reset Launcher Learning"
                    desc: "Clear saved frecency rankings for apps and commands."
                    ConfirmButton {
                        text: "Reset Frecency"
                        confirmText: "Confirm Reset"
                        onConfirmed: {
                            SpotlightEngine.resetFrecency()
                            tabRoot.host.flashSaved()
                        }
                    }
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
                    title: "Enter Pastes Directly"
                    desc: "Copy and auto-paste into the focused window via wtype (Shift+Enter always swaps)."
                    TogglePill { checked: Config.clipboardEnterPastes; onToggled: tabRoot.host.setCfg("clipboard.enterPastes", !Config.clipboardEnterPastes) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Secret Shield Policy"
                    desc: "What to do when an API key, token, or private key is copied."
                    wrapControls: true
                    Flow {
                        spacing: 5
                        Repeater {
                            model: [
                                { id: "warn", l: "Warn" },
                                { id: "ephemeral", l: "60s Expire" },
                                { id: "auto_lock", l: "Prompt Lock" },
                                { id: "ignore", l: "Skip Saving" }
                            ]
                            ManiaButton {
                                required property var modelData
                                text: modelData.l
                                popOut: false
                                accent: Config.clipboardSecretPolicy === modelData.id
                                quiet: Config.clipboardSecretPolicy !== modelData.id
                                fontSize: 10; barHeight: 22; hPadding: 10; minWidth: 74; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                                onClicked: tabRoot.host.setCfg("clipboard.secretPolicy", modelData.id)
                            }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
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

            // 4) SNIPPETS MANAGER
            SettingCard {
                title: "SNIPPETS (s  /  ;)"
                subtitle: "Supports {{date}}, {{time}}, {{datetime}}, {{year}}, {{clipboard}}, {{uuid}}."
                titleColor: Theme.gold

                Flow {
                    width: parent.width
                    spacing: 6
                    Rectangle {
                        width: 90; height: 26; color: Theme.surfaceDeep; border.color: Theme.gridLine; border.width: 1
                        TextInput {
                            id: snTrig; anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6; verticalAlignment: Text.AlignVCenter
                            color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                            Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "trigger"; color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                        }
                    }
                    Rectangle {
                        width: Math.max(120, parent.width - 178); height: 26; color: Theme.surfaceDeep; border.color: Theme.gridLine; border.width: 1
                        TextInput {
                            id: snBody; anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6; verticalAlignment: Text.AlignVCenter
                            color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                            Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Body with {{date}} / {{clipboard}}..."; color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                        }
                    }
                    ManiaButton {
                        text: "Add"
                        accent: true; popOut: false; fontSize: 10; barHeight: 26; minWidth: 74; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                        onClicked: {
                            if (Clipboard.addSnippet(snTrig.text, snTrig.text, snBody.text)) {
                                snTrig.text = ""; snBody.text = ""
                                tabRoot.host.flashSaved()
                            }
                        }
                    }
                }

                Repeater {
                    model: Clipboard.snippets
                    Rectangle {
                        required property var modelData
                        width: parent.width; height: 30
                        color: Theme.surfaceDeep; border.color: Theme.gridLine; border.width: 1
                        Row {
                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 6; spacing: 8
                            Text { anchors.verticalCenter: parent.verticalCenter; text: ";" + modelData.trigger; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true; width: 78; elide: Text.ElideRight }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.body; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; width: Math.max(80, parent.width - 122); elide: Text.ElideRight; textFormat: Text.PlainText }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter; text: "×"; color: Theme.red; font.pixelSize: 13; font.bold: true
                                MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: { Clipboard.removeSnippet(modelData.id); tabRoot.host.flashSaved() } }
                            }
                        }
                    }
                }
            }
        }
    }
}
