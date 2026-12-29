import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.core.surfaces
import "components"

// Minecraft Classic Main Menu / Hub.
// Hosts shared skin-neutral dotz productivity views natively inside McPanel
// with ZERO cross-plugin dependencies!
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

    readonly property var splashes: [
        "100% Wayland!",
        "Zero Java GC!",
        "Hyprland Edition!",
        "Made with QML!",
        "Pixel-perfect!",
        "Also try Mania!",
        "Press Ctrl+K!",
        "Craft your desk!"
    ]
    readonly property string splashText: splashes[Math.abs(new Date().getDate() + new Date().getHours()) % splashes.length]

    function selectTab(id) {
        if (ShellState.dashboardTab === id) return
        ShellState.dashboardTab = id
        win.tabToken++
    }

    Component.onCompleted: keyScope.forceActiveFocus()

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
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

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 7
                        McPixelBlock { kind: "grass"; size: 18; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            id: titleTxt
                            anchors.verticalCenter: parent.verticalCenter
                            text: "dotz Craft"
                            color: Theme.uiText
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 13
                            font.bold: true
                        }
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

                        // Hero banner with clock & date (theme-reactive!)
                        Rectangle {
                            width: parent.width
                            height: 112
                            color: Theme.bgAlt
                            border.color: Theme.borderStrong
                            border.width: 2
                            Rectangle {
                                anchors.fill: parent; anchors.margins: 2
                                color: "transparent"; border.color: Theme.bevelDark; border.width: 2
                            }
                            Column {
                                anchors.centerIn: parent
                                spacing: 4
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Time.timeDisplay
                                    color: Theme.secondary
                                    style: Text.Outline; styleColor: Theme.shadow
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 42
                                    font.bold: true
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Time.dateLong + "   •   UP " + SysStats.uptimeText
                                    color: Theme.success
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            // Iconic tilted bobbing yellow Minecraft splash text!
                            Text {
                                id: splashLbl
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.rightMargin: 28
                                anchors.bottomMargin: 18
                                text: win.splashText
                                color: Theme.secondary
                                style: Text.Outline
                                styleColor: Theme.borderStrong
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 13
                                font.bold: true
                                rotation: -12
                                transformOrigin: Item.Center
                                property real pulse: 1.0
                                scale: pulse
                                SequentialAnimation on pulse {
                                    running: win.tab === "home" && !Config.reducedMotion
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 0.96; to: 1.08; duration: 750; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: 1.08; to: 0.96; duration: 750; easing.type: Easing.InOutSine }
                                    onRunningChanged: if (!running) splashLbl.pulse = 1.0
                                }
                            }
                        }

                        // System Vitality bars (theme-reactive bevels!)
                        Row {
                            width: parent.width
                            spacing: 12
                            readonly property real cardW: (width - (win.hasBat ? 24 : 12)) / (win.hasBat ? 3 : 2)

                            // CPU
                            Rectangle {
                                width: parent.cardW; height: 84; color: Theme.surfaceDeep
                                Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: Theme.insetLight }
                                Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.insetLight }
                                Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: Theme.insetDark }
                                Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: Theme.insetDark }
                                Column {
                                    anchors.fill: parent; anchors.margins: 12; spacing: 8
                                    Text { text: "CPU  —  " + Math.round(SysStats.cpu * 100) + "%"; color: Theme.white; style: Text.Outline; styleColor: Theme.borderStrong; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                    Rectangle {
                                        width: parent.width; height: 14; color: Theme.bgAlt; border.color: Theme.borderStrong; border.width: 2
                                        Rectangle { x: 2; y: 2; height: parent.height - 4; width: Math.max(0, (parent.width - 4) * Math.max(0, Math.min(1, SysStats.cpu))); color: Theme.info }
                                    }
                                    Text { text: "Processor load"; color: Qt.alpha(Theme.white, 0.85); font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                }
                            }

                            // RAM
                            Rectangle {
                                width: parent.cardW; height: 84; color: Theme.surfaceDeep
                                Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: Theme.insetLight }
                                Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.insetLight }
                                Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: Theme.insetDark }
                                Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: Theme.insetDark }
                                Column {
                                    anchors.fill: parent; anchors.margins: 12; spacing: 8
                                    Text { text: "RAM  —  " + Math.round(SysStats.mem * 100) + "%"; color: Theme.white; style: Text.Outline; styleColor: Theme.borderStrong; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                    Rectangle {
                                        width: parent.width; height: 14; color: Theme.bgAlt; border.color: Theme.borderStrong; border.width: 2
                                        Rectangle { x: 2; y: 2; height: parent.height - 4; width: Math.max(0, (parent.width - 4) * Math.max(0, Math.min(1, SysStats.mem))); color: Theme.success }
                                    }
                                    Text { text: SysStats.memText; color: Qt.alpha(Theme.white, 0.85); font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                }
                            }

                            // Battery
                            Rectangle {
                                visible: win.hasBat
                                width: visible ? parent.cardW : 0; height: 84; color: Theme.surfaceDeep
                                Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: Theme.insetLight }
                                Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.insetLight }
                                Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: Theme.insetDark }
                                Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: Theme.insetDark }
                                Column {
                                    anchors.fill: parent; anchors.margins: 12; spacing: 8
                                    Text { text: "PWR  —  " + Math.round(win.bat.percentage * 100) + "%"; color: Theme.white; style: Text.Outline; styleColor: Theme.borderStrong; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                                    Rectangle {
                                        width: parent.width; height: 14; color: Theme.bgAlt; border.color: Theme.borderStrong; border.width: 2
                                        Rectangle { x: 2; y: 2; height: parent.height - 4; width: Math.max(0, (parent.width - 4) * Math.max(0, Math.min(1, win.bat.percentage))); color: win.charging ? Theme.info : (win.bat.percentage > 0.25 ? Theme.secondary : Theme.danger) }
                                    }
                                    Text { text: win.charging ? "Charging" : "Discharging"; color: Qt.alpha(Theme.white, 0.85); font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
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

                    // 2) CALENDAR (skin-neutral core/surfaces)
                    Loader {
                        anchors.fill: parent
                        anchors.margins: 8
                        active: win.tab === "calendar"
                        sourceComponent: CalendarView {}
                    }

                    // 3) NOTES (skin-neutral core/surfaces)
                    Loader {
                        anchors.fill: parent
                        anchors.margins: 8
                        active: win.tab === "notes"
                        sourceComponent: NotesView {}
                    }

                    // 4) POMODORO (skin-neutral core/surfaces)
                    Loader {
                        anchors.fill: parent
                        anchors.margins: 8
                        active: win.tab === "pomodoro"
                        sourceComponent: PomodoroView {}
                    }

                    // 5) CLOCKS (skin-neutral core/surfaces)
                    Loader {
                        anchors.fill: parent
                        anchors.margins: 8
                        active: win.tab === "clock"
                        sourceComponent: ClockView {}
                    }

                    // 6) MEDIA (skin-neutral core/surfaces)
                    Loader {
                        anchors.fill: parent
                        anchors.margins: 8
                        active: win.tab === "media"
                        sourceComponent: MediaView {}
                    }
                }
            }
        }
    }
}
