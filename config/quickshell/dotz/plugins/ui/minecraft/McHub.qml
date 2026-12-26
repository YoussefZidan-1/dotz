import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.modules
import "components"

// Authentic Minecraft Classic Main Menu / Hub (replaces Sonic Mania Dashboard!).
// Hosts ALL dotz productivity views natively inside McPanel:
//   Home  |  Calendar  |  Notes  |  Pomodoro  |  Clocks  |  Sound Test (Media + CAVA)
PanelWindow {
    id: win
    screen: ShellState.overlayScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-mc-hub"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property int tabToken: 1
    readonly property string tab: ShellState.dashboardTab || "home"
    readonly property var bat: UPower.displayDevice
    readonly property bool hasBat: bat !== null && bat.isPresent && bat.percentage >= 0
    readonly property bool charging: hasBat && (bat.state === 1 || bat.state === 5)

    readonly property var tabs: [
        { id: "home",     label: "Home" },
        { id: "calendar", label: "Calendar" },
        { id: "notes",    label: "Notes" },
        { id: "pomodoro", label: "Pomodoro" },
        { id: "clock",    label: "Clocks" },
        { id: "media",    label: "Sound Test" }
    ]

    function selectTab(id) {
        if (ShellState.dashboardTab === id) return
        ShellState.dashboardTab = id
        win.tabToken++
    }

    Component.onCompleted: keyScope.forceActiveFocus()

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.54
        MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }
    }

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: {
            if (win.tab !== "home") win.selectTab("home")
            else ShellState.closePanel()
        }

        McPanel {
            id: hubPanel
            width: Math.min(parent.width - 48, 980)
            height: Math.min(parent.height - 122, 590)
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -24
            pad: 12

            MouseArea { anchors.fill: parent }

            Column {
                anchors.fill: parent
                spacing: 8

                // Top header + classic tab bar
                Item {
                    width: parent.width
                    height: 30

                    Text {
                        id: titleTxt
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "dotz Hub"
                        color: Theme.uiText
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 14
                        font.bold: true
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        Repeater {
                            model: win.tabs
                            McButton {
                                required property var modelData
                                text: modelData.label
                                minWidth: modelData.id === "media" ? 96 : 78
                                barHeight: 26
                                fontSize: 10
                                darkMode: win.tab === modelData.id
                                onClicked: win.selectTab(modelData.id)
                            }
                        }
                    }

                    McButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: "×"; minWidth: 26; barHeight: 26; fontSize: 12
                        onClicked: ShellState.closePanel()
                    }
                }

                Rectangle { width: parent.width; height: 2; color: Theme.gridLine }

                // Content host
                Item {
                    width: parent.width
                    height: parent.height - 48
                    clip: true

                    // 1) HOME — Authentic Minecraft Classic Dashboard Summary
                    Column {
                        visible: win.tab === "home"
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 14

                        // Obsidian hero banner with clock & date
                        Rectangle {
                            width: parent.width
                            height: 112
                            color: "#212121"
                            border.color: "#000000"
                            border.width: 2
                            Rectangle {
                                anchors.fill: parent; anchors.margins: 2
                                color: "transparent"; border.color: "#555555"; border.width: 2
                            }
                            Column {
                                anchors.centerIn: parent
                                spacing: 4
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Time.timeDisplay
                                    color: "#FFFF55"
                                    style: Text.Outline; styleColor: "#000000"
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 42
                                    font.bold: true
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Time.dateLong + "   •   UP " + SysStats.uptimeText
                                    color: "#80FF20"
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }
                        }

                        // System Vitality bars (XP / Health / Armor vibe!)
                        Row {
                            width: parent.width
                            spacing: 12
                            readonly property real cardW: (width - (win.hasBat ? 24 : 12)) / (win.hasBat ? 3 : 2)

                            // CPU
                            Rectangle {
                                width: parent.cardW; height: 84; color: Theme.surfaceDeep
                                Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: Theme.isDark ? "#0D0D0D" : "#373737" }
                                Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.isDark ? "#0D0D0D" : "#373737" }
                                Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: Theme.isDark ? "#525252" : "#FFFFFF" }
                                Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: Theme.isDark ? "#525252" : "#FFFFFF" }
                                Column {
                                    anchors.fill: parent; anchors.margins: 12; spacing: 8
                                    Text { text: "CPU  —  " + Math.round(SysStats.cpu * 100) + "%"; color: "#FFFFFF"; style: Text.Raised; styleColor: "#222222"; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                    Rectangle {
                                        width: parent.width; height: 14; color: "#222222"; border.color: "#000000"; border.width: 2
                                        Rectangle { x: 2; y: 2; height: parent.height - 4; width: Math.max(0, (parent.width - 4) * Math.max(0, Math.min(1, SysStats.cpu))); color: "#55FFFF" }
                                    }
                                    Text { text: "Processor load"; color: "#E0E0E0"; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                }
                            }

                            // RAM
                            Rectangle {
                                width: parent.cardW; height: 84; color: Theme.surfaceDeep
                                Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: Theme.isDark ? "#0D0D0D" : "#373737" }
                                Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.isDark ? "#0D0D0D" : "#373737" }
                                Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: Theme.isDark ? "#525252" : "#FFFFFF" }
                                Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: Theme.isDark ? "#525252" : "#FFFFFF" }
                                Column {
                                    anchors.fill: parent; anchors.margins: 12; spacing: 8
                                    Text { text: "RAM  —  " + Math.round(SysStats.mem * 100) + "%"; color: "#FFFFFF"; style: Text.Raised; styleColor: "#222222"; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                    Rectangle {
                                        width: parent.width; height: 14; color: "#222222"; border.color: "#000000"; border.width: 2
                                        Rectangle { x: 2; y: 2; height: parent.height - 4; width: Math.max(0, (parent.width - 4) * Math.max(0, Math.min(1, SysStats.mem))); color: "#80FF20" }
                                    }
                                    Text { text: SysStats.memText; color: "#E0E0E0"; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                }
                            }

                            // Battery
                            Rectangle {
                                visible: win.hasBat
                                width: visible ? parent.cardW : 0; height: 84; color: Theme.surfaceDeep
                                Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: Theme.isDark ? "#0D0D0D" : "#373737" }
                                Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.isDark ? "#0D0D0D" : "#373737" }
                                Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: Theme.isDark ? "#525252" : "#FFFFFF" }
                                Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: Theme.isDark ? "#525252" : "#FFFFFF" }
                                Column {
                                    anchors.fill: parent; anchors.margins: 12; spacing: 8
                                    Text { text: "PWR  —  " + Math.round(win.bat.percentage * 100) + "%"; color: "#FFFFFF"; style: Text.Raised; styleColor: "#222222"; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                    Rectangle {
                                        width: parent.width; height: 14; color: "#222222"; border.color: "#000000"; border.width: 2
                                        Rectangle { x: 2; y: 2; height: parent.height - 4; width: Math.max(0, (parent.width - 4) * Math.max(0, Math.min(1, win.bat.percentage))); color: win.charging ? "#55FFFF" : (win.bat.percentage > 0.25 ? "#FFFF55" : "#FF5555") }
                                    }
                                    Text { text: win.charging ? "Charging" : "Discharging"; color: "#E0E0E0"; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                                }
                            }
                        }

                        // Quick launchers grid (2 rows of authentic beveled McButtons!)
                        Grid {
                            width: parent.width
                            columns: 4
                            spacing: 10
                            readonly property real btnW: (width - 30) / 4

                            McButton { width: parent.btnW; barHeight: 42; fontSize: 12; text: "Calendar"; onClicked: win.selectTab("calendar") }
                            McButton { width: parent.btnW; barHeight: 42; fontSize: 12; text: "Notes"; onClicked: win.selectTab("notes") }
                            McButton { width: parent.btnW; barHeight: 42; fontSize: 12; text: "Pomodoro"; onClicked: win.selectTab("pomodoro") }
                            McButton { width: parent.btnW; barHeight: 42; fontSize: 12; text: "Sound Test"; onClicked: win.selectTab("media") }

                            McButton { width: parent.btnW; barHeight: 42; fontSize: 12; text: "Apps"; onClicked: ShellState.toggleLauncherMode("") }
                            McButton { width: parent.btnW; barHeight: 42; fontSize: 12; text: "Clipboard"; onClicked: ShellState.toggleLauncherMode("clip ") }
                            McButton { width: parent.btnW; barHeight: 42; fontSize: 12; text: "Calculator"; onClicked: ShellState.toggleLauncherMode("=") }
                            McButton { width: parent.btnW; barHeight: 42; fontSize: 12; text: "Clocks"; onClicked: win.selectTab("clock") }
                        }

                        // Bottom system row
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 10
                            McButton { minWidth: 144; barHeight: 36; text: "Wallpapers"; onClicked: { ShellState.closePanel(); ShellState.toggleWallpaperPicker() } }
                            McButton { minWidth: 144; barHeight: 36; text: "Themes"; onClicked: { ShellState.closePanel(); ShellState.toggleThemePicker() } }
                            McButton { minWidth: 144; barHeight: 36; text: "Task Manager"; onClicked: { ShellState.closePanel(); ShellState.toggleTaskManager() } }
                            McButton { minWidth: 144; barHeight: 36; darkMode: true; text: "Settings"; onClicked: ShellState.openSettings("appearance") }
                            McButton { minWidth: 132; barHeight: 36; darkMode: true; text: "Power"; onClicked: ShellState.openPanel("power") }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Esc returns Home / closes Hub  •  SUPER+V Clipboard  •  SUPER+= Calculator"
                            color: Theme.uiTextSub
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }

                    // 2) CALENDAR
                    Loader {
                        anchors.fill: parent
                        active: win.tab === "calendar"
                        sourceComponent: CalendarView {
                            framePadding: 14
                            token: win.tabToken
                            dir: 1
                            active: true
                        }
                    }

                    // 3) NOTES
                    Loader {
                        anchors.fill: parent
                        active: win.tab === "notes"
                        sourceComponent: NotesView {
                            framePadding: 14
                            token: win.tabToken
                            dir: 1
                            active: true
                        }
                    }

                    // 4) POMODORO
                    Loader {
                        anchors.fill: parent
                        active: win.tab === "pomodoro"
                        sourceComponent: PomodoroView {
                            framePadding: 14
                            token: win.tabToken
                            dir: 1
                            active: true
                        }
                    }

                    // 5) CLOCKS
                    Loader {
                        anchors.fill: parent
                        active: win.tab === "clock"
                        sourceComponent: ClockView {
                            framePadding: 14
                            token: win.tabToken
                            dir: 1
                            active: true
                        }
                    }

                    // 6) SOUND TEST (MEDIA + REAL CAVA)
                    Loader {
                        anchors.fill: parent
                        active: win.tab === "media"
                        sourceComponent: MediaView {
                            framePadding: 14
                            token: win.tabToken
                            dir: 1
                            active: true
                        }
                    }
                }
            }
        }
    }
}
