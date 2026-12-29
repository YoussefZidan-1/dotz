import QtQuick
import qs.theme
import qs.services
import qs.core.kit
import "components"

// Full-size Minecraft Jukebox view matching McMediaPopup!
// Zero rounded corners, zero Canvas FBOs, zero hardcoded hexes.
Item {
    id: root

    Column {
        anchors.fill: parent
        spacing: 10

        // Top Jukebox chamber: large disc / album art + metadata
        Rectangle {
            width: parent.width
            height: 176
            color: Theme.bgAlt
            border.color: Theme.borderStrong
            border.width: 2

            Rectangle {
                anchors.fill: parent; anchors.margins: 2
                color: "transparent"; border.color: Theme.bevelDark; border.width: 2
            }

            Row {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 22

                // Recessed Jukebox slot with album art OR spinning pixel disc
                Rectangle {
                    width: 140
                    height: 140
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.track
                    border.color: Theme.borderStrong
                    border.width: 2

                    Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: Theme.chromeInsetDark }
                    Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.chromeInsetDark }
                    Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: Theme.chromeInsetLight }
                    Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: Theme.chromeInsetLight }

                    Image {
                        id: artImg
                        visible: Media.artUrl.length > 0 && status === Image.Ready
                        anchors.fill: parent; anchors.margins: 4
                        source: Media.artUrl
                        sourceSize.width: 256
                        sourceSize.height: 256
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                    }

                    McPixelBlock {
                        visible: !artImg.visible
                        anchors.centerIn: parent
                        kind: "disc"
                        size: 110
                        spinning: Media.playing
                    }
                }

                // Track info + live EQ bars
                Column {
                    width: Math.max(120, parent.width - 196)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Rectangle {
                        width: srcLbl.implicitWidth + 14
                        height: 20
                        color: Media.playing ? Theme.success : Theme.track
                        border.color: Theme.borderStrong
                        border.width: 2
                        Text {
                            id: srcLbl
                            anchors.centerIn: parent
                            text: Media.hasPlayer ? ("JUKEBOX  •  " + String(Media.source || "ACTIVE").toUpperCase()) : "JUKEBOX  •  IDLE"
                            color: Media.playing ? Theme.onSuccess : Theme.white
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 9
                            font.bold: true
                            textFormat: Text.PlainText
                        }
                    }

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: Media.hasPlayer ? (Media.title || "Unknown Track") : "Insert Music Disc"
                        color: Theme.white
                        style: Text.Outline
                        styleColor: Theme.borderStrong
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 22
                        font.bold: true
                        textFormat: Text.PlainText
                    }

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: Media.hasPlayer ? (Media.artist || "Unknown Artist") : "Start Spotify, mpv, or browser media"
                        color: Qt.alpha(Theme.white, 0.8)
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 13
                        textFormat: Text.PlainText
                    }

                    Row {
                        spacing: 12
                        DotzEqBars {
                            width: implicitWidth
                            height: 22
                            playing: Media.playing
                            bars: 8
                            barWidth: 5
                            gap: 3
                            color: Theme.success
                            idleColor: Theme.track
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Media.hasTimeline ? (Media.clockText(Media.position) + "  /  " + Media.clockText(Media.length)) : (Media.playing ? "Playing..." : "Paused")
                            color: Theme.secondary
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 12
                            font.bold: true
                            textFormat: Text.PlainText
                        }
                    }
                }
            }
        }

        // Live segmented Minecraft-block CAVA FFT spectrum visualizer!
        McCavaBars {
            width: parent.width
            height: 76
            barCount: 28
            segments: 8
            gap: 4
            segGap: 2
            animActive: root.visible
        }

        // Wide classic emerald XP seek bar
        Rectangle {
            width: parent.width
            height: 16
            color: Theme.bgAlt
            border.color: Theme.borderStrong
            border.width: 2

            Rectangle {
                x: 2; y: 2
                height: parent.height - 4
                width: Math.max(0, (parent.width - 4) * (Media.hasTimeline ? Media.progress : 0))
                color: Media.playing ? Theme.success : Theme.accent
                Rectangle {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    height: 2; color: Qt.lighter(parent.color, 1.35)
                }
            }
            Row {
                anchors.fill: parent; anchors.margins: 2
                Repeater {
                    model: 17
                    Item {
                        width: parent.width / 17; height: parent.height
                        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Qt.rgba(0, 0, 0, 0.35) }
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                enabled: Media.canSeek
                cursorShape: Qt.PointingHandCursor
                onClicked: (m) => Media.seekFraction(m.x / Math.max(1, width))
            }
        }

        // Transport controls panel
        Rectangle {
            width: parent.width
            height: 68
            color: Theme.surfaceDeep
            border.color: Theme.borderStrong
            border.width: 2
            Rectangle { x: 2; y: 2; width: parent.width - 4; height: 2; color: Theme.insetLight }
            Rectangle { x: 2; y: 2; width: 2; height: parent.height - 4; color: Theme.insetLight }
            Rectangle { x: 2; y: parent.height - 4; width: parent.width - 4; height: 2; color: Theme.insetDark }
            Rectangle { x: parent.width - 4; y: 2; width: 2; height: parent.height - 4; color: Theme.insetDark }

            Row {
                anchors.centerIn: parent
                spacing: 8

                McButton { visible: Media.shuffleSupported; iconKind: "shuffle"; iconSize: 15; minWidth: 48; barHeight: 38; darkMode: Media.shuffle; onClicked: Media.toggleShuffle() }
                McButton { iconKind: "prev"; iconSize: 16; minWidth: 52; barHeight: 38; onClicked: Media.previous() }
                McButton { iconKind: Media.playing ? "pause" : "play"; iconSize: 16; text: Media.playing ? "Pause" : "Play"; minWidth: 116; barHeight: 42; fontSize: 13; darkMode: true; onClicked: Media.toggle() }
                McButton { iconKind: "next"; iconSize: 16; minWidth: 52; barHeight: 38; onClicked: Media.next() }
                McButton { visible: Media.loopSupported; iconKind: Media.loopState === 1 ? "loop_one" : "loop"; iconSize: 15; minWidth: 48; barHeight: 38; darkMode: Media.loopState !== 0; onClicked: Media.cycleLoop() }
                McButton { visible: Media.playerCount > 1; iconKind: "swap"; iconSize: 14; text: String(Media.playerCount); minWidth: 52; barHeight: 38; fontSize: 11; onClicked: Media.nextPlayer() }
            }
        }

        // Bottom volume bar
        Rectangle {
            width: parent.width
            height: 54
            color: Theme.surfaceDeep
            border.color: Theme.borderStrong
            border.width: 2

            Row {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 14

                McButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Audio.muted ? "Muted" : "Volume"
                    minWidth: 82
                    barHeight: 28
                    fontSize: 11
                    darkMode: Audio.muted
                    onClicked: Audio.toggleMute()
                }
                McSlider {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(120, parent.width - 166)
                    value: Math.min(1.0, Audio.volume / Audio.maxVolume)
                    onMoved: (v) => Audio.setVolume(v * Audio.maxVolume)
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 52
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(Audio.shown * 100) + "%"
                    color: Theme.white
                    style: Text.Outline
                    styleColor: Theme.borderStrong
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 13
                    font.bold: true
                }
            }
        }
    }
}
