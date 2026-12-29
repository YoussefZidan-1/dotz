import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.theme
import qs.core.kit
import "components"
import qs.services

// Embedded Sonic Mania "SOUND TEST" Media View living right inside the unified
// Dashboard carousel! Slides seamlessly with every other tab and drives REAL
// /usr/bin/cava FFT bars while active.
Item {
    id: root

    property real framePadding: 26
    property int token: 0
    property int dir: 1
    property bool active: false

    readonly property real leftW: Math.round(width * 0.37)
    readonly property bool compact: height < 520
    readonly property real vizTotalH: compact ? 130 : 152

    // Left: Starry SpaceViewport holding big crisp album art
    ManiaSlideItem {
        x: -root.framePadding + 3
        y: 0
        width: root.leftW + root.framePadding
        height: root.height - root.vizTotalH - 14
        token: root.token
        dir: root.dir
        active: root.active
        delay: 0
        duration: 240
        distance: 84

        SpaceViewport {
            anchors.fill: parent
            cut: 68
            padding: 18

            Item {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: -6
                width: Math.min(parent.width - 8, parent.height - 12, 240)
                height: width

                // Hard crimson shadow behind cover art
                Rectangle {
                    x: 8; y: 8
                    width: parent.width
                    height: parent.height
                    color: Media.playing ? Theme.crimson : Theme.blue
                }

                Rectangle {
                    width: parent.width
                    height: parent.height
                    color: Theme.ink
                    border.color: Theme.ink
                    border.width: 4
                    clip: true

                    Image {
                        id: artImg
                        anchors.fill: parent
                        anchors.margins: 4
                        source: Media.artUrl
                        sourceSize.width: 480
                        sourceSize.height: 480
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        visible: status === Image.Ready && Media.artUrl.length > 0
                    }

                    Column {
                        anchors.centerIn: parent
                        visible: !artImg.visible
                        spacing: 10

                        PixelIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            kind: Media.hasPlayer ? "note" : "ring"
                            size: 76
                            color: Theme.gold
                            accentColor: Theme.goldDeep

                            SequentialAnimation on scale {
                                loops: Animation.Infinite
                                running: !artImg.visible && Media.playing && root.active && !Config.reducedMotion
                                NumberAnimation { to: 1.09; duration: 460; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 0.94; duration: 460; easing.type: Easing.InOutSine }
                            }
                        }

                        CutoutText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Media.hasPlayer ? "NO ART" : "NO SIGNAL"
                            color: Theme.white
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 2
                            shadowX: 1.5
                            shadowY: 2
                            shadowSteps: 1
                            font.family: Theme.logoFamily
                            font.pixelSize: 15
                        }
                    }
                }

                Slant {
                    x: -10; y: -14
                    width: stateLbl.implicitWidth + 28
                    height: 24
                    slant: 7
                    fill: Media.playing ? Theme.green : (Media.hasPlayer ? Theme.blue : Theme.red)
                    borderColor: Theme.ink
                    borderWidth: 2
                    shadowVisible: false

                    CutoutText {
                        id: stateLbl
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -2
                        text: Media.playing ? "PLAYING" : (Media.hasPlayer ? "PAUSED" : "IDLE")
                        color: Theme.white
                        outlineColor: Theme.ink
                        shadowColor: Theme.ink
                        outlineWidth: 1.6
                        shadowX: 1
                        shadowY: 1
                        shadowSteps: 1
                        font.family: Theme.logoFamily
                        font.pixelSize: 12
                    }
                }
            }
        }
    }

    // Right: Each element slides in independently at its own speed!
    Column {
        x: root.leftW + 26
        y: 4
        width: root.width - x
        height: root.height - root.vizTotalH - 18
        spacing: root.compact ? 10 : 14

        // 1) Track Title + Author
        ManiaSlideItem {
            width: parent.width
            height: titleCol.implicitHeight
            token: root.token
            dir: root.dir
            active: root.active
            delay: 25
            duration: 240
            distance: 92

            Column {
                id: titleCol
                width: parent.width
                spacing: 5

                Row {
                    width: parent.width
                    spacing: 10

                    CutoutText {
                        width: Math.max(100, parent.width - srcPill.width - 12)
                        text: Media.hasPlayer ? (Media.title.length > 0 ? Media.title : "UNKNOWN TRACK") : "PRESS PLAY TO BEGIN"
                        uppercase: true
                        elide: Text.ElideRight
                        color: Theme.gold
                        bottomColor: Theme.goldDeep
                        outlineColor: Theme.ink
                        shadowColor: Theme.ink
                        outlineWidth: 3.0
                        shadowX: 2.5
                        shadowY: 3.5
                        shadowSteps: 2
                        font.family: Theme.displayFamily
                        font.pixelSize: 28
                        font.letterSpacing: 1.2
                    }

                    Slant {
                        id: srcPill
                        width: srcLbl.implicitWidth + 28
                        height: 24
                        slant: 7
                        fill: Theme.ink
                        shadowVisible: true
                        shadowColor: Media.playing ? Theme.green : Theme.blue
                        shadowX: 3
                        shadowY: 3
                        anchors.verticalCenter: parent.verticalCenter

                        CutoutText {
                            id: srcLbl
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -2
                            text: Media.hasPlayer ? (Media.source.length > 0 ? Media.source : "PLAYER") : "OFFLINE"
                            uppercase: true
                            color: Media.playing ? Theme.green : Theme.gold
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 1.6
                            shadowX: 1
                            shadowY: 1
                            shadowSteps: 1
                            font.family: Theme.logoFamily
                            font.pixelSize: 11
                        }
                    }
                }

                CutoutText {
                    width: parent.width
                    text: Media.hasPlayer
                        ? (Media.artist.length > 0 ? Media.artist : "UNKNOWN ARTIST") + (Media.album.length > 0 ? "  •  " + Media.album : "")
                        : "OPEN SPOTIFY, SIMPMUSIC, FIREFOX OR MPV"
                    uppercase: true
                    elide: Text.ElideRight
                    color: Theme.white
                    outlineColor: Theme.ink
                    shadowColor: Theme.ink
                    outlineWidth: 2.2
                    shadowX: 1.5
                    shadowY: 2
                    shadowSteps: 1
                    font.family: Theme.bodyFamily
                    font.pixelSize: 15
                }
            }
        }

        // 2) Interactive seek bar card
        ManiaSlideItem {
            width: parent.width
            height: 60
            token: root.token
            dir: root.dir
            active: root.active
            delay: 65
            duration: 280
            distance: 108

            Card {
                anchors.fill: parent
                slant: 16
                padding: 15
                shadowVisible: true
                shadowColor: Theme.crimson
                shadowX: 5
                shadowY: 5

                Column {
                    anchors.fill: parent
                    spacing: 5

                    Item {
                        id: seekBar
                        visible: Media.hasTimeline
                        width: parent.width
                        height: 16

                        Slant {
                            anchors.fill: parent
                            slant: 7
                            fill: Theme.track
                            borderColor: Theme.white
                            borderWidth: 2
                            shadowVisible: false
                        }

                        Shape {
                            id: seekFill
                            anchors.fill: parent
                            readonly property real innerW: Math.max(0, (seekBar.width - 14) * Media.progress)
                            visible: Media.progress > 0.005
                            ShapePath {
                                fillColor: Theme.gold
                                strokeWidth: 0
                                startX: 9; startY: 3
                                PathLine { x: 9 + seekFill.innerW; y: 3 }
                                PathLine { x: 3 + seekFill.innerW; y: seekBar.height - 3 }
                                PathLine { x: 3; y: seekBar.height - 3 }
                                PathLine { x: 9; y: 3 }
                            }
                        }

                        // Crisp gold slanted seeker handle
                        Slant {
                            visible: Media.hasTimeline
                            x: Math.max(0, Math.min(seekBar.width - 14, Media.progress * (seekBar.width - 14)))
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14
                            height: 22
                            slant: 5
                            fill: Theme.gold
                            borderColor: Theme.ink
                            borderWidth: 2
                            shadowVisible: false
                            scale: seekMouse.containsMouse || seekMouse.pressed ? 1.2 : 1.0
                            Behavior on scale { SpringAnimation { spring: 6; damping: 0.35 } }
                        }

                        MouseArea {
                            id: seekMouse
                            anchors.fill: parent
                            anchors.topMargin: -8
                            anchors.bottomMargin: -8
                            hoverEnabled: true
                            preventStealing: true
                            enabled: Media.hasTimeline
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onPressed: (m) => {
                                Media.previewSeek(Math.max(0, Math.min(1, m.x / Math.max(1, seekBar.width))))
                            }
                            onPositionChanged: (m) => {
                                if (pressed) Media.previewSeek(Math.max(0, Math.min(1, m.x / Math.max(1, seekBar.width))))
                            }
                            onReleased: (m) => {
                                Media.seekFraction(Math.max(0, Math.min(1, m.x / Math.max(1, seekBar.width))))
                            }
                            onCanceled: Media.cancelSeekHold()
                        }
                    }

                    // Fallback ragged LIVE wave when MPRIS timeline is missing or stuck!
                    LiveWaveBar {
                        visible: !Media.hasTimeline
                        width: parent.width
                        height: 22
                        lineColor: Theme.gold
                        uiScale: 1.15
                        badgeScale: 1.05
                        active: !Media.hasTimeline && root.active
                    }

                    Item {
                        visible: Media.hasTimeline
                        width: parent.width
                        height: 14
                        Text { anchors.left: parent.left; text: Media.clockText(Media.position); color: Theme.gold; font.family: Theme.monoFamily; font.pixelSize: 12 }
                        Text { anchors.right: parent.right; text: Media.clockText(Media.length); color: Theme.muted; font.family: Theme.monoFamily; font.pixelSize: 12 }
                    }
                }
            }
        }

        // 3) Transport row
        ManiaSlideItem {
            width: parent.width
            height: 54
            token: root.token
            dir: root.dir
            active: root.active
            delay: 105
            duration: 300
            distance: 122

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 16

                ManiaButton {
                    dotzIcon: "prev"
                    dotzIconSize: 20
                    quiet: true
                    fontSize: 17
                    barHeight: 34
                    popRoom: 12
                    minWidth: 74
                    slant: 10
                    shadowSize: 4
                    enabled: Media.canPrevious
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: Media.previous()
                }
                PlayPauseMorph {
                    playing: Media.playing
                    enabled: Media.hasPlayer
                    barWidth: 96
                    barHeight: 40
                    slant: 12
                    iconSize: 28
                    shadowSize: 6
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: Media.toggle()
                }
                ManiaButton {
                    dotzIcon: "next"
                    dotzIconSize: 20
                    quiet: true
                    fontSize: 17
                    barHeight: 34
                    popRoom: 12
                    minWidth: 74
                    slant: 10
                    shadowSize: 4
                    enabled: Media.canNext
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: Media.next()
                }
            }
        }

        // 4) Volume slider
        ManiaSlideItem {
            width: parent.width
            height: 70
            token: root.token
            dir: root.dir
            active: root.active
            delay: 140
            duration: 330
            distance: 136

            Card {
                anchors.fill: parent
                slant: 16
                padding: 14

                ManiaSlider {
                    width: parent.width
                    anchors.verticalCenter: parent.verticalCenter
                    text: "VOLUME"
                    iconKind: Audio.muted ? "muted" : "speaker"
                    iconLevel: Audio.volume
                    value: Audio.muted ? 0 : Audio.volume
                    accent: Audio.muted ? Theme.red : Theme.cyan
                    accentDeep: Audio.muted ? Theme.redDeep : Theme.cyanDeep
                    valueText: Audio.muted ? "MUTED" : Math.round(Audio.volume * 100) + "%"
                    active: Audio.available
                    onMoved: (v) => {
                        if (Audio.muted) Audio.setMuted(false)
                        Audio.setVolume(v)
                    }
                }
            }
        }
    }

    // Bottom: Full-width REAL cava spectrum console sliding in smoothly!
    ManiaSlideItem {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.vizTotalH
        token: root.token
        dir: root.dir
        active: root.active
        delay: 170
        duration: 360
        distance: 148

        Card {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.vizTotalH - 16
            slant: 18
            padding: 16
            shadowVisible: true
            shadowColor: Theme.blue
            shadowX: 6
            shadowY: 6

            CavaBars {
                anchors.fill: parent
                bars: Cava.barCount
                segments: 11
                gap: 5
                segGap: 3
            }
        }

        CutoutText {
            x: 26
            y: -2
            text: Cava.running ? "LIVE SPECTRUM  //  CAVA" : "SPECTRUM STANDBY"
            color: Cava.running ? Theme.cyan : Theme.white
            outlineColor: Theme.ink
            shadowColor: Theme.ink
            outlineWidth: 2.4
            shadowX: 2
            shadowY: 2.5
            shadowSteps: 2
            font.family: Theme.logoFamily
            font.pixelSize: 17
            font.letterSpacing: 1.4
        }
    }
}
