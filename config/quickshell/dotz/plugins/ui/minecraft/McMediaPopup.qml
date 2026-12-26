import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components
import "components"

// Authentic Minecraft Jukebox / Now Playing popup opened by the dock's `media` widget!
PanelWindow {
    id: win
    screen: ShellState.overlayScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-mc-media"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    Component.onCompleted: keyScope.forceActiveFocus()

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.44
        MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }
    }

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: ShellState.closePanel()

        McPanel {
            width: 396
            height: 226
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 98
            anchors.right: parent.right
            anchors.rightMargin: 24
            pad: 12
            faceColor: PluginManager.skinColor("panelFace", "#C6C6C6")
            lightBevel: PluginManager.skinColor("lightBevel", "#FFFFFF")
            darkBevel: PluginManager.skinColor("darkBevel", "#555555")
            outlineColor: PluginManager.skinColor("outline", "#1E1E1E")

            MouseArea { anchors.fill: parent }

            Column {
                anchors.fill: parent
                spacing: 10

                // Header
                Item {
                    width: parent.width; height: 22
                    Text {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        text: Media.hasPlayer ? ("Jukebox — " + (Media.source || "Playing")) : "Jukebox — Idle"
                        color: "#3F3F3F"; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                    }
                    McButton {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: "×"; minWidth: 24; barHeight: 22; fontSize: 11
                        onClicked: ShellState.closePanel()
                    }
                }

                Rectangle { width: parent.width; height: 2; color: "#555555" }

                // Album art + track metadata
                Row {
                    width: parent.width; height: 68; spacing: 12
                    Rectangle {
                        width: 68; height: 68
                        color: "#8B8B8B"
                        Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: "#373737" }
                        Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: "#373737" }
                        Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: "#FFFFFF" }
                        Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: "#FFFFFF" }

                        Image {
                            visible: Media.artUrl.length > 0
                            anchors.fill: parent; anchors.margins: 3
                            source: Media.artUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                        EqBars {
                            visible: Media.artUrl.length === 0
                            anchors.centerIn: parent
                            width: implicitWidth; height: 26
                            playing: Media.playing
                            bars: 5; barWidth: 5; gap: 3
                            color: "#80FF20"; idleColor: "#373737"
                        }
                    }

                    Column {
                        width: parent.width - 80
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: Media.hasPlayer ? (Media.title || "Unknown Track") : "No Active Player"
                            color: "#1E1E1E"; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
                        }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: Media.hasPlayer ? (Media.artist || "Unknown Artist") : "Start Spotify, mpv, or browser media"
                            color: "#4A4A4A"; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                        }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: Media.hasTimeline ? (Media.clockText(Media.position) + " / " + Media.clockText(Media.length)) : (Media.playing ? "Playing..." : "Paused")
                            color: "#3C8527"; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                        }
                    }
                }

                // Classic XP-style seek bar
                Rectangle {
                    width: parent.width; height: 10
                    color: "#222222"; border.color: "#000000"; border.width: 2
                    Rectangle {
                        x: 2; y: 2; height: parent.height - 4
                        width: Math.max(0, (parent.width - 4) * (Media.hasTimeline ? Media.progress : 0))
                        color: Media.playing ? "#80FF20" : "#6B74B8"
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: Media.canSeek
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (m) => Media.seekFraction(m.x / Math.max(1, width))
                    }
                }

                // Controls row
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    McButton { text: "⏮"; minWidth: 46; barHeight: 30; fontSize: 12; onClicked: Media.previous() }
                    McButton { text: Media.playing ? "⏸ Pause" : "▶ Play"; minWidth: 112; barHeight: 30; fontSize: 11; darkMode: true; onClicked: Media.toggle() }
                    McButton { text: "⏭"; minWidth: 46; barHeight: 30; fontSize: 12; onClicked: Media.next() }
                    McButton { text: "Sound Test"; minWidth: 106; barHeight: 30; fontSize: 10; onClicked: ShellState.openDashboardTab("media") }
                }
            }
        }
    }
}
