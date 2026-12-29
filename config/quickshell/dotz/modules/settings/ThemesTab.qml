import QtQuick
import qs.theme
import qs.core.kit
import qs.services
import "../../utils/settingsRegistry.js" as SettingsRegistry

// Look & Themes: unified color palette gallery (All/Dark/Light/Custom),
// OS Sync quick toggle pill, and inline Create Theme from Wallpaper generator!
Item {
    id: tabRoot
    required property var host
    width: parent ? parent.width : 600
    implicitHeight: innerSlide.height
    height: implicitHeight

    property string extractKind: Theme.isDark ? "dark" : "light"
    property string extractScheme: "tonal"
    property string extractName: "Wallpaper Adaptive"
    property bool showCustomNote: false
    property bool editorOpen: false

    readonly property var schemes: SettingsRegistry.paletteSchemes()
    readonly property int customCount: tabRoot.host.themeCatalog.filter(t => t.source === "user" || t.source === "user-legacy" || String(t.path || "").indexOf("/.config/dotz/themes/") >= 0).length
    readonly property var displayedThemes: {
        const filt = tabRoot.host.themeFilter
        if (filt === "custom") {
            return tabRoot.host.filteredThemes.filter(t => t.source === "user" || t.source === "user-legacy" || String(t.path || "").indexOf("/.config/dotz/themes/") >= 0)
        }
        return tabRoot.host.filteredThemes
    }

    function fileUrl(p) {
        if (!p) return ""
        return "file://" + String(p).split("/").map(seg => encodeURIComponent(seg)).join("/")
    }

    ManiaSlideItem {
        id: innerSlide
        visible: true
        width: tabRoot.width
        height: thCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: thCol
            width: parent.width
            spacing: 14

            PageHeader {
                title: "Look & Themes"
                subtitle: "Pure color swaps — instant live reload, zero restart."
                statusText: ThemeEngine.enabled ? "OS SYNC: ON" : "DOTZ ONLY"
                statusColor: ThemeEngine.enabled ? Theme.green : Theme.cyan
                ManiaButton {
                    text: tabRoot.editorOpen ? "Close Editor" : "+ Theme Editor"
                    iconKind: "gear"
                    accent: tabRoot.editorOpen
                    quiet: !tabRoot.editorOpen
                    popOut: false; fontSize: 11; barHeight: 26; minWidth: 114; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
                    onClicked: tabRoot.editorOpen = !tabRoot.editorOpen
                }
                ManiaButton {
                    text: "Random"
                    iconKind: "star"
                    accent: true
                    popOut: false; fontSize: 11; barHeight: 26; minWidth: 88; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
                    onClicked: tabRoot.host.applyRandomTheme()
                }
            }

            // Lazy-loaded Live Theme Editor (0 RAM while closed!)
            Loader {
                width: parent.width
                active: tabRoot.editorOpen
                sourceComponent: Component {
                    ThemeEditorCard {
                        host: tabRoot.host
                    }
                }
            }

            // Filter bar + OS Sync quick toggle
            Flow {
                width: parent.width
                spacing: 8
                Repeater {
                    model: [
                        { id: "all",    lbl: "All (" + tabRoot.host.themeCatalog.length + ")" },
                        { id: "dark",   lbl: "Dark (" + tabRoot.host.darkCount + ")" },
                        { id: "light",  lbl: "Light (" + tabRoot.host.lightCount + ")" },
                        { id: "custom", lbl: "Custom (" + tabRoot.customCount + ")" }
                    ]
                    ManiaButton {
                        required property var modelData
                        text: modelData.lbl
                        popOut: false
                        accent: tabRoot.host.themeFilter === modelData.id
                        quiet: tabRoot.host.themeFilter !== modelData.id
                        fontSize: 10; barHeight: 24; minWidth: 78; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
                        onClicked: tabRoot.host.themeFilter = modelData.id
                    }
                }
                ManiaButton {
                    text: ThemeEngine.enabled ? "Syncing to OS Apps →" : "Sync to Other Apps?"
                    popOut: false
                    quiet: !ThemeEngine.enabled
                    accent: false
                    fontSize: 10; barHeight: 24; minWidth: 144; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
                    onClicked: tabRoot.host.switchSection("system_apps")
                }
            }

            // Gallery Card
            SettingCard {
                visible: tabRoot.displayedThemes.length === 0
                rowId: "theme_gallery"
                highlighted: tabRoot.host.highlightRowId === "theme_gallery"
                Text {
                    width: parent.width; wrapMode: Text.Wrap
                    text: tabRoot.host.themeFilter === "custom"
                        ? "No custom themes yet — generate one from your wallpaper right below!"
                        : ("No themes match \"" + tabRoot.host.searchQuery + "\".")
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 12
                }
            }

            Grid {
                visible: tabRoot.displayedThemes.length > 0
                width: parent.width
                columns: tabRoot.host.themeCols
                columnSpacing: 12
                rowSpacing: 12

                Repeater {
                    model: tabRoot.displayedThemes
                    Rectangle {
                        id: tCard
                        required property var modelData
                        readonly property bool isActive: tabRoot.host.activeThemeId === modelData.id
                        width: Math.floor((thCol.width - (tabRoot.host.themeCols - 1) * 12) / tabRoot.host.themeCols)
                        height: 118
                        radius: Theme.chromeIsSlanted ? 0 : 8
                        color: Theme.surfaceDark
                        border.color: isActive ? Theme.gold : (tM.containsMouse ? Theme.cyan : Theme.ink)
                        border.width: isActive ? 3 : 2
                        scale: tCard.isActive ? 1.01 : (tM.containsMouse ? 1.02 : 1.0)
                        Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.5; damping: 0.34 } }

                        Rectangle {
                            id: previewBox
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 4
                            height: 66
                            radius: Theme.chromeIsSlanted ? 0 : 5
                            color: tCard.modelData.c
                            border.color: Theme.ink
                            border.width: 1
                            clip: true

                            Rectangle {
                                x: 8; y: 6
                                width: parent.width - 16; height: 12
                                color: tCard.modelData.s
                                Rectangle { x: 4; y: 3; width: 16; height: 6; color: tCard.modelData.b }
                                Rectangle { x: 24; y: 3; width: 12; height: 6; color: tCard.modelData.g }
                                Rectangle { anchors.right: parent.right; anchors.rightMargin: 4; y: 3; width: 14; height: 6; color: tCard.modelData.y }
                            }
                            Rectangle {
                                x: 8; y: 24
                                width: Math.floor(parent.width * 0.56); height: 34
                                color: tCard.modelData.s
                                Rectangle { x: 6; y: 7; width: parent.width - 18; height: 5; color: tCard.modelData.t }
                                Rectangle { x: 6; y: 16; width: Math.floor((parent.width - 18) * 0.72); height: 4; color: tCard.modelData.y }
                                Rectangle { x: 6; y: 24; width: Math.floor((parent.width - 18) * 0.5); height: 4; color: tCard.modelData.a }
                            }
                            Column {
                                anchors.right: parent.right; anchors.rightMargin: 8; y: 24; spacing: 3
                                Row {
                                    spacing: 3
                                    Rectangle { width: 14; height: 15; color: tCard.modelData.b }
                                    Rectangle { width: 14; height: 15; color: tCard.modelData.g }
                                    Rectangle { width: 14; height: 15; color: tCard.modelData.a }
                                }
                                Row {
                                    spacing: 3
                                    Rectangle { width: 22; height: 15; color: tCard.modelData.y }
                                    Rectangle { width: 23; height: 15; color: tCard.modelData.t }
                                }
                            }
                            Rectangle {
                                visible: tCard.isActive
                                anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4
                                width: actLbl.implicitWidth + 10; height: 16
                                color: Theme.gold; border.color: Theme.ink; border.width: 1
                                Text { id: actLbl; anchors.centerIn: parent; text: "ACTIVE"; color: Theme.ink; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                            }
                        }

                        Column {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            anchors.leftMargin: 10; anchors.rightMargin: 10; anchors.bottomMargin: 8
                            spacing: 1
                            Row {
                                width: parent.width
                                Text {
                                    width: parent.width - 44; text: tCard.modelData.name; elide: Text.ElideRight
                                    color: tCard.isActive ? Theme.gold : Theme.uiText
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                                    textFormat: Text.PlainText
                                }
                                Text {
                                    width: 44; horizontalAlignment: Text.AlignRight
                                    text: String(tCard.modelData.kind || "").toUpperCase()
                                    color: tCard.modelData.kind === "light" ? Theme.gold : Theme.cyan
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                }
                            }
                            Text {
                                width: parent.width; elide: Text.ElideRight; text: tCard.modelData.desc || ""
                                color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                textFormat: Text.PlainText
                            }
                        }

                        MouseArea {
                            id: tM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: tabRoot.host.applyTheme(tCard.modelData.id)
                        }
                    }
                }
            }

            // Create Theme from Wallpaper card (moved here so users actually discover it!)
            SettingCard {
                title: "CREATE THEME FROM WALLPAPER"
                subtitle: "Builds a balanced color palette directly from your active wallpaper."
                titleColor: Theme.cyan
                rowId: "wallpaper_extract"
                highlighted: tabRoot.host.highlightRowId === "wallpaper_extract"

                Flow {
                    id: exFlow
                    width: parent.width
                    spacing: 14
                    readonly property bool stackEx: width < 520

                    Rectangle {
                        width: exFlow.stackEx ? Math.min(220, exFlow.width) : 112
                        height: exFlow.stackEx ? Math.round(Math.min(220, exFlow.width) * 9 / 16) : 64
                        radius: Theme.chromeIsSlanted ? 0 : 6
                        color: Theme.surfaceDeep
                        border.color: Theme.gridLine; border.width: 1.5
                        clip: true
                        Image {
                            anchors.fill: parent
                            source: tabRoot.fileUrl(Depth.wallpaperPath)
                            sourceSize.width: 240; sourceSize.height: 135
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true; cache: false
                        }
                        Text {
                            visible: !Depth.wallpaperPath
                            anchors.centerIn: parent
                            text: "No Wallpaper"
                            color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                        }
                    }

                    Column {
                        width: exFlow.stackEx ? exFlow.width : Math.max(120, exFlow.width - 126)
                        spacing: 8

                        Flow {
                            width: parent.width
                            spacing: 6
                            ManiaButton {
                                text: "Dark"
                                popOut: false; accent: tabRoot.extractKind === "dark"; quiet: tabRoot.extractKind !== "dark"
                                fontSize: 10; barHeight: 22; hPadding: 10; minWidth: 56; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                                onClicked: tabRoot.extractKind = "dark"
                            }
                            ManiaButton {
                                text: "Light"
                                popOut: false; accent: tabRoot.extractKind === "light"; quiet: tabRoot.extractKind !== "light"
                                fontSize: 10; barHeight: 22; hPadding: 10; minWidth: 56; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                                onClicked: tabRoot.extractKind = "light"
                            }
                            Rectangle {
                                width: Math.min(220, Math.max(120, parent.width - 134))
                                height: 24
                                radius: Theme.chromeIsSlanted ? 0 : 4
                                color: Theme.surfaceDeep
                                border.color: exNameIn.activeFocus ? Theme.gold : Theme.gridLine; border.width: 1.5
                                TextInput {
                                    id: exNameIn
                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                    verticalAlignment: Text.AlignVCenter; clip: true
                                    color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                    text: tabRoot.extractName
                                    onTextChanged: tabRoot.extractName = text
                                }
                            }
                        }

                        Flow {
                            width: parent.width
                            spacing: 6
                            Repeater {
                                model: tabRoot.schemes
                                ManiaButton {
                                    required property var modelData
                                    text: modelData.label
                                    popOut: false
                                    accent: tabRoot.extractScheme === modelData.id
                                    quiet: tabRoot.extractScheme !== modelData.id
                                    fontSize: 10; barHeight: 22; hPadding: 10; minWidth: 68; slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                                    onClicked: tabRoot.extractScheme = modelData.id
                                }
                            }
                        }

                        Flow {
                            width: parent.width
                            spacing: 10
                            ManiaButton {
                                text: ThemeEngine.extracting ? "Generating..." : "Generate Theme"
                                accent: true; popOut: false; enabled: !ThemeEngine.extracting && !!Depth.wallpaperPath
                                fontSize: 11; barHeight: 26; hPadding: 12; minWidth: 124; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
                                onClicked: {
                                    ThemeEngine.extractFromWallpaper(Depth.wallpaperPath, tabRoot.extractKind, tabRoot.extractName.trim() || "Wallpaper Adaptive", tabRoot.extractScheme)
                                    tabRoot.host.flashSaved()
                                }
                            }
                            Text {
                                width: Math.min(parent.width, Math.max(160, parent.width - 150))
                                wrapMode: Text.Wrap
                                text: {
                                    for (let i = 0; i < tabRoot.schemes.length; i++)
                                        if (tabRoot.schemes[i].id === tabRoot.extractScheme) return tabRoot.schemes[i].desc
                                    return ""
                                }
                                color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                            }
                        }
                    }
                }
            }

            // Collapsed custom theme guide
            SettingCard {
                title: "How to add a custom JSON theme"
                titleColor: Theme.uiTextSub
                collapsible: true
                expanded: tabRoot.showCustomNote
                Text {
                    width: parent.width; wrapMode: Text.Wrap
                    text: "Copy any pure v2 palette file from colors/ into ~/.config/dotz/colors/<name>.json (legacy ~/.config/dotz/themes/ also works). It appears automatically under Custom above and hot-reloads without restarting."
                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                }
            }
        }
    }
}
