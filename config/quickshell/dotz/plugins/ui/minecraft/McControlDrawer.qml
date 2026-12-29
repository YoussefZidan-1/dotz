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

    property int hotbarHeight: 98
    signal closeRequested()
    property string optTab: "general" // "general" | "audio" | "capture"

    Component.onCompleted: {
        Network.activePanel = true
        Network.refreshAll()
        keyScope.forceActiveFocus()
    }
    Component.onDestruction: Network.activePanel = false

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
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
            anchors.bottomMargin: win.hotbarHeight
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
                        McButton { width: parent.width; barHeight: 26; fontSize: 10; darkMode: true; text: "Switch Skin"; onClicked: { win.closeRequested(); ShellState.openSettings("desktop_bar") } }
                    }

                    Rectangle { width: 2; height: parent.height; color: Theme.gridLine }

                    // Right authentic tabbed options: General | Audio | Capture
                    Column {
                        width: parent.width - 194; height: parent.height; spacing: 8

                        Row {
                            width: parent.width; spacing: 4
                            McButton { width: (parent.width - 8) / 3; barHeight: 22; fontSize: 10; darkMode: win.optTab === "general"; text: "General"; onClicked: win.optTab = "general" }
                            McButton { width: (parent.width - 8) / 3; barHeight: 22; fontSize: 10; darkMode: win.optTab === "audio"; text: "Audio"; onClicked: win.optTab = "audio" }
                            McButton { width: (parent.width - 8) / 3; barHeight: 22; fontSize: 10; darkMode: win.optTab === "capture"; text: Screenshot.recording ? "● Rec" : "Capture"; onClicked: win.optTab = "capture" }
                        }

                        // GENERAL tab
                        Column {
                            visible: win.optTab === "general"
                            width: parent.width; spacing: 8

                            Text { text: "Volume: " + Math.round(Audio.volume * 100) + "%"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            McSlider { width: parent.width; value: Math.min(1.0, Audio.volume / Audio.maxVolume); onMoved: (v) => Audio.setVolume(v * Audio.maxVolume) }

                            Text { visible: Brightness.available; text: "Brightness: " + Math.round(Brightness.percent * 100) + "%"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            McSlider { visible: Brightness.available; width: parent.width; value: Brightness.percent; onMoved: (v) => Brightness.setPercent(Math.max(0.05, v)) }

                            Rectangle { width: parent.width; height: 2; color: Theme.gridLine }

                            Item {
                                width: parent.width; height: 24
                                Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Wi-Fi (" + (Network.connectedSsid || "Off") + ")"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                McToggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: Network.wifiEnabled; onToggled: Network.toggleWifi() }
                            }
                            Item {
                                width: parent.width; height: 24
                                Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Bluetooth"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                McToggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: Network.btEnabled; onToggled: Network.toggleBt() }
                            }
                            Item {
                                width: parent.width; height: 24
                                Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Night Light"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                McToggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: Network.nightLightOn; onToggled: Network.toggleNightLight() }
                            }
                            Item {
                                width: parent.width; height: 24
                                Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Do Not Disturb"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                McToggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: Notifs.dnd; onToggled: Notifs.toggleDnd() }
                            }
                        }

                        // AUDIO tab (150% Boost + Mic + Sinks/Sources + Per-App Mixer!)
                        Flickable {
                            visible: win.optTab === "audio"
                            width: parent.width; height: parent.height - 30
                            contentHeight: mcAudCol.implicitHeight + 10
                            clip: true
                            Column {
                                id: mcAudCol; width: parent.width; spacing: 7
                                Item {
                                    width: parent.width; height: 24
                                    Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "150% Boost"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                    McToggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: Audio.boostEnabled; onToggled: Audio.setBoostEnabled(!Audio.boostEnabled) }
                                }
                                Text { visible: Audio.micAvailable; text: "Mic: " + (Audio.micMuted ? "Muted" : Math.round(Audio.micVolume * 100) + "%"); color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                McSlider { visible: Audio.micAvailable; width: parent.width; value: Audio.micMuted ? 0 : Audio.micVolume; onMoved: (v) => Audio.setMicVolume(v) }
                                McButton { visible: Audio.micAvailable; width: parent.width; barHeight: 22; fontSize: 10; darkMode: Audio.micMuted; text: Audio.micMuted ? "Unmute Mic" : "Mute Mic"; onClicked: Audio.toggleMicMute() }
                                Text { visible: Audio.sinks.length > 0; text: "Outputs:"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                                Repeater {
                                    model: Audio.sinks
                                    McButton {
                                        required property var modelData
                                        width: parent.width; barHeight: 22; fontSize: 9; darkMode: Audio.sink === modelData
                                        text: Audio.nodeLabel(modelData)
                                        onClicked: Audio.setDefaultSink(modelData)
                                    }
                                }
                                Text { visible: Audio.sources.length > 0; text: "Inputs (Mic):"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                                Repeater {
                                    model: Audio.sources
                                    McButton {
                                        required property var modelData
                                        width: parent.width; barHeight: 22; fontSize: 9; darkMode: Audio.source === modelData
                                        text: Audio.nodeLabel(modelData)
                                        onClicked: Audio.setDefaultSource(modelData)
                                    }
                                }
                                Text { visible: Audio.appStreams.length > 0; text: "App Mixer:"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                                Repeater {
                                    model: Audio.appStreams
                                    Column {
                                        id: mcAppRow
                                        required property var modelData
                                        readonly property bool appMuted: !!(mcAppRow.modelData && mcAppRow.modelData.audio && mcAppRow.modelData.audio.muted)
                                        width: parent.width; spacing: 3
                                        Item {
                                            width: parent.width; height: 18
                                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: Audio.nodeLabel(mcAppRow.modelData); color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                                            McButton { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; minWidth: 44; barHeight: 16; fontSize: 8; darkMode: mcAppRow.appMuted; text: mcAppRow.appMuted ? "Unm" : "Mute"; onClicked: Audio.toggleAppMute(mcAppRow.modelData) }
                                        }
                                        McSlider { width: parent.width; value: (mcAppRow.modelData && mcAppRow.modelData.audio && !mcAppRow.appMuted) ? Math.min(1.0, mcAppRow.modelData.audio.volume / Audio.maxVolume) : 0; onMoved: (v) => Audio.setAppVolume(mcAppRow.modelData, v * Audio.maxVolume) }
                                    }
                                }
                            }
                        }

                        // CAPTURE tab (Screenshot Region/Screen/Window/Timer + 60fps Recorder!)
                        Column {
                            visible: win.optTab === "capture"
                            width: parent.width; spacing: 7
                            Text { text: "Screenshots (PNG):"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                            McButton { width: parent.width; barHeight: 26; fontSize: 10; text: "Capture Region"; onClicked: { win.closeRequested(); Screenshot.captureDelayed("region", 250) } }
                            McButton { width: parent.width; barHeight: 26; fontSize: 10; text: "Capture Full Screen"; onClicked: { win.closeRequested(); Screenshot.captureDelayed("screen", 250) } }
                            McButton { width: parent.width; barHeight: 26; fontSize: 10; text: "Capture Active Window"; onClicked: { win.closeRequested(); Screenshot.captureDelayed("window", 250) } }
                            McButton { width: parent.width; barHeight: 26; fontSize: 10; text: Screenshot.countdownSeconds > 0 ? ("Cancel Timer (" + Screenshot.countdownSeconds + "s)") : "3s Timer Shot"; onClicked: { if (Screenshot.countdownSeconds > 0) Screenshot.cancelTimer(); else { win.closeRequested(); Screenshot.captureWithTimer("screen", 3) } } }
                            Rectangle { width: parent.width; height: 2; color: Theme.gridLine }
                            Row {
                                width: parent.width; spacing: 4
                                McButton { width: (parent.width - 4) / 2; barHeight: 22; fontSize: 9; darkMode: Screenshot.captureBackend === "screen"; text: "Fast (Screen)"; onClicked: Screenshot.setCaptureBackend("screen") }
                                McButton { width: (parent.width - 4) / 2; barHeight: 22; fontSize: 9; darkMode: Screenshot.captureBackend === "portal"; text: "Hide HUD (Portal)"; onClicked: Screenshot.setCaptureBackend("portal") }
                            }
                            Row {
                                visible: Screenshot.recording
                                width: parent.width; spacing: 4
                                McButton { width: (parent.width - 4) / 2; barHeight: 28; fontSize: 10; darkMode: Screenshot.recordingPaused; text: Screenshot.recordingPaused ? "▶ Resume" : "‖ Pause"; onClicked: Screenshot.togglePauseRecording() }
                                McButton { width: (parent.width - 4) / 2; barHeight: 28; fontSize: 10; darkMode: true; text: "■ Stop " + Screenshot.recordingTimeText; onClicked: Screenshot.toggleRecording() }
                            }
                            McButton { visible: !Screenshot.recording; width: parent.width; barHeight: 28; fontSize: 10; darkMode: true; text: "● Record Screen (" + Screenshot.captureFps + " fps)"; onClicked: { win.closeRequested(); Screenshot.toggleRecording() } }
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
