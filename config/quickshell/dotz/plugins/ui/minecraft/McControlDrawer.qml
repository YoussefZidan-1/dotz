import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import "components"

// Authentic Minecraft Bedrock Settings / Control Center Drawer (from ref/IMG_4007.PNG.webp!).
// Opens cleanly above the bottom hotbar with McPanel, McToggle, McSlider, and McButton.
PanelWindow {
    id: win
    screen: ShellState.overlayScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-minecraft-options"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    signal closeRequested()

    Component.onCompleted: {
        Network.activePanel = true
        Network.refreshAll()
        keyScope.forceActiveFocus()
    }
    Component.onDestruction: Network.activePanel = false

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.52
        MouseArea { anchors.fill: parent; onClicked: win.closeRequested() }
    }

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: win.closeRequested()

        McPanel {
            width: 520
            height: 410
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 98
            anchors.horizontalCenter: parent.horizontalCenter
            pad: 12

            MouseArea { anchors.fill: parent }

            Column {
                anchors.fill: parent
                spacing: 10

                // Classic title bar with × button
                Item {
                    width: parent.width; height: 24
                    Text {
                        anchors.centerIn: parent
                        text: "Options — " + Theme.name
                        color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
                    }
                    McButton {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: "×"; minWidth: 26; barHeight: 22; fontSize: 12
                        onClicked: win.closeRequested()
                    }
                }

                // Divider line
                Rectangle { width: parent.width; height: 2; color: Theme.gridLine }

                // Two-column Bedrock Settings body (matching ref/IMG_4007.PNG.webp!)
                Row {
                    width: parent.width; height: parent.height - 86; spacing: 12

                    // Left quick navigation buttons
                    Column {
                        width: 170; spacing: 5
                        McButton { width: parent.width; barHeight: 26; fontSize: 10; text: "Main Menu / Hub"; onClicked: { win.closeRequested(); ShellState.togglePanel("dashboard") } }
                        McButton { width: parent.width; barHeight: 26; fontSize: 10; text: "Apps Launcher"; onClicked: { win.closeRequested(); ShellState.toggleLauncherMode("") } }
                        McButton { width: parent.width; barHeight: 26; fontSize: 10; text: "Clipboard History"; onClicked: { win.closeRequested(); ShellState.toggleLauncherMode("clip ") } }
                        McButton { width: parent.width; barHeight: 26; fontSize: 10; text: "Calculator"; onClicked: { win.closeRequested(); ShellState.toggleLauncherMode("=") } }
                        McButton { width: parent.width; barHeight: 26; fontSize: 10; text: "Wallpapers"; onClicked: { win.closeRequested(); ShellState.toggleWallpaperPicker() } }
                        McButton { width: parent.width; barHeight: 26; fontSize: 10; text: "Color Themes"; onClicked: { win.closeRequested(); ShellState.toggleThemePicker() } }
                        McButton { width: parent.width; barHeight: 26; fontSize: 10; text: "Task Manager"; onClicked: { win.closeRequested(); ShellState.toggleTaskManager() } }
                        McButton { width: parent.width; barHeight: 26; fontSize: 10; text: "Full Settings"; onClicked: { win.closeRequested(); ShellState.openSettings("plugins") } }
                        Item { width: 1; height: 2 }
                        McButton { width: parent.width; barHeight: 26; fontSize: 10; darkMode: true; text: "Back to Mania"; onClicked: { win.closeRequested(); PluginManager.setUiPlugin("mania") } }
                    }

                    Rectangle { width: 2; height: parent.height; color: Theme.gridLine }

                    // Right authentic toggles & sliders
                    Column {
                        width: parent.width - 194; spacing: 9

                        Text { text: "Volume: " + Math.round(Audio.volume * 100) + "%"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                        McSlider { width: parent.width; value: Audio.volume; onMoved: (v) => Audio.setVolume(v) }

                        Text { visible: Brightness.available; text: "Brightness: " + Math.round(Brightness.percent * 100) + "%"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                        McSlider { visible: Brightness.available; width: parent.width; value: Brightness.percent; onMoved: (v) => Brightness.setPercent(Math.max(0.05, v)) }

                        Rectangle { width: parent.width; height: 2; color: Theme.gridLine }

                        Item {
                            width: parent.width; height: 26
                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Wi-Fi (" + (Network.connectedSsid || "Off") + ")"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            McToggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: Network.wifiEnabled; onToggled: Network.toggleWifi() }
                        }
                        Item {
                            width: parent.width; height: 26
                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Bluetooth"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            McToggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: Network.btEnabled; onToggled: Network.toggleBt() }
                        }
                        Item {
                            width: parent.width; height: 26
                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Night Light"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            McToggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: Network.nightLightOn; onToggled: Network.toggleNightLight() }
                        }
                        Item {
                            width: parent.width; height: 26
                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Do Not Disturb"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            McToggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: Notifs.dnd; onToggled: Notifs.toggleDnd() }
                        }
                    }
                }

                // Bottom Java-style Done button!
                McButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    minWidth: 220; barHeight: 30; darkMode: true
                    text: "Done"
                    onClicked: win.closeRequested()
                }
            }
        }
    }
}
