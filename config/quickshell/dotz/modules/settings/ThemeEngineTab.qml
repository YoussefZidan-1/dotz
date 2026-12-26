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

            // 3) CURSORS, ICONS & GTK THEME (Wayland + XWayland + GTK + Qt + Electron + Flatpak!)
            SettingCard {
                Text {
                    text: "CURSORS, ICONS & GTK THEME"
                    color: Theme.cyan
                    font.family: Theme.displayFamily
                    font.pixelSize: 13
                }
                Text {
                    width: parent.width
                    text: "Cursor Theme (syncs HyprCursor, XCursor, GTK2/3/4, Qt5/6, default/index.theme, .Xresources, xsettingsd & Flatpak)"
                    wrapMode: Text.Wrap
                    color: Theme.textSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                }
                Flow {
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: ThemeEngine.cursors
                        ManiaButton {
                            required property string modelData
                            text: modelData
                            accent: ThemeEngine.cursorTheme === modelData
                            quiet: ThemeEngine.cursorTheme !== modelData
                            fontSize: 10; barHeight: 22; popRoom: 5; minWidth: 72; slant: 5; shadowSize: 1
                            onClicked: { ThemeEngine.setProp("cursorTheme", modelData); tabRoot.host.flashSaved() }
                        }
                    }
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
                Text { text: "Icon Theme"; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                Flow {
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: ThemeEngine.icons
                        ManiaButton {
                            required property string modelData
                            text: modelData
                            accent: ThemeEngine.iconTheme === modelData
                            quiet: ThemeEngine.iconTheme !== modelData
                            fontSize: 10; barHeight: 22; popRoom: 5; minWidth: 68; slant: 5; shadowSize: 1
                            onClicked: { ThemeEngine.setProp("iconTheme", modelData); tabRoot.host.flashSaved() }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                Text { text: "GTK Theme"; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                Flow {
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: ThemeEngine.gtkThemes
                        ManiaButton {
                            required property string modelData
                            text: modelData
                            accent: ThemeEngine.gtkTheme === modelData
                            quiet: ThemeEngine.gtkTheme !== modelData
                            fontSize: 10; barHeight: 22; popRoom: 5; minWidth: 68; slant: 5; shadowSize: 1
                            onClicked: { ThemeEngine.setProp("gtkTheme", modelData); tabRoot.host.flashSaved() }
                        }
                    }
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
                        spacing: 8
                        TogglePill { checked: ThemeEngine.blurEnabled; onToggled: ThemeEngine.setProp("blurEnabled", !ThemeEngine.blurEnabled) }
                        TogglePill { checked: ThemeEngine.shadowEnabled; onToggled: ThemeEngine.setProp("shadowEnabled", !ThemeEngine.shadowEnabled) }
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
                            { k: "syncShellTools", l: "BTOP / STARSHIP" },
                            { k: "syncFlatpak",    l: "FLATPAK" }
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
                                { l: "xsettingsd",  ok: !!d.hasXsettingsd },
                                { l: "xrdb",        ok: !!d.hasXrdb },
                                { l: "kvantum",     ok: !!d.hasKvantum },
                                { l: "flatpak",     ok: !!d.hasFlatpak },
                                { l: "XCursor cfg", ok: !!d.xcursorSynced },
                                { l: "GTK3 css",    ok: !!d.gtk3Synced },
                                { l: "GTK4 css",    ok: !!d.gtk4Synced },
                                { l: "Qt6 palette", ok: !!d.qt6Synced },
                                { l: "Kvantum cfg", ok: !!d.kvantumSynced }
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
