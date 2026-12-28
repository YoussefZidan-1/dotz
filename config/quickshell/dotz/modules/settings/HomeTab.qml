import QtQuick
import qs.theme
import qs.components
import qs.services

// Friendly first-impression Overview page ("Your Desktop Right Now").
// Zero hardcoding — every tile, switch, and action binds directly to live singletons!
Item {
    id: tabRoot
    required property var host
    width: parent ? parent.width : 600
    implicitHeight: innerSlide.height
    height: implicitHeight

    function fileUrl(p) {
        if (!p) return ""
        return "file://" + String(p).split("/").map(seg => encodeURIComponent(seg)).join("/")
    }

    ManiaSlideItem {
        id: innerSlide
        visible: true
        width: tabRoot.width
        height: homeCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: homeCol
            width: parent.width
            spacing: 14

            PageHeader {
                title: "Home"
                subtitle: "Your desktop at a glance — click any preview card or switch below."
            }

            // 1) Hero 3-tile visual snapshot
            SettingCard {
                title: "YOUR DESKTOP RIGHT NOW"
                titleColor: Theme.gold
                rowId: "home_hero"
                highlighted: tabRoot.host.highlightRowId === "home_hero"

                Grid {
                    width: parent.width
                    columns: width >= 540 ? 3 : 1
                    columnSpacing: 10
                    rowSpacing: 10
                    readonly property real tileW: Math.floor((width - (columns - 1) * columnSpacing) / columns)

                    // Active Shell Skin
                    Rectangle {
                        width: parent.tileW
                        height: 92
                        radius: Theme.chromeIsSlanted ? 0 : 6
                        color: Theme.surfaceDeep
                        border.color: skinM.containsMouse ? Theme.gold : Theme.gridLine
                        border.width: 1.5
                        Column {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 6
                            Text { text: "SHELL SKIN"; color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: String((PluginManager.activeUi && PluginManager.activeUi.name) || PluginManager.activeUiId)
                                color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 14; font.bold: true
                            }
                            Text {
                                text: "Bar edge: " + String(PluginManager.activeBarPosition || "top").toUpperCase()
                                color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                            }
                        }
                        MouseArea {
                            id: skinM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: tabRoot.host.switchSection("desktop_bar")
                        }
                    }

                    // Active Color Theme
                    Rectangle {
                        width: parent.tileW
                        height: 92
                        radius: Theme.chromeIsSlanted ? 0 : 6
                        color: Theme.surfaceDeep
                        border.color: thM.containsMouse ? Theme.gold : Theme.gridLine
                        border.width: 1.5
                        Column {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 6
                            Row {
                                width: parent.width; spacing: 6
                                Text { text: "THEME"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                Text { text: Theme.isDark ? "DARK" : "LIGHT"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                            }
                            Text {
                                width: parent.width; elide: Text.ElideRight
                                text: Theme.name
                                color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 14; font.bold: true
                            }
                            Row {
                                spacing: 4
                                Rectangle { width: 18; height: 12; color: Theme.canvas; border.color: Theme.ink; border.width: 1 }
                                Rectangle { width: 18; height: 12; color: Theme.blue; border.color: Theme.ink; border.width: 1 }
                                Rectangle { width: 18; height: 12; color: Theme.gold; border.color: Theme.ink; border.width: 1 }
                                Rectangle { width: 18; height: 12; color: Theme.cyan; border.color: Theme.ink; border.width: 1 }
                                Rectangle { width: 18; height: 12; color: Theme.green; border.color: Theme.ink; border.width: 1 }
                            }
                        }
                        MouseArea {
                            id: thM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: tabRoot.host.switchSection("themes")
                        }
                    }

                    // Active Wallpaper
                    Rectangle {
                        width: parent.tileW
                        height: 92
                        radius: Theme.chromeIsSlanted ? 0 : 6
                        color: Theme.surfaceDeep
                        border.color: wpM.containsMouse ? Theme.gold : Theme.gridLine
                        border.width: 1.5
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: tabRoot.fileUrl(Depth.wallpaperPath)
                            sourceSize.width: 320
                            sourceSize.height: 180
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            opacity: 0.48
                        }
                        Column {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 6
                            Text { text: "WALLPAPER"; color: Theme.green; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                            Text {
                                width: parent.width; elide: Text.ElideRight
                                text: Depth.wallpaperPath ? Depth.wallpaperPath.split("/").pop() : "None set"
                                color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
                                style: Text.Outline; styleColor: Theme.ink
                            }
                            Text {
                                text: "Depth: " + (Depth.enabled ? "ON" : "OFF")
                                color: Depth.enabled ? Theme.gold : Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                                style: Text.Outline; styleColor: Theme.ink
                            }
                        }
                        MouseArea {
                            id: wpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: tabRoot.host.switchSection("wallpaper")
                        }
                    }
                }
            }

            // 2) 2x3 Quick Switches
            SettingCard {
                title: "QUICK SWITCHES"
                titleColor: Theme.cyan

                Grid {
                    width: parent.width
                    columns: width >= 600 ? 3 : (width >= 360 ? 2 : 1)
                    columnSpacing: 10
                    rowSpacing: 10
                    readonly property real swW: Math.floor((width - (columns - 1) * columnSpacing) / columns)

                    Repeater {
                        model: [
                            { label: "Do Not Disturb", act: "dnd" },
                            { label: "Auto-Hide Bar", act: "autohide" },
                            { label: "Sync Theme to OS", act: "sync" },
                            { label: "Depth Wallpaper", act: "depth" },
                            { label: "Reduce Motion", act: "motion" },
                            { label: "24-Hour Clock", act: "clock24" }
                        ]
                        Rectangle {
                            id: swTile
                            required property var modelData
                            readonly property bool isOn: {
                                const a = modelData.act
                                if (a === "dnd") return Notifs.dnd
                                if (a === "autohide") return !!Config.get("bar.autoHide", false)
                                if (a === "sync") return ThemeEngine.enabled
                                if (a === "depth") return Depth.enabled
                                if (a === "motion") return Config.reducedMotion
                                if (a === "clock24") return Time.use24h
                                return false
                            }
                            readonly property string subText: {
                                const a = modelData.act
                                if (a === "dnd") return isOn ? "Muted" : "Allow alerts"
                                if (a === "autohide") return isOn ? "Hides when idle" : "Always visible"
                                if (a === "sync") return isOn ? "All apps synced" : "dotz only"
                                if (a === "depth") return isOn ? "3-layer active" : "Standard flat"
                                if (a === "motion") return isOn ? "Calm static UI" : "Full springs"
                                if (a === "clock24") return isOn ? "00:00 – 23:59" : "12h AM / PM"
                                return ""
                            }
                            width: parent.swW
                            height: 58
                            radius: Theme.chromeIsSlanted ? 0 : 6
                            color: swTile.isOn ? Qt.alpha(Theme.blue, 0.36) : Theme.surfaceDeep
                            border.color: swM.containsMouse ? Theme.gold : (swTile.isOn ? Theme.cyan : Theme.gridLine)
                            border.width: swTile.isOn ? 2 : 1.5
                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 8
                                Column {
                                    width: parent.width - 36
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Text { width: parent.width; elide: Text.ElideRight; text: swTile.modelData.label; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                    Text { width: parent.width; elide: Text.ElideRight; text: swTile.subText; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: swTile.isOn ? "ON" : "OFF"
                                    color: swTile.isOn ? Theme.gold : Theme.uiTextDim
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                                }
                            }
                            MouseArea {
                                id: swM
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const a = swTile.modelData.act
                                    if (a === "dnd") Notifs.toggleDnd()
                                    else if (a === "autohide") {
                                        const next = !Config.get("bar.autoHide", false)
                                        Config.setValue("bar.autoHide", next)
                                        PluginManager.setSetting(PluginManager.activeUiId, "autoHide", next)
                                    }
                                    else if (a === "sync") { ThemeEngine.setProp("enabled", !ThemeEngine.enabled); ThemeEngine.applyNow(false) }
                                    else if (a === "depth") Depth.toggle()
                                    else if (a === "motion") Config.setValue("motion.reduced", !Config.reducedMotion)
                                    else if (a === "clock24") Time.toggle24h()
                                    tabRoot.host.flashSaved()
                                }
                            }
                        }
                    }
                }
            }

            // 3) Popular Actions
            SettingCard {
                title: "POPULAR ACTIONS"
                titleColor: Theme.green

                Flow {
                    width: parent.width
                    spacing: 10
                    ManiaButton {
                        text: "Edit Desktop Widgets"
                        accent: true; popOut: false; fontSize: 11; barHeight: 28; minWidth: 164; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
                        onClicked: {
                            if (!Depth.enabled) Depth.toggle()
                            ShellState.settingsOpen = false
                            Depth.enterEditMode()
                        }
                    }
                    ManiaButton {
                        text: "Pick Wallpaper"
                        quiet: true; popOut: false; fontSize: 11; barHeight: 28; minWidth: 132; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
                        onClicked: { ShellState.settingsOpen = false; ShellState.toggleWallpaperPicker() }
                    }
                    ManiaButton {
                        text: "Task Manager"
                        quiet: true; popOut: false; fontSize: 11; barHeight: 28; minWidth: 124; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
                        onClicked: TaskMgr.toggleWindow()
                    }
                    ManiaButton {
                        text: "Keyboard Shortcuts"
                        quiet: true; popOut: false; fontSize: 11; barHeight: 28; minWidth: 156; slant: Theme.chromeIsSlanted ? 5 : 0; shadowSize: 1
                        onClicked: tabRoot.host.switchSection("shortcuts")
                    }
                }
            }

            // 4) Friendly New-Here Tip Strip
            SettingCard {
                title: "NEW TO DOTZ?"
                titleColor: Theme.uiTextSub

                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: "Press Ctrl+F anywhere in Settings to jump directly to any option. In Spotlight, type :emoji, kao, clip, fav, =math, or >cmd. Triple-click any desktop widget to customize it live."
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                }
            }
        }
    }
}
