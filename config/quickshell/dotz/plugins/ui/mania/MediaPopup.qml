import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.core.kit
import "components"
import qs.services

// Compact Sonic Mania Media Dropdown popup:
// Expressive Notification-style wind-up recoil & parallax shadow lag on open/close,
// interactive click-AND-drag seekable progress bar, morphing PLAY<->PAUSE shape,
// live mini cava strip, and quick jump to the full SOUND TEST tab.
Item {
    id: win
    anchors.fill: parent
    visible: win.shown || win.keepOpen

    readonly property bool shown: ShellState.panel === "mediaPopup"
    property bool keepOpen: false
    property real popY: -44
    property real shadowY: -76
    property real shadowX: 16
    property real popOpacity: 0
    property real popScale: 0.90

    function triggerOpen() {
        exitAnim.stop()
        win.keepOpen = true
        enterAnim.restart()
        overlay.forceActiveFocus()
    }

    Component.onCompleted: {
        if (ShellState.panel === "mediaPopup") win.triggerOpen()
    }

    Connections {
        target: ShellState
        function onPanelChanged() {
            if (ShellState.panel === "mediaPopup") {
                win.triggerOpen()
            } else if (win.keepOpen) {
                enterAnim.stop()
                exitAnim.restart()
            }
        }
    }

    // Expressive parallax entrance
    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: win; property: "popOpacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
        NumberAnimation { target: win; property: "popY"; from: -46; to: 0; duration: 250; easing.type: Easing.OutBack; easing.overshoot: 1.38 }
        NumberAnimation { target: win; property: "shadowY"; from: -78; to: 0; duration: 350; easing.type: Easing.OutBack; easing.overshoot: 1.15 }
        NumberAnimation { target: win; property: "shadowX"; from: 20; to: 0; duration: 330; easing.type: Easing.OutCubic }
        NumberAnimation { target: win; property: "popScale"; from: 0.90; to: 1.0; duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.25 }
    }

    // Expressive wind-up recoil down + whip up off-screen (shadow trails!)
    SequentialAnimation {
        id: exitAnim
        ParallelAnimation {
            NumberAnimation { target: win; property: "popY"; to: 12; duration: 75; easing.type: Easing.OutCubic }
            NumberAnimation { target: win; property: "shadowY"; to: 4; duration: 90; easing.type: Easing.OutCubic }
            NumberAnimation { target: win; property: "popScale"; to: 1.03; duration: 75; easing.type: Easing.OutCubic }
        }
        ParallelAnimation {
            NumberAnimation { target: win; property: "popY"; to: -56; duration: 190; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "shadowY"; to: -32; duration: 245; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "shadowX"; to: 14; duration: 230; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "popScale"; to: 0.91; duration: 190; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "popOpacity"; to: 0; duration: 185; easing.type: Easing.InQuad }
        }
        ScriptAction {
            script: { if (!win.shown) win.keepOpen = false }
        }
    }

    Item {
        id: overlay
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: ShellState.closePanel()
        Keys.onSpacePressed: Media.toggle()

        MouseArea {
            anchors.fill: parent
            onClicked: ShellState.closePanel()
        }

        Item {
            id: popup
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 86
            anchors.rightMargin: Math.max(24, Math.round(win.width * 0.14))
            width: 396
            height: 310
            transform: Translate { y: win.popY }
            scale: win.popScale
            opacity: win.popOpacity
            transformOrigin: Item.TopRight

            MouseArea { anchors.fill: parent }

            PanelFrame {
                anchors.fill: parent
                padding: 18
                animActive: win.shown || win.keepOpen
                shadowColor: Theme.ink
                shadowSlideX: win.shadowX
                shadowSlideY: win.shadowY - win.popY

                Column {
                    anchors.fill: parent
                    spacing: 12

                    // Top row: cover art + title/artist
                    Item {
                        width: parent.width
                        height: 76

                        Item {
                            id: miniArt
                            width: 72
                            height: 72
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle { x: 5; y: 5; width: parent.width; height: parent.height; color: Media.playing ? Theme.crimson : Theme.blue }
                            Rectangle {
                                width: parent.width; height: parent.height
                                color: Theme.ink; border.color: Theme.ink; border.width: 3; clip: true

                                Image {
                                    id: img
                                    anchors.fill: parent; anchors.margins: 2
                                    source: Media.artUrl
                                    sourceSize.width: 192
                                    sourceSize.height: 192
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                    visible: status === Image.Ready && Media.artUrl.length > 0
                                }
                                PixelIcon {
                                    anchors.centerIn: parent; visible: !img.visible
                                    kind: Media.hasPlayer ? "note" : "ring"; size: 38
                                    color: Theme.gold; accentColor: Theme.goldDeep
                                }
                            }
                        }

                        Column {
                            anchors.left: miniArt.right; anchors.leftMargin: 16
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Slant {
                                width: miniBadge.implicitWidth + 22; height: 18; slant: 6
                                fill: Media.playing ? Theme.green : Theme.blue
                                borderColor: Theme.ink; borderWidth: 1.5; shadowVisible: false

                                CutoutText {
                                    id: miniBadge
                                    anchors.centerIn: parent; anchors.verticalCenterOffset: -2
                                    text: Media.playing ? "PLAYING" : (Media.hasPlayer ? "PAUSED" : "IDLE")
                                    color: Theme.white; outlineColor: Theme.ink; shadowColor: Theme.ink
                                    outlineWidth: 1.4; shadowX: 1; shadowY: 1; shadowSteps: 1
                                    font.family: Theme.logoFamily; font.pixelSize: 10
                                }
                            }

                            CutoutText {
                                width: parent.width
                                text: Media.hasPlayer ? (Media.title.length > 0 ? Media.title : "UNKNOWN TRACK") : "NO SIGNAL"
                                uppercase: true; elide: Text.ElideRight
                                color: Theme.gold; bottomColor: Theme.goldDeep
                                outlineColor: Theme.ink; shadowColor: Theme.ink
                                outlineWidth: 2.4; shadowX: 1.5; shadowY: 2; shadowSteps: 1
                                font.family: Theme.displayFamily; font.pixelSize: 18
                            }

                            Text {
                                width: parent.width
                                text: Media.hasPlayer ? (Media.artist.length > 0 ? Media.artist : "UNKNOWN ARTIST") : "PLAY SOMETHING TO START"
                                elide: Text.ElideRight; color: Theme.textOnCanvas
                                font.family: Theme.bodyFamily; font.pixelSize: 12; textFormat: Text.PlainText
                            }
                        }
                    }

                    // Interactive click-AND-drag seekable progress bar card
                    Card {
                        width: parent.width; height: 50; slant: 12; padding: 12
                        shadowVisible: true; shadowColor: Theme.crimson; shadowX: 4; shadowY: 4

                        Column {
                            anchors.fill: parent
                            spacing: 5

                            Item {
                                id: miniSeek
                                visible: Media.hasTimeline
                                width: parent.width
                                height: 14

                                Slant {
                                    anchors.fill: parent; slant: 6
                                    fill: Theme.track; borderColor: Theme.white; borderWidth: 1.5; shadowVisible: false
                                }
                                Shape {
                                    id: miniFill
                                    anchors.fill: parent
                                    readonly property real iw: Math.max(0, (miniSeek.width - 10) * Media.progress)
                                    visible: Media.progress > 0.005
                                    ShapePath {
                                        fillColor: Theme.gold; strokeWidth: 0
                                        startX: 7; startY: 2
                                        PathLine { x: 7 + miniFill.iw; y: 2 }
                                        PathLine { x: 2 + miniFill.iw; y: miniSeek.height - 2 }
                                        PathLine { x: 2; y: miniSeek.height - 2 }
                                        PathLine { x: 7; y: 2 }
                                    }
                                }
                                // Crisp gold seeker handle
                                Slant {
                                    visible: Media.hasTimeline
                                    x: Math.max(0, Math.min(miniSeek.width - 12, Media.progress * (miniSeek.width - 12)))
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 12; height: 18; slant: 4
                                    fill: Theme.gold; borderColor: Theme.ink; borderWidth: 1.5
                                    shadowVisible: false
                                    scale: miniSeekMouse.containsMouse || miniSeekMouse.pressed ? 1.2 : 1.0
                                    Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6; damping: 0.35 } }
                                }
                                MouseArea {
                                    id: miniSeekMouse
                                    anchors.fill: parent
                                    anchors.topMargin: -6; anchors.bottomMargin: -6
                                    hoverEnabled: true
                                    preventStealing: true
                                    enabled: Media.hasTimeline
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onPressed: (m) => Media.previewSeek(m.x / Math.max(1, miniSeek.width))
                                    onPositionChanged: (m) => { if (pressed) Media.previewSeek(m.x / Math.max(1, miniSeek.width)) }
                                    onReleased: (m) => Media.seekFraction(m.x / Math.max(1, miniSeek.width))
                                    onCanceled: Media.cancelSeekHold()
                                }
                            }

                            LiveWaveBar {
                                visible: !Media.hasTimeline
                                width: parent.width
                                height: 20
                                lineColor: Theme.gold
                                uiScale: 0.95
                                active: !Media.hasTimeline && win.shown
                            }

                            Item {
                                visible: Media.hasTimeline
                                width: parent.width; height: 12
                                Text { anchors.left: parent.left; text: Media.clockText(Media.position); color: Theme.gold; font.family: Theme.monoFamily; font.pixelSize: 10 }
                                Text { anchors.right: parent.right; text: Media.clockText(Media.length); color: Theme.muted; font.family: Theme.monoFamily; font.pixelSize: 10 }
                            }
                        }
                    }

                    // Mini real cava spectrum strip
                    Card {
                        width: parent.width; height: 60; slant: 12; padding: 10; shadowVisible: false
                        CavaBars { anchors.fill: parent; bars: 20; segments: 7; gap: 4; segGap: 2 }
                    }

                    // Transport buttons + expand to Sound Test (compact pixel icons — zero overlap!)
                    Item {
                        width: parent.width; height: 46

                        Row {
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                            ManiaButton { dotzIcon: "prev"; dotzIconSize: 14; hPadding: 8; quiet: true; fontSize: 12; barHeight: 26; popRoom: 10; minWidth: 32; slant: 6; shadowSize: 2; enabled: Media.canPrevious; onClicked: Media.previous() }
                            PlayPauseMorph { playing: Media.playing; enabled: Media.hasPlayer; barWidth: 52; barHeight: 30; slant: 7; iconSize: 20; shadowSize: 3; anchors.verticalCenter: parent.verticalCenter; onClicked: Media.toggle() }
                            ManiaButton { dotzIcon: "next"; dotzIconSize: 14; hPadding: 8; quiet: true; fontSize: 12; barHeight: 26; popRoom: 10; minWidth: 32; slant: 6; shadowSize: 2; enabled: Media.canNext; onClicked: Media.next() }
                            ManiaButton { visible: Media.shuffleSupported; dotzIcon: "shuffle"; dotzIconSize: 13; hPadding: 7; accent: Media.shuffle; quiet: !Media.shuffle; fontSize: 10; barHeight: 24; popRoom: 8; minWidth: 30; slant: 5; shadowSize: 2; onClicked: Media.toggleShuffle() }
                            ManiaButton { visible: Media.loopSupported; dotzIcon: Media.loopState === 1 ? "loop_one" : "loop"; dotzIconSize: 13; hPadding: 7; accent: Media.loopState !== 0; quiet: Media.loopState === 0; fontSize: 10; barHeight: 24; popRoom: 8; minWidth: 30; slant: 5; shadowSize: 2; onClicked: Media.cycleLoop() }
                            ManiaButton { visible: Media.playerCount > 1; dotzIcon: "swap"; dotzIconSize: 12; text: String(Media.playerCount); hPadding: 6; quiet: true; fontSize: 9; barHeight: 24; popRoom: 8; minWidth: 34; slant: 5; shadowSize: 2; onClicked: Media.nextPlayer() }
                        }

                        ManiaButton {
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            dotzIcon: "expand"; dotzIconSize: 14; hPadding: 9; quiet: true; fontSize: 11; barHeight: 26; popRoom: 10; minWidth: 34; slant: 6; shadowSize: 2
                            onClicked: ShellState.openDashboardTab("media")
                        }
                    }
                }
            }
        }
    }
}
