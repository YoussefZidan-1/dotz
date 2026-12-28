import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

// Native C11 System-Wide Theme & Cursor Engine control panel (`dotz-theme`).
// Syncs Hyprland, GTK 2/3/4/dotz-gtk, Qt 5/6, KDE/Dolphin, parameterized Kvantum SVG,
// XWayland/Cursors, Terminals (Kitty/Foot/Alacritty), Zsh/Starship/eza/bat/btop,
// Neovim/Yazi/lazygit, Browsers, Electron/Vesktop, Zed, and native Flatpak.
Item {
    id: tabRoot
    required property var host
    width: parent ? parent.width : 600
    implicitHeight: innerSlide.height
    height: implicitHeight

    property string previewTab: "terminal"   // "terminal" | "ui" | "code"
    property string extractKind: "dark"      // "dark" | "light"
    property string extractScheme: "tonal"   // "tonal" | "vibrant" | "pastel" | "monochrome" | "fidelity"
    readonly property var themeIds: Theme.catalog.map(t => t.id)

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

            // 1) MASTER SYNC + STATUS + SNAPSHOT/ROLLBACK
            SettingCard {
                SettingRow {
                    title: "Auto-Sync Entire OS"
                    desc: "Applies active theme, accent, cursor, fonts & rounding to every desktop toolkit in milliseconds."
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
                        anchors.right: actionRow.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: ThemeEngine.applying ? "APPLYING..." : ("STATUS: " + ThemeEngine.lastStatus)
                        color: ThemeEngine.applying ? Theme.gold : Theme.cyan
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 11
                        font.bold: true
                    }
                    Row {
                        id: actionRow
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        ManiaButton {
                            text: "SNAPSHOT"
                            popOut: false; quiet: true; fontSize: 9; barHeight: 24; minWidth: 74; slant: 5; shadowSize: 1
                            onClicked: { ThemeEngine.takeSnapshot(); tabRoot.host.flashSaved() }
                        }
                        ManiaButton {
                            visible: !!(ThemeEngine.doctor && ThemeEngine.doctor.hasSnapshot)
                            text: "ROLLBACK"
                            popOut: false; quiet: true; fontSize: 9; barHeight: 24; minWidth: 74; slant: 5; shadowSize: 1
                            onClicked: { ThemeEngine.rollbackSnapshot(); tabRoot.host.flashSaved() }
                        }
                        ManiaButton {
                            text: "RESCAN"
                            popOut: false; quiet: true; fontSize: 9; barHeight: 24; minWidth: 64; slant: 5; shadowSize: 1
                            onClicked: ThemeEngine.refreshDiscovery()
                        }
                        ManiaButton {
                            text: "APPLY NOW"
                            popOut: false; accent: true; fontSize: 9; barHeight: 24; minWidth: 84; slant: 5; shadowSize: 2
                            onClicked: { ThemeEngine.applyNow(true); tabRoot.host.flashSaved() }
                        }
                    }
                }
            }

            // 2) MULTI-MODE LIVE DESIGNER PREVIEW (TERMINAL | GTK/QT | CODE)
            SettingCard {
                Item {
                    width: parent.width
                    height: 24
                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Repeater {
                            model: [
                                { id: "terminal", label: "TERMINAL" },
                                { id: "ui",       label: "GTK / QT" },
                                { id: "code",     label: "CODE" }
                            ]
                            ManiaButton {
                                required property var modelData
                                text: modelData.label
                                popOut: false
                                accent: tabRoot.previewTab === modelData.id
                                quiet: tabRoot.previewTab !== modelData.id
                                fontSize: 9; barHeight: 22; minWidth: 70; slant: 5; shadowSize: 1
                                onClicked: tabRoot.previewTab = modelData.id
                            }
                        }
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Slant {
                            width: modeTxt.implicitWidth + 14; height: 20; slant: 5
                            fill: Qt.alpha(Theme.surfaceHover, 0.9)
                            borderColor: Theme.gridLine; borderWidth: 1; shadowVisible: false
                            Text {
                                id: modeTxt; anchors.centerIn: parent
                                text: (ThemeEngine.lastThemeName || Theme.name || "DOTZ").toUpperCase() + " · " + (ThemeEngine.lastKind || "dark").toUpperCase()
                                color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                            }
                        }

                        Slant {
                            id: wcagPill
                            readonly property real cr: ThemeEngine.lastContrast || 0
                            readonly property string grade: cr >= 7.0 ? "AAA" : (cr >= 4.5 ? "AA" : "LOW")
                            readonly property color gcol: cr >= 7.0 ? Theme.green : (cr >= 4.5 ? Theme.gold : Theme.red)
                            width: wcagTxt.implicitWidth + 14; height: 20; slant: 5
                            fill: Qt.alpha(wcagPill.gcol, 0.22); borderColor: wcagPill.gcol; borderWidth: 1; shadowVisible: false
                            Text {
                                id: wcagTxt; anchors.centerIn: parent
                                text: wcagPill.cr > 0 ? ("WCAG " + wcagPill.cr.toFixed(1) + ":1 " + wcagPill.grade) : "WCAG —"
                                color: wcagPill.gcol; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                            }
                        }
                    }
                }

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
                    height: 122
                    color: ThemeEngine.lastTermBg || "#10162B"
                    border.color: ThemeEngine.lastAccent || Theme.blue
                    border.width: 2

                    // Shared title bar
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
                            text: tabRoot.previewTab === "terminal" ? "kitty — zsh"
                                : (tabRoot.previewTab === "ui" ? "GTK / Qt / Kvantum Window" : "neovim — dotz_theme.lua")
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

                    // TAB 1: TERMINAL + 16 ANSI SWATCHES
                    Column {
                        visible: tabRoot.previewTab === "terminal"
                        anchors.top: termBar.bottom; anchors.topMargin: 8
                        anchors.left: parent.left; anchors.leftMargin: 10
                        anchors.right: parent.right; anchors.rightMargin: 10
                        spacing: 4

                        Row {
                            spacing: 6
                            Text { text: "❯"; color: termPreview.c(5, "#C792EA"); font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            Text { text: "eza"; color: termPreview.c(2, "#45D47C"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "--icons"; color: termPreview.c(6, "#48CBF2"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "~/.config/"; color: termPreview.c(4, "#5C8FFF"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "# synced"; color: termPreview.c(8, "#4E6091"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                        }
                        Row {
                            spacing: 8
                            Text { text: "M"; color: termPreview.c(3, "#F0CF52"); font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            Text { text: "Kvantum/dotz.svg"; color: termPreview.c(12, "#82AAFF"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "●"; color: termPreview.c(2, "#45D47C"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "Dotz.colors"; color: ThemeEngine.lastTermFg || "#E8EEF8"; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "✕"; color: termPreview.c(1, "#F05664"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "err"; color: termPreview.c(9, "#FF7A85"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                        }

                        Column {
                            width: parent.width; spacing: 3; topPadding: 5
                            Row {
                                width: parent.width; spacing: 3
                                Repeater {
                                    model: 8
                                    Rectangle {
                                        required property int index
                                        readonly property string hex: termPreview.c(index, "#232E54")
                                        width: (parent.width - 21) / 8; height: 17
                                        color: hex; border.color: Qt.alpha("#000000", 0.35); border.width: 1
                                        Text { anchors.centerIn: parent; text: index; color: termPreview.labelCol(parent.hex); opacity: 0.8; font.family: Theme.uiMonoFamily; font.pixelSize: 8 }
                                    }
                                }
                            }
                            Row {
                                width: parent.width; spacing: 3
                                Repeater {
                                    model: 8
                                    Rectangle {
                                        required property int index
                                        readonly property string hex: termPreview.c(index + 8, "#4E6091")
                                        width: (parent.width - 21) / 8; height: 17
                                        color: hex; border.color: Qt.alpha("#000000", 0.35); border.width: 1
                                        Text { anchors.centerIn: parent; text: index + 8; color: termPreview.labelCol(parent.hex); opacity: 0.8; font.family: Theme.uiMonoFamily; font.pixelSize: 8 }
                                    }
                                }
                            }
                        }
                    }

                    // TAB 2: MINI GTK / QT / KVANTUM WINDOW PREVIEW
                    Row {
                        visible: tabRoot.previewTab === "ui"
                        anchors.top: termBar.bottom; anchors.bottom: parent.bottom
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.margins: 8
                        spacing: 8

                        Rectangle {
                            width: 120; height: parent.height
                            radius: Math.min(8, ThemeEngine.rounding)
                            color: Qt.lighter(ThemeEngine.lastTermBg || "#10162B", 1.15)
                            border.color: termPreview.c(8, "#4E6091"); border.width: 1
                            Column {
                                anchors.fill: parent; anchors.margins: 6; spacing: 5
                                Rectangle {
                                    width: parent.width; height: 20; radius: Math.min(6, ThemeEngine.rounding)
                                    color: ThemeEngine.lastAccent || Theme.blue
                                    Text { anchors.centerIn: parent; text: "Documents"; color: "#FFFFFF"; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                }
                                Rectangle {
                                    width: parent.width; height: 18; radius: Math.min(6, ThemeEngine.rounding)
                                    color: "transparent"
                                    Text { anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: "Downloads"; color: ThemeEngine.lastTermFg; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                }
                                Rectangle {
                                    width: parent.width; height: 18; radius: Math.min(6, ThemeEngine.rounding)
                                    color: "transparent"
                                    Text { anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: "Pictures"; color: termPreview.c(8, "#7A8CB2"); font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                }
                            }
                        }

                        Column {
                            width: parent.width - 128
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            Rectangle {
                                width: parent.width; height: 26; radius: Math.min(6, ThemeEngine.rounding)
                                color: Qt.darker(ThemeEngine.lastTermBg || "#10162B", 1.1)
                                border.color: ThemeEngine.lastAccent || Theme.blue; border.width: 1.5
                                Text { anchors.left: parent.left; anchors.leftMargin: 8; anchors.verticalCenter: parent.verticalCenter; text: "Search files..."; color: termPreview.c(8, "#7A8CB2"); font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                            }
                            Row {
                                spacing: 8
                                Rectangle {
                                    width: 82; height: 26; radius: Math.min(6, ThemeEngine.rounding)
                                    color: ThemeEngine.lastAccent || Theme.blue
                                    Text { anchors.centerIn: parent; text: "Primary"; color: "#FFFFFF"; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                }
                                Rectangle {
                                    width: 82; height: 26; radius: Math.min(6, ThemeEngine.rounding)
                                    color: Qt.lighter(ThemeEngine.lastTermBg || "#10162B", 1.25)
                                    border.color: termPreview.c(8, "#4E6091"); border.width: 1
                                    Text { anchors.centerIn: parent; text: "Secondary"; color: ThemeEngine.lastTermFg; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                }
                                Rectangle {
                                    width: 68; height: 26; radius: Math.min(6, ThemeEngine.rounding)
                                    color: Qt.alpha(termPreview.c(2, "#45D47C"), 0.24)
                                    border.color: termPreview.c(2, "#45D47C"); border.width: 1
                                    Text { anchors.centerIn: parent; text: "Saved"; color: termPreview.c(2, "#45D47C"); font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                }
                            }
                        }
                    }

                    // TAB 3: SYNTAX-HIGHLIGHTED CODE PREVIEW
                    Column {
                        visible: tabRoot.previewTab === "code"
                        anchors.top: termBar.bottom; anchors.topMargin: 10
                        anchors.left: parent.left; anchors.leftMargin: 12
                        anchors.right: parent.right; anchors.rightMargin: 12
                        spacing: 4
                        Row {
                            spacing: 6
                            Text { text: "local"; color: termPreview.c(5, "#C792EA"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "theme"; color: ThemeEngine.lastTermFg; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "="; color: termPreview.c(6, "#48CBF2"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "require"; color: termPreview.c(4, "#5C8FFF"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "(\"dotz_theme\")"; color: termPreview.c(2, "#45D47C"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                        }
                        Row {
                            spacing: 6
                            Text { text: "if"; color: termPreview.c(5, "#C792EA"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "contrast >= "; color: ThemeEngine.lastTermFg; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "7.0"; color: termPreview.c(3, "#F0CF52"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "then"; color: termPreview.c(5, "#C792EA"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "-- WCAG AAA"; color: termPreview.c(8, "#4E6091"); font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.italic: true }
                        }
                        Row {
                            spacing: 6
                            Text { text: "  theme.apply"; color: termPreview.c(4, "#5C8FFF"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "("; color: ThemeEngine.lastTermFg; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "true"; color: termPreview.c(3, "#F0CF52"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: ")"; color: ThemeEngine.lastTermFg; font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                            Text { text: "end"; color: termPreview.c(5, "#C792EA"); font.family: Theme.uiMonoFamily; font.pixelSize: 11 }
                        }
                    }
                }
            }

            // 3) WALLPAPER-ADAPTIVE THEME GENERATOR (NATIVE C11 K-MEANS PNG/JPEG!)
            SettingCard {
                Text {
                    text: "WALLPAPER → THEME GENERATOR"
                    color: Theme.gold
                    font.family: Theme.displayFamily
                    font.pixelSize: 13
                }
                Text {
                    width: parent.width; wrapMode: Text.Wrap
                    text: "Perceptual Oklch / Material You 3 tone generator in C11 (< 10 ms). Enforces WCAG contrast, saves to ~/.config/dotz/themes/, and applies everywhere."
                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }
                Flow {
                    width: parent.width; spacing: 6
                    Repeater {
                        model: [
                            { id: "tonal",      l: "M3 TONAL" },
                            { id: "vibrant",    l: "VIBRANT" },
                            { id: "pastel",     l: "PASTEL" },
                            { id: "monochrome", l: "MONO" },
                            { id: "fidelity",   l: "FIDELITY" }
                        ]
                        ManiaButton {
                            required property var modelData
                            text: modelData.l
                            popOut: false
                            accent: tabRoot.extractScheme === modelData.id
                            quiet: tabRoot.extractScheme !== modelData.id
                            fontSize: 9; barHeight: 22; minWidth: 66; slant: 5; shadowSize: 1
                            onClicked: tabRoot.extractScheme = modelData.id
                        }
                    }
                }
                Row {
                    spacing: 8
                    Rectangle {
                        width: 168; height: 26
                        color: Theme.surfaceDeep
                        border.color: wpNameInput.activeFocus ? Theme.gold : Theme.blue
                        border.width: 1.5
                        TextInput {
                            id: wpNameInput
                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                            verticalAlignment: Text.AlignVCenter
                            color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                            text: "Wallpaper Adaptive"
                        }
                    }
                    ManiaButton {
                        text: "DARK"
                        popOut: false; accent: tabRoot.extractKind === "dark"; quiet: tabRoot.extractKind !== "dark"
                        fontSize: 10; barHeight: 24; minWidth: 56; slant: 5; shadowSize: 1
                        onClicked: tabRoot.extractKind = "dark"
                    }
                    ManiaButton {
                        text: "LIGHT"
                        popOut: false; accent: tabRoot.extractKind === "light"; quiet: tabRoot.extractKind !== "light"
                        fontSize: 10; barHeight: 24; minWidth: 58; slant: 5; shadowSize: 1
                        onClicked: tabRoot.extractKind = "light"
                    }
                    ManiaButton {
                        text: ThemeEngine.extracting ? "EXTRACTING..." : "GENERATE"
                        popOut: false; accent: true; fontSize: 10; barHeight: 24; minWidth: 96; slant: 5; shadowSize: 2
                        onClicked: {
                            const wp = Depth.wallpaperPath || Depth.defaultWallpaper
                            ThemeEngine.extractFromWallpaper(wp, tabRoot.extractKind, wpNameInput.text.trim() || "Wallpaper Adaptive", tabRoot.extractScheme)
                            tabRoot.host.flashSaved()
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Live Album-Art Accent"
                    desc: "Subtly tint the OS accent from currently playing MPRIS cover art (reverts when paused)."
                    TogglePill { checked: ThemeEngine.mediaAccentSync; onToggled: ThemeEngine.setProp("mediaAccentSync", !ThemeEngine.mediaAccentSync, false) }
                }
            }

            // 4) ACCENT COLOR OVERRIDE
            SettingCard {
                Text { text: "ACCENT COLOR OVERRIDE"; color: Theme.gold; font.family: Theme.displayFamily; font.pixelSize: 13 }
                Flow {
                    width: parent.width; spacing: 8
                    ManiaButton {
                        text: "THEME DEFAULT"
                        popOut: false; accent: ThemeEngine.accentOverride === ""; quiet: ThemeEngine.accentOverride !== ""
                        fontSize: 10; barHeight: 24; minWidth: 106; slant: 5; shadowSize: 1
                        onClicked: { ThemeEngine.setProp("accentOverride", ""); accentInput.text = ""; tabRoot.host.flashSaved() }
                    }
                    Repeater {
                        model: ["#2149C9", "#EBC846", "#28D8FF", "#D93E32", "#28AD5C", "#BB9AF7", "#FF9E64", "#F7768E"]
                        Rectangle {
                            required property string modelData
                            width: 28; height: 24; color: modelData
                            border.color: ThemeEngine.accentOverride.toUpperCase() === modelData.toUpperCase() ? Theme.white : Theme.ink
                            border.width: ThemeEngine.accentOverride.toUpperCase() === modelData.toUpperCase() ? 2.5 : 1.5
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { accentInput.text = modelData; ThemeEngine.setProp("accentOverride", modelData); tabRoot.host.flashSaved() }
                            }
                        }
                    }
                    Rectangle {
                        readonly property string curTrim: accentInput.text.trim()
                        readonly property bool hexValid: curTrim === "" || /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/.test(curTrim)
                        width: 96; height: 24; color: Theme.surfaceDeep
                        border.color: !hexValid ? Theme.red : (accentInput.activeFocus ? Theme.gold : Theme.blue); border.width: 1.5
                        TextInput {
                            id: accentInput
                            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                            verticalAlignment: Text.AlignVCenter; color: parent.hexValid ? Theme.gold : Theme.red
                            font.family: Theme.uiMonoFamily; font.pixelSize: 10
                            text: ThemeEngine.accentOverride
                            onAccepted: {
                                let v = text.trim()
                                if (/^#[0-9a-fA-F]{3}$/.test(v)) {
                                    v = "#" + v[1] + v[1] + v[2] + v[2] + v[3] + v[3]
                                    text = v.toUpperCase()
                                }
                                if (v === "" || /^#[0-9a-fA-F]{6}$/.test(v)) {
                                    ThemeEngine.setProp("accentOverride", v.toUpperCase()); tabRoot.host.flashSaved()
                                }
                            }
                        }
                    }
                }
            }

            // 5) CURSORS, MULTI-SHAPE STRIP, ICONS & GTK THEME
            SettingCard {
                Text { text: "CURSORS, ICONS & GTK THEME"; color: Theme.cyan; font.family: Theme.displayFamily; font.pixelSize: 13 }
                AssetPicker {
                    label: "Cursor Theme"
                    hint: "Real decoded Xcursor/HyprCursor previews. Syncs Hyprland, XCursor, GTK 2/3/4, Qt 5/6, KDE, .Xresources, xsettingsd & Flatpak."
                    selected: ThemeEngine.cursorTheme
                    items: ThemeEngine.cursors
                    previewMode: "cursor"
                    previewMap: ThemeEngine.cursorPreviews
                    accentColor: ThemeEngine.lastAccent || Theme.blue
                    onPicked: (v) => { ThemeEngine.setProp("cursorTheme", v); tabRoot.host.flashSaved() }
                }

                // Multi-shape live cursor strip (arrow, pointer, text, wait)
                Row {
                    width: parent.width; spacing: 8
                    Repeater {
                        model: [
                            { k: "arrow",   l: "ARROW" },
                            { k: "pointer", l: "POINTER" },
                            { k: "text",    l: "TEXT" },
                            { k: "wait",    l: "WAIT" }
                        ]
                        Rectangle {
                            required property var modelData
                            readonly property string src: (ThemeEngine.cursorStrip && ThemeEngine.cursorStrip[modelData.k]) ? ThemeEngine.cursorStrip[modelData.k] : ""
                            width: (parent.width - 24) / 4; height: 48
                            color: "#2C354A"; border.color: Theme.gridLine; border.width: 1
                            Image {
                                visible: parent.src.length > 0
                                anchors.top: parent.top; anchors.topMargin: 5; anchors.horizontalCenter: parent.horizontalCenter
                                width: 22; height: 22; sourceSize.width: 44; sourceSize.height: 44
                                fillMode: Image.PreserveAspectFit; smooth: true; source: parent.src
                            }
                            Text {
                                visible: parent.src.length === 0
                                anchors.top: parent.top; anchors.topMargin: 7; anchors.horizontalCenter: parent.horizontalCenter
                                text: "—"; color: Theme.textDim; font.pixelSize: 12
                            }
                            Text {
                                anchors.bottom: parent.bottom; anchors.bottomMargin: 3; anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.l; color: Theme.textSub; font.family: Theme.uiMonoFamily; font.pixelSize: 8; font.bold: true
                            }
                        }
                    }
                }

                SettingRow {
                    title: "Cursor Size"
                    desc: "Unified size applied across Wayland, XWayland, GTK, Qt, KDE, and Electron."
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
                    label: "GTK Theme Base"
                    hint: "Paired with GTK 3/4 CSS & generated ~/.local/share/themes/dotz-gtk wrapper."
                    selected: ThemeEngine.gtkTheme
                    items: ThemeEngine.gtkThemes
                    previewMode: "gtk"
                    accentColor: ThemeEngine.lastAccent || Theme.blue
                    onPicked: (v) => { ThemeEngine.setProp("gtkTheme", v); tabRoot.host.flashSaved() }
                }
            }

            // 6) HYPRLAND CHROME, TERMINALS & DAY/NIGHT SCHEDULER
            SettingCard {
                Text { text: "WINDOW CHROME & TERMINALS"; color: Theme.gold; font.family: Theme.displayFamily; font.pixelSize: 13 }
                SettingRow {
                    title: "Corner Rounding"
                    desc: "Synced across Hyprland, dotz-gtk wrapper, and Kvantum."
                    Stepper { value: ThemeEngine.rounding; step: 1; minVal: 0; maxVal: 24; suffix: " px"; onStepped: (v) => ThemeEngine.setProp("rounding", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Border Size & Gaps"
                    desc: "Hyprland border width plus inner/outer gaps."
                    Row {
                        spacing: 6
                        Stepper { value: ThemeEngine.borderSize; step: 1; minVal: 0; maxVal: 8; suffix: " bdr"; onStepped: (v) => ThemeEngine.setProp("borderSize", Math.round(v)) }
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
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "BLUR"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                            TogglePill { checked: ThemeEngine.blurEnabled; onToggled: ThemeEngine.setProp("blurEnabled", !ThemeEngine.blurEnabled) }
                        }
                        Row {
                            spacing: 6
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "SHADOW"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                            TogglePill { checked: ThemeEngine.shadowEnabled; onToggled: ThemeEngine.setProp("shadowEnabled", !ThemeEngine.shadowEnabled) }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Keep Terminals Dark"
                    desc: "Keep Kitty/Foot/Alacritty on a harmonious dark companion palette even in Light Mode."
                    TogglePill { checked: ThemeEngine.keepTerminalsDark; onToggled: ThemeEngine.setProp("keepTerminalsDark", !ThemeEngine.keepTerminalsDark) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Terminal Opacity"
                    desc: "Applies to Kitty background_opacity, Foot alpha, and Alacritty opacity."
                    Stepper { value: ThemeEngine.terminalOpacity; step: 5; minVal: 60; maxVal: 100; suffix: "%"; onStepped: (v) => ThemeEngine.setProp("terminalOpacity", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "System Font Size"
                    desc: "Shared UI/mono base size across GTK, Qt, KDE, and Hyprland."
                    Stepper { value: ThemeEngine.fontSize; step: 1; minVal: 8; maxVal: 18; suffix: " pt"; onStepped: (v) => ThemeEngine.setProp("fontSize", Math.round(v)) }
                }
            }

            // 7) DAY / NIGHT AUTO-SCHEDULER (collapsible!)
            SettingCard {
                id: schedCard
                property bool open: false
                Item {
                    width: parent.width; height: 22
                    Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: (schedCard.open ? "▾ " : "▸ ") + "DAY / NIGHT AUTO-SCHEDULER"; color: Theme.cyan; font.family: Theme.displayFamily; font.pixelSize: 13 }
                    Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: ThemeEngine.autoSchedule ? "ON" : "OFF"; color: ThemeEngine.autoSchedule ? Theme.green : Theme.uiTextDim; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: schedCard.open = !schedCard.open }
                }
                SettingRow {
                    visible: schedCard.open
                    title: "Automatic Switching"
                    desc: "Switch between your favorite light and dark themes automatically by hour."
                    TogglePill { checked: ThemeEngine.autoSchedule; onToggled: ThemeEngine.setProp("autoSchedule", !ThemeEngine.autoSchedule, false) }
                }
                Row {
                    visible: schedCard.open && ThemeEngine.autoSchedule
                    width: parent.width; spacing: 12
                    Stepper { value: ThemeEngine.dayStartHour; step: 1; minVal: 0; maxVal: 23; suffix: ":00 Day"; onStepped: (v) => ThemeEngine.setProp("dayStartHour", Math.round(v), false) }
                    Stepper { value: ThemeEngine.nightStartHour; step: 1; minVal: 0; maxVal: 23; suffix: ":00 Night"; onStepped: (v) => ThemeEngine.setProp("nightStartHour", Math.round(v), false) }
                }
                AssetPicker {
                    visible: schedCard.open && ThemeEngine.autoSchedule
                    label: "Day Theme"
                    selected: ThemeEngine.dayTheme
                    items: tabRoot.themeIds
                    previewMode: "gtk"
                    accentColor: Theme.gold
                    onPicked: (v) => { ThemeEngine.setProp("dayTheme", v, false); tabRoot.host.flashSaved() }
                }
                AssetPicker {
                    visible: schedCard.open && ThemeEngine.autoSchedule
                    label: "Night Theme"
                    selected: ThemeEngine.nightTheme
                    items: tabRoot.themeIds
                    previewMode: "gtk"
                    accentColor: Theme.blue
                    onPicked: (v) => { ThemeEngine.setProp("nightTheme", v, false); tabRoot.host.flashSaved() }
                }
            }

            // 8) PER-TARGET SYNC TOGGLES (collapsible!)
            SettingCard {
                id: targetsCard
                property bool open: false
                Item {
                    width: parent.width; height: 22
                    Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: (targetsCard.open ? "▾ " : "▸ ") + "TARGET APPS"; color: Theme.green; font.family: Theme.displayFamily; font.pixelSize: 13 }
                    Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: targetsCard.open ? "HIDE" : "CONFIGURE"; color: Theme.uiTextDim; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: targetsCard.open = !targetsCard.open }
                }
                Flow {
                    visible: targetsCard.open
                    width: parent.width; spacing: 8
                    Repeater {
                        model: [
                            { k: "syncHyprland",   l: "HYPRLAND" },
                            { k: "syncCursors",    l: "CURSORS / XWAYLAND" },
                            { k: "syncGtk",        l: "GTK 2/3/4 + DOTZ-GTK" },
                            { k: "syncQt",         l: "QT 5/6" },
                            { k: "syncKde",        l: "KDE / DOLPHIN" },
                            { k: "syncKvantum",    l: "KVANTUM SVG" },
                            { k: "syncTerminals",  l: "TERMINALS" },
                            { k: "syncShellTools", l: "STARSHIP / BAT / EZA / BTOP" },
                            { k: "syncEditors",    l: "NVIM / YAZI / LAZYGIT" },
                            { k: "syncElectron",   l: "ELECTRON / VESKTOP" },
                            { k: "syncBrowsers",   l: "BROWSERS (ZEN/FF)" },
                            { k: "syncZed",        l: "ZED EDITOR" },
                            { k: "syncFlatpak",    l: "FLATPAK (NATIVE)" }
                        ]
                        ManiaButton {
                            required property var modelData
                            text: (ThemeEngine[modelData.k] ? "✓ " : "✕ ") + modelData.l
                            popOut: false
                            accent: !!ThemeEngine[modelData.k]; quiet: !ThemeEngine[modelData.k]
                            fontSize: 9; barHeight: 24; minWidth: 92; slant: 5; shadowSize: 1
                            onClicked: { ThemeEngine.setProp(modelData.k, !ThemeEngine[modelData.k], false); tabRoot.host.flashSaved() }
                        }
                    }
                }
            }

            // 9) SYSTEM DOCTOR (collapsible!)
            SettingCard {
                id: doctorCard
                property bool open: false
                Item {
                    width: parent.width; height: 22
                    Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: (doctorCard.open ? "▾ " : "▸ ") + "SYSTEM DOCTOR"; color: Theme.cyan; font.family: Theme.displayFamily; font.pixelSize: 13 }
                    Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: doctorCard.open ? "HIDE" : "DIAGNOSTICS"; color: Theme.uiTextDim; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: doctorCard.open = !doctorCard.open }
                }
                Flow {
                    visible: doctorCard.open
                    width: parent.width; spacing: 8
                    Repeater {
                        model: {
                            const d = ThemeEngine.doctor || ({})
                            return [
                                { l: "gsettings",       ok: !!d.hasGsettings },
                                { l: "hyprctl",         ok: !!d.hasHyprctl },
                                { l: "xsettingsd",      ok: !!d.hasXsettingsd },
                                { l: "xsettingsd live", ok: !!d.xsettingsdRunning },
                                { l: "xrdb",            ok: !!d.hasXrdb },
                                { l: "kvantum",         ok: !!d.hasKvantum },
                                { l: "flatpak",         ok: !!d.hasFlatpak },
                                { l: "XCursor cfg",     ok: !!d.xcursorSynced },
                                { l: "GTK3/4 css",      ok: !!d.gtk3Synced && !!d.gtk4Synced },
                                { l: "dotz-gtk",        ok: !!d.gtkWrapper },
                                { l: "Qt6 palette",     ok: !!d.qt6Synced },
                                { l: "KDE colors",      ok: !!d.kdeSynced },
                                { l: "Kvantum cfg",     ok: !!d.kvantumSynced },
                                { l: "Kvantum SVG",     ok: !!d.kvantumSvg },
                                { l: "Colloid base",    ok: !!d.kvantumColloid },
                                { l: "Zsh theme",       ok: !!d.zshSynced },
                                { l: "Starship",        ok: !!d.starshipSynced },
                                { l: "eza YAML",        ok: !!d.ezaSynced },
                                { l: "bat tmTheme",     ok: !!d.batSynced },
                                { l: "Neovim",          ok: !!d.nvimSynced },
                                { l: "Yazi",            ok: !!d.yaziSynced },
                                { l: "lazygit",         ok: !!d.lazygitSynced },
                                { l: "Zsh wired",       ok: !!d.zshWired },
                                { l: "Alacritty wired", ok: !!d.alacrittyWired },
                                { l: "Foot wired",      ok: !!d.footWired },
                                { l: "btop wired",      ok: !!d.btopWired },
                                { l: "tmux wired",      ok: !!d.tmuxWired },
                                { l: "Rofi wired",      ok: !!d.rofiWired },
                                { l: "Browser CSS",     ok: !!d.userChromeWired },
                                { l: "Snapshot",        ok: !!d.hasSnapshot }
                            ]
                        }
                        Slant {
                            required property var modelData
                            width: docTxt.implicitWidth + 18; height: 22; slant: 5
                            fill: modelData.ok ? Qt.alpha(Theme.green, 0.25) : Qt.alpha(Theme.red, 0.22)
                            borderColor: modelData.ok ? Theme.green : Theme.red
                            borderWidth: 1.5; shadowVisible: false
                            Text {
                                id: docTxt; anchors.centerIn: parent
                                text: (modelData.ok ? "● " : "○ ") + modelData.l
                                color: modelData.ok ? (Theme.isDark ? Theme.green : Theme.uiText) : Theme.uiText
                                font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                            }
                        }
                    }
                }
            }
        }
    }
}
