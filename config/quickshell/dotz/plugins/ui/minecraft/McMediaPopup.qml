import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.core.kit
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
        color: Theme.scrim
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
            height: 268
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 98
            anchors.right: parent.right
            anchors.rightMargin: 24
            pad: 12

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
                        color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
                    }
                    McButton {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: "×"; minWidth: 24; barHeight: 22; fontSize: 11
                        onClicked: ShellState.closePanel()
                    }
                }

                Rectangle { width: parent.width; height: 2; color: Theme.gridLine }

                // Album art + track metadata
                Row {
                    width: parent.width; height: 68; spacing: 12
                    Rectangle {
                        width: 68; height: 68
                        color: Theme.surfaceDeep
                        Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: Theme.chromeInsetDark }
                        Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.chromeInsetDark }
                        Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: Theme.chromeInsetLight }
                        Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: Theme.chromeInsetLight }

                            Image {
                            visible: Media.artUrl.length > 0
                            anchors.fill: parent; anchors.margins: 3
                            source: Media.artUrl
                            sourceSize.width: 136; sourceSize.height: 136
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                        }
                        McPixelBlock {
                            visible: Media.artUrl.length === 0
                            anchors.centerIn: parent
                            kind: "disc"
                            size: 50
                            spinning: Media.playing
                        }
                    }

                    Column {
                        width: parent.width - 80
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: Media.hasPlayer ? (Media.title || "Unknown Track") : "No Active Player"
                            color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
                        }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: Media.hasPlayer ? (Media.artist || "Unknown Artist") : "Start Spotify, mpv, or browser media"
                            color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                        }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: Media.hasTimeline ? (Media.clockText(Media.position) + " / " + Media.clockText(Media.length)) : (Media.playing ? "Playing..." : "Paused")
                            color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                        }
                    }
                }

                // Compact live Minecraft-block CAVA strip
                McCavaBars {
                    width: parent.width
                    height: 34
                    barCount: 18
                    segments: 5
                    gap: 3
                    segGap: 2
                    animActive: win.visible
                }

                // Classic XP-style seek bar
                Rectangle {
                    width: parent.width; height: 10
                    color: Theme.track; border.color: Theme.outline; border.width: 2
                    Rectangle {
                        x: 2; y: 2; height: parent.height - 4
                        width: Math.max(0, (parent.width - 4) * (Media.hasTimeline ? Media.progress : 0))
                        color: Media.playing ? Theme.success : Theme.accent
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: Media.canSeek
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (m) => Media.seekFraction(m.x / Math.max(1, width))
                    }
                }

                // Controls row (+ Shuffle / Loop / Multi-Player Switcher!)
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 5
                    McButton { iconKind: "prev"; iconSize: 12; minWidth: 32; barHeight: 28; onClicked: Media.previous() }
                    McButton { iconKind: Media.playing ? "pause" : "play"; iconSize: 12; minWidth: 44; barHeight: 28; darkMode: true; onClicked: Media.toggle() }
                    McButton { iconKind: "next"; iconSize: 12; minWidth: 32; barHeight: 28; onClicked: Media.next() }
                    McButton { visible: Media.shuffleSupported; iconKind: "shuffle"; iconSize: 12; minWidth: 32; barHeight: 28; darkMode: Media.shuffle; onClicked: Media.toggleShuffle() }
                    McButton { visible: Media.loopSupported; iconKind: Media.loopState === 1 ? "loop_one" : "loop"; iconSize: 12; minWidth: 32; barHeight: 28; darkMode: Media.loopState !== 0; onClicked: Media.cycleLoop() }
                    McButton { visible: Media.playerCount > 1; iconKind: "swap"; iconSize: 11; text: String(Media.playerCount); minWidth: 36; barHeight: 28; fontSize: 9; onClicked: Media.nextPlayer() }
                    McButton { iconKind: "expand"; iconSize: 12; minWidth: 32; barHeight: 28; onClicked: ShellState.openDashboardTab("media") }
                }
            }
        }
    }
}
