import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

// Native C11 System-Wide Theme & Cursor Engine control panel (`dotz-theme`).
// Syncs Hyprland, GTK 2/3/4/libadwaita, Qt 5/6, Kvantum, XWayland/Cursors,
// Terminals (Kitty/Foot/Alacritty), Browsers (Zen/Firefox), Electron/Vesktop,
// Zed, btop/Starship, and Flatpak in < 5 ms with zero UI freeze!
Item {
    id: tabRoot
    required property var host
    width: parent ? parent.width : 600
    implicitHeight: innerSlide.height
    height: implicitHeight

    Component.onCompleted: ThemeEngine.refreshDiscovery()
    onVisibleChanged: if (visible) ThemeEngine.refreshDiscovery()

    ManiaSlideItem {
        id: innerSlide
        visible: true
        width: tabRoot.width
        height: teCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: teCol
            width: parent.width
            spacing: 14

            CutoutText {
                text: "SYSTEM THEME ENGINE"
                color: Theme.gold
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2.5
                shadowX: 2
                shadowY: 2.5
                shadowSteps: 2
                font.family: Theme.titleFamily
                font.pixelSize: 28
            }

            // 1) MASTER SYNC + STATUS
            SettingCard {
                SettingRow {
                    title: "Auto-Sync Entire OS"
                    desc: "Whenever you switch dotz themes, accents, cursors, or fonts, native dotz-theme applies them everywhere (< 5 ms)."
                    TogglePill {
                        checked: ThemeEngine.enabled
                        onToggled: {
                            ThemeEngine.setProp("enabled", !ThemeEngine.enabled, false)
                            if (ThemeEngine.enabled) ThemeEngine.applyNow(true)
                            tabRoot.host.flashSaved()
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                Item {
                    width: parent.width
                    height: 30
                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: ThemeEngine.applying ? "APPLYING..." : ("STATUS: " + ThemeEngine.lastStatus)
                        color: ThemeEngine.applying ? Theme.gold : Theme.cyan
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 11
                        font.bold: true
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        ManiaButton {
                            text: "RESCAN"
                            quiet: true; fontSize: 10; barHeight: 24; popRoom: 6; minWidth: 74; slant: 5; shadowSize: 2
                            onClicked: ThemeEngine.refreshDiscovery()
                        }
                        ManiaButton {
                            text: "APPLY NOW"
                            accent: true; fontSize: 10; barHeight: 24; popRoom: 6; minWidth: 96; slant: 5; shadowSize: 2
                            onClicked: { ThemeEngine.applyNow(true); tabRoot.host.flashSaved() }
                        }
                    }
                }
            }

            // 1.5) LIVE DESIGNER TERMINAL & 16-COLOR ANSI PREVIEW CARD
            SettingCard {
                Item {
                    width: parent.width
                    height: 22
                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "LIVE COLOR PREVIEW"
                        color: Theme.gold
                        font.family: Theme.displayFamily
                        font.pixelSize: 13
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Slant {
                            width: modeTxt.implicitWidth + 16; height: 20; slant: 5
                            fill: Qt.alpha(Theme.surfaceHover, 0.9)
                            borderColor: Theme.gridLine; borderWidth: 1; shadowVisible: false
                            Text {
                                id: modeTxt; anchors.centerIn: parent
                                text: (ThemeEngine.lastThemeName || Theme.activeName || "DOTZ").toUpperCase() + " · " + (ThemeEngine.lastKind || "dark").toUpperCase()
                                color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                            }
                        }

                        Slant {
                            readonly property real cr: ThemeEngine.lastContrast || 0
                            readonly property string grade: cr >= 7.0 ? "AAA" : (cr >= 4.5 ? "AA" : "LOW")
                            readonly property color gcol: cr >= 7.0 ? Theme.green : (cr >= 4.5 ? Theme.gold : Theme.red)
                            width: wcagTxt.implicitWidth + 16; height: 20; slant: 5
                            fill: Qt.alpha(gcol, 0.22); borderColor: gcol; borderWidth: 1; shadowVisible: false
                            Text {
                                id: wcagTxt; anchors.centerIn: parent
                                text: cr > 0 ? ("WCAG " + cr.toFixed(1) + ":1 " + grade) : "WCAG —"
                                color: gcol; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                            }
                        }
                    }
                }

                // Miniature terminal preview using exact dotz-theme designer palette
                Rectangle {
                    id: termPreview
                    readonly property var a: (ThemeEngine.lastAnsi && ThemeEngine.lastAnsi.length === 16) ? ThemeEngine.lastAnsi : []
                    function c(idx, fb) { return (a.length > idx && a[idx]) ? a[idx] : fb }
                    function labelCol(hex) {
                        const s = String(hex || "#000000")
                        if (s.length < 7) return "#FFFFFF"
                        const r = parseInt(s.substr(1, 2), 16)
                        const g = parseInt(s.substr(3, 2), 16)
                        const b = parseInt(s.substr(5, 2), 16)
                        return ((r * 0.299 + g * 0.587 + b * 0.114) > 150) ? "#101218" : "#F5F7FC"
                    }

                    width: parent.width
                    height: 118
                    color: ThemeEngine.lastTermBg || "#10162B"
                    border.color: ThemeEngine.lastAccent || Theme.blue
                    border.width: 2

                    // Title bar strip
                    Rectangle {
                        id: termBar
                        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                        height: 22
                        color: Qt.darker(ThemeEngine.lastTermBg || "#10162B", 1.2)
                        Row {
                            anchors.left: parent.left; anchors.leftMargin: 8; anchors.verticalCenter: parent.verticalCenter
                            spacing: 6
                            Rectangle { width: 8; height: 8; radius: 4; color: termPreview.c(1, "#F05664") }
                            Rectangle { width: 8; height: 8; radius: 4; color: termPreview.c(3, "#F0CF52") }
                            Rectangle { width: 8; height: 8; radius: 4; color: termPreview.c(2, "#45D47C") }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: "kitty — zsh"
                            color: termPreview.c(8, "#7A8CB2")
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 10
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                            text: "BG " + (ThemeEngine.lastTermBg || "").toUpperCase()
                            color: termPreview.c(8, "#7A8CB2")
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 9
                        }
                    }

                    // Sample zsh syntax-highlighted lines
                    Column {
                        anchors.top: termBar.bottom; anchors.topMargin: 8
                        anchors.left: parent.left; anchors.leftMargin: 10
                        anchors.right: parent.right; anchors.rightMargin: 10
                        spacing: 4

                        Row {
                            spacing: 6
                            Text { text: "❯"; color: termPreview.c(5, "#C792EA"); font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            Text { text: "git"; color: termPreview.c(2, "#45D47C"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "status"; color: termPreview.c(4, "#5C8FFF"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "--short"; color: termPreview.c(6, "#48CBF2"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "# synced everywhere"; color: termPreview.c(8, "#4E6091"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                        }
                        Row {
                            spacing: 8
                            Text { text: "M"; color: termPreview.c(3, "#F0CF52"); font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            Text { text: "kitty/theme.conf"; color: termPreview.c(12, "#82AAFF"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "●"; color: termPreview.c(2, "#45D47C"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "zsh/dotz-theme.zsh"; color: ThemeEngine.lastTermFg || "#E8EEF8"; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "✕"; color: termPreview.c(1, "#F05664"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "bad-cmd"; color: termPreview.c(9, "#FF7A85"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                        }

                        // 16 ANSI color swatches (row 0..7 normal, row 8..15 bright)
                        Column {
                            width: parent.width
                            spacing: 3
                            topPadding: 4
                            Row {
                                width: parent.width
                                spacing: 3
                                Repeater {
                                    model: 8
                                    Rectangle {
                                        required property int index
                                        readonly property string hex: termPreview.c(index, "#232E54")
                                        width: (parent.width - 21) / 8
                                        height: 16
                                        color: hex
                                        border.color: Qt.alpha("#000000", 0.35)
                                        border.width: 1
                                        Text {
                                            anchors.centerIn: parent
                                            text: index
                                            color: termPreview.labelCol(parent.hex)
                                            opacity: 0.78
                                            font.family: Theme.uiMonoFamily
                                            font.pixelSize: 8
                                        }
                                    }
                                }
                            }
                            Row {
                                width: parent.width
                                spacing: 3
                                Repeater {
                                    model: 8
                                    Rectangle {
                                        required property int index
                                        readonly property string hex: termPreview.c(index + 8, "#4E6091")
                                        width: (parent.width - 21) / 8
                                        height: 16
                                        color: hex
                                        border.color: Qt.alpha("#000000", 0.35)
                                        border.width: 1
                                        Text {
                                            anchors.centerIn: parent
                                            text: index + 8
                                            color: termPreview.labelCol(parent.hex)
                                            opacity: 0.78
                                            font.family: Theme.uiMonoFamily
                                            font.pixelSize: 8
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 2) ACCENT COLOR OVERRIDE
            SettingCard {
                Text {
                    text: "ACCENT COLOR OVERRIDE"
                    color: Theme.gold
                    font.family: Theme.displayFamily
                    font.pixelSize: 13
                }
                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: "Leave empty to follow the active dotz theme's primary accent, or pick/enter any #RRGGBB to tint Hyprland, GTK, Qt, Kvantum, Kitty, Zed, btop, and browsers."
                    color: Theme.textSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                }
                Flow {
                    width: parent.width
                    spacing: 8
                    ManiaButton {
                        text: "THEME DEFAULT"
                        accent: ThemeEngine.accentOverride === ""
                        quiet: ThemeEngine.accentOverride !== ""
                        fontSize: 10; barHeight: 24; popRoom: 6; minWidth: 106; slant: 5; shadowSize: 2
                        onClicked: { ThemeEngine.setProp("accentOverride", ""); accentInput.text = ""; tabRoot.host.flashSaved() }
                    }
                    Repeater {
                        model: ["#2149C9", "#EBC846", "#28D8FF", "#D93E32", "#28AD5C", "#BB9AF7", "#FF9E64", "#F7768E"]
                        Rectangle {
                            required property string modelData
                            width: 28; height: 24
                            color: modelData
                            border.color: ThemeEngine.accentOverride.toUpperCase() === modelData.toUpperCase() ? Theme.white : Theme.ink
                            border.width: ThemeEngine.accentOverride.toUpperCase() === modelData.toUpperCase() ? 2.5 : 1.5
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    accentInput.text = modelData
                                    ThemeEngine.setProp("accentOverride", modelData)
                                    tabRoot.host.flashSaved()
                                }
                            }
                        }
                    }
                }
                Row {
                    spacing: 8
                    Rectangle {
                        width: 118; height: 26
                        color: Theme.surfaceDeep
                        border.color: accentInput.activeFocus ? Theme.gold : Theme.blue
                        border.width: 1.5
                        TextInput {
                            id: accentInput
                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                            verticalAlignment: Text.AlignVCenter
                            color: Theme.gold
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 11
                            text: ThemeEngine.accentOverride
                            onAccepted: {
                                const v = text.trim()
                                if (v === "" || /^#[0-9a-fA-F]{6}$/.test(v)) {
                                    ThemeEngine.setProp("accentOverride", v)
                                    tabRoot.host.flashSaved()
                                }
                            }
                        }
                    }
                    ManiaButton {
                        text: "SET #HEX"
                        fontSize: 10; barHeight: 24; popRoom: 6; minWidth: 76; slant: 5; shadowSize: 2
                        onClicked: accentInput.accepted()
                    }
                }
            }

            // 3) CURSORS, ICONS & GTK THEME (searchable sub-menus with live previews!)
            SettingCard {
                Text {
                    text: "CURSORS, ICONS & GTK THEME"
                    color: Theme.cyan
                    font.family: Theme.displayFamily
                    font.pixelSize: 13
                }
                AssetPicker {
                    label: "Cursor Theme"
                    hint: "Real decoded Xcursor/HyprCursor previews. Syncs Hyprland, XCursor, GTK 2/3/4, Qt 5/6, .Xresources, xsettingsd & Flatpak."
                    selected: ThemeEngine.cursorTheme
                    items: ThemeEngine.cursors
                    previewMode: "cursor"
                    previewMap: ThemeEngine.cursorPreviews
                    accentColor: ThemeEngine.lastAccent || Theme.blue
                    onPicked: (v) => { ThemeEngine.setProp("cursorTheme", v); tabRoot.host.flashSaved() }
                }
                SettingRow {
                    title: "Cursor Size"
                    desc: "Unified size applied across Wayland, XWayland, GTK, Qt, and Electron."
                    Stepper {
                        value: ThemeEngine.cursorSize; step: 2; minVal: 16; maxVal: 64; suffix: " px"
                        onStepped: (v) => { ThemeEngine.setProp("cursorSize", Math.round(v)); tabRoot.host.flashSaved() }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                AssetPicker {
                    label: "Icon Theme"
                    hint: "Live folder SVG previews loaded straight from each installed icon pack."
                    selected: ThemeEngine.iconTheme
                    items: ThemeEngine.icons
                    previewMode: "icon"
                    previewMap: ThemeEngine.iconPreviews
                    accentColor: ThemeEngine.lastAccent || Theme.blue
                    onPicked: (v) => { ThemeEngine.setProp("iconTheme", v); tabRoot.host.flashSaved() }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                AssetPicker {
                    label: "GTK Theme"
                    hint: "Paired with generated GTK 3/4/libadwaita CSS palette & gsettings."
                    selected: ThemeEngine.gtkTheme
                    items: ThemeEngine.gtkThemes
                    previewMode: "gtk"
                    accentColor: ThemeEngine.lastAccent || Theme.blue
                    onPicked: (v) => { ThemeEngine.setProp("gtkTheme", v); tabRoot.host.flashSaved() }
                }
            }

            // 4) HYPRLAND WINDOW CHROME & FONTS
            SettingCard {
                Text {
                    text: "HYPRLAND CHROME & FONTS"
                    color: Theme.gold
                    font.family: Theme.displayFamily
                    font.pixelSize: 13
                }
                SettingRow {
                    title: "Corner Rounding"
                    desc: "Global Hyprland window corner radius (px)."
                    Stepper { value: ThemeEngine.rounding; step: 1; minVal: 0; maxVal: 24; suffix: " px"; onStepped: (v) => ThemeEngine.setProp("rounding", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Border Size"
                    desc: "Thickness of active & inactive window borders (px)."
                    Stepper { value: ThemeEngine.borderSize; step: 1; minVal: 0; maxVal: 8; suffix: " px"; onStepped: (v) => ThemeEngine.setProp("borderSize", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Inner / Outer Gaps"
                    desc: "Window spacing inside Hyprland."
                    Row {
                        spacing: 8
                        Stepper { value: ThemeEngine.gapsIn; step: 1; minVal: 0; maxVal: 24; suffix: " in"; onStepped: (v) => ThemeEngine.setProp("gapsIn", Math.round(v)) }
                        Stepper { value: ThemeEngine.gapsOut; step: 1; minVal: 0; maxVal: 40; suffix: " out"; onStepped: (v) => ThemeEngine.setProp("gapsOut", Math.round(v)) }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Window Blur & Shadows"
                    desc: "Toggle compositor blur and Mania hard offset shadows."
                    Row {
                        spacing: 12
                        Row {
                            spacing: 6
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "BLUR"; color: Theme.textSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                            TogglePill { checked: ThemeEngine.blurEnabled; onToggled: ThemeEngine.setProp("blurEnabled", !ThemeEngine.blurEnabled) }
                        }
                        Row {
                            spacing: 6
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "SHADOW"; color: Theme.textSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                            TogglePill { checked: ThemeEngine.shadowEnabled; onToggled: ThemeEngine.setProp("shadowEnabled", !ThemeEngine.shadowEnabled) }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "System Font Size"
                    desc: "Shared UI/mono base size across GTK, Qt, and Hyprland groupbars."
                    Stepper { value: ThemeEngine.fontSize; step: 1; minVal: 8; maxVal: 18; suffix: " pt"; onStepped: (v) => ThemeEngine.setProp("fontSize", Math.round(v)) }
                }
            }

            // 5) PER-TARGET SYNC TOGGLES
            SettingCard {
                Text {
                    text: "TARGET APPS"
                    color: Theme.green
                    font.family: Theme.displayFamily
                    font.pixelSize: 13
                }
                Flow {
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: [
                            { k: "syncHyprland",   l: "HYPRLAND" },
                            { k: "syncCursors",    l: "CURSORS / XWAYLAND" },
                            { k: "syncGtk",        l: "GTK 2/3/4" },
                            { k: "syncQt",         l: "QT 5/6" },
                            { k: "syncKvantum",    l: "KVANTUM" },
                            { k: "syncTerminals",  l: "TERMINALS" },
                            { k: "syncElectron",   l: "ELECTRON / VESKTOP" },
                            { k: "syncBrowsers",   l: "BROWSERS (ZEN/FF)" },
                            { k: "syncZed",        l: "ZED EDITOR" },
                            { k: "syncShellTools", l: "STARSHIP / BAT / EZA / BTOP" },
                            { k: "syncFlatpak",    l: "FLATPAK (NATIVE)" }
                        ]
                        ManiaButton {
                            required property var modelData
                            text: (ThemeEngine[modelData.k] ? "✓ " : "✕ ") + modelData.l
                            accent: !!ThemeEngine[modelData.k]
                            quiet: !ThemeEngine[modelData.k]
                            fontSize: 10; barHeight: 24; popRoom: 6; minWidth: 96; slant: 5; shadowSize: 1
                            onClicked: {
                                ThemeEngine.setProp(modelData.k, !ThemeEngine[modelData.k], false)
                                tabRoot.host.flashSaved()
                            }
                        }
                    }
                }
            }

            // 6) SYSTEM DOCTOR
            SettingCard {
                Text {
                    text: "SYSTEM DOCTOR"
                    color: Theme.cyan
                    font.family: Theme.displayFamily
                    font.pixelSize: 13
                }
                Flow {
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: {
                            const d = ThemeEngine.doctor || ({})
                            return [
                                { l: "gsettings",   ok: !!d.hasGsettings },
                                { l: "hyprctl",     ok: !!d.hasHyprctl },
                                { l: "xsettingsd",     ok: !!d.hasXsettingsd },
                                { l: "xsettingsd live", ok: !!d.xsettingsdRunning },
                                { l: "xrdb",           ok: !!d.hasXrdb },
                                { l: "kvantum",        ok: !!d.hasKvantum },
                                { l: "flatpak",        ok: !!d.hasFlatpak },
                                { l: "XCursor cfg",    ok: !!d.xcursorSynced },
                                { l: "GTK3 css",       ok: !!d.gtk3Synced },
                                { l: "GTK4 css",       ok: !!d.gtk4Synced },
                                { l: "Qt6 palette",    ok: !!d.qt6Synced },
                                { l: "Kvantum cfg",    ok: !!d.kvantumSynced },
                                { l: "Zsh theme",      ok: !!d.zshSynced },
                                { l: "Starship",       ok: !!d.starshipSynced },
                                { l: "eza YAML",       ok: !!d.ezaSynced },
                                { l: "bat tmTheme",    ok: !!d.batSynced }
                            ]
                        }
                        Slant {
                            required property var modelData
                            width: docTxt.implicitWidth + 20
                            height: 22
                            slant: 5
                            fill: modelData.ok ? Qt.alpha(Theme.green, 0.25) : Qt.alpha(Theme.red, 0.22)
                            borderColor: modelData.ok ? Theme.green : Theme.red
                            borderWidth: 1.5
                            shadowVisible: false
                            Text {
                                id: docTxt
                                anchors.centerIn: parent
                                text: (modelData.ok ? "● " : "○ ") + modelData.l
                                color: modelData.ok ? Theme.green : Theme.white
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                    }
                }
            }
        }
    }
}
