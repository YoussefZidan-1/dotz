import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.core.kit
import "components"
import qs.services

// Authentic Sonic Mania OSD bar:
// Expressive Notification-style entrance & wind-up exit with trailing shadow,
// staying ROCK STEADY while already visible (zero flicker on repeated clicks!).
Item {
    id: win

    readonly property bool isTextOsd: ShellState.osdKind === "layout"
    readonly property real meterWidth: 388
    readonly property real pillWidth: Math.max(100, Math.min(220, layRow.implicitWidth + 56))
    width: win.isTextOsd ? win.pillWidth : win.meterWidth
    height: win.isTextOsd ? 46 : 96
    visible: ShellState.osdVisible || win.keepOpen

    readonly property color accent: ShellState.osdNote === "MUTED" ? Theme.red
        : (ShellState.osdKind === "volume" ? Theme.cyan : (ShellState.osdKind === "mic" ? Theme.green : Theme.gold))
    readonly property color underColor: ShellState.osdNote === "MUTED" ? Theme.red : Theme.crimson

    property bool keepOpen: false
    property real cardY: 42
    property real shadowY: 64
    property real cardOpacity: 0
    property real cardScale: 0.88

    Component.onCompleted: {
        if (ShellState.osdVisible) {
            exitAnim.stop()
            win.keepOpen = true
            enterAnim.restart()
        }
    }

    Connections {
        target: ShellState
        function onOsdVisibleChanged() {
            if (ShellState.osdVisible) {
                exitAnim.stop()
                win.keepOpen = true
                // Only play entrance when first appearing — keep rock steady on repeated taps!
                if (win.cardOpacity < 0.99) {
                    enterAnim.restart()
                }
            } else if (win.keepOpen) {
                enterAnim.stop()
                exitAnim.restart()
            }
        }
    }

    // Expressive parallax pop-in (bar leads, shadow trails!)
    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: win; property: "cardOpacity"; from: 0; to: 1; duration: 135; easing.type: Easing.OutCubic }
        NumberAnimation { target: win; property: "cardY"; from: 38; to: 0; duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.45 }
        NumberAnimation { target: win; property: "shadowY"; from: 60; to: 0; duration: 330; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        NumberAnimation { target: win; property: "cardScale"; from: 0.88; to: 1.0; duration: 230; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
    }

    // Expressive wind-up recoil up + fast whip slide down (shadow trails!)
    SequentialAnimation {
        id: exitAnim
        ParallelAnimation {
            NumberAnimation { target: win; property: "cardY"; to: -9; duration: 75; easing.type: Easing.OutCubic }
            NumberAnimation { target: win; property: "shadowY"; to: -2; duration: 90; easing.type: Easing.OutCubic }
            NumberAnimation { target: win; property: "cardScale"; to: 1.03; duration: 75; easing.type: Easing.OutCubic }
        }
        ParallelAnimation {
            NumberAnimation { target: win; property: "cardY"; to: 52; duration: 185; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "shadowY"; to: 32; duration: 235; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "cardScale"; to: 0.90; duration: 185; easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "cardOpacity"; to: 0; duration: 180; easing.type: Easing.InQuad }
        }
        ScriptAction {
            script: { if (!ShellState.osdVisible) win.keepOpen = false }
        }
    }

    Item {
        anchors.fill: parent
        opacity: win.cardOpacity
        scale: win.cardScale
        transformOrigin: Item.Bottom

        // Compact slanted pill for keyboard layout ("ENG" / "ARA" / "US")
        Item {
            visible: win.isTextOsd
            anchors.fill: parent

            Slant {
                anchors.fill: parent
                anchors.topMargin: 6
                anchors.bottomMargin: 2
                slant: 10
                fill: Theme.crimson
                shadowVisible: false
                transform: Translate { x: 4; y: win.shadowY }
            }

            Slant {
                anchors.fill: parent
                anchors.topMargin: 2
                anchors.bottomMargin: 6
                slant: 10
                fill: Theme.ink
                borderColor: Theme.gold
                borderWidth: 2
                shadowVisible: false
                padLeft: 14
                padRight: 14
                transform: Translate { y: win.cardY }

                Row {
                    id: layRow
                    anchors.centerIn: parent
                    spacing: 8

                    // Crisp pure-QML mini keycap icon (zero missing-glyph dependency!)
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14; height: 12; radius: 2
                        color: "transparent"
                        border.color: Theme.cyan
                        border.width: 1.5
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top; anchors.topMargin: 2
                            width: 8; height: 4; radius: 1
                            color: Theme.cyan
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: (ShellState.osdNote.length > 0 ? ShellState.osdNote : "KB").toUpperCase()
                        color: Theme.gold
                        font.family: Theme.monoFamily
                        font.pixelSize: 15
                        font.bold: true
                        font.letterSpacing: 1.2
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        // Trailing crimson/red offset shadow layer (full meter bar)
        Slant {
            visible: !win.isTextOsd
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4
            height: 46
            slant: 18
            fill: win.underColor
            shadowVisible: false
            transform: Translate { x: 6; y: win.shadowY }
        }

        // Solid black bar leading ahead of its shadow (full meter bar)
        Slant {
            visible: !win.isTextOsd
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            height: 46
            slant: 18
            fill: Theme.ink
            borderWidth: 0
            shadowVisible: false
            padLeft: 20
            padRight: 20
            transform: Translate { y: win.cardY }

            // Protruding animated icon + 3D cutout label
            Row {
                x: 6
                y: -30
                spacing: 8

                PixelIcon {
                    readonly property bool isVol: ShellState.osdKind === "volume" || ShellState.osdKind === "mic"
                    readonly property bool isMuted: ShellState.osdNote === "MUTED"
                    kind: isVol ? (isMuted ? "muted" : "speaker") : "sun"
                    size: 28
                    level: ShellState.osdValue
                    eclipse: isVol ? 0 : Math.max(0, Math.min(1, 1 - ShellState.osdValue))
                    biteColor: Theme.ink
                    color: isMuted ? Theme.red : (ShellState.osdKind === "mic" ? Theme.green : (isVol ? Theme.cyan : Theme.gold))
                    accentColor: isMuted ? Theme.crimson : (isVol ? Theme.cyanDeep : Theme.goldDeep)
                    scale: isVol && !isMuted ? (0.92 + ShellState.osdValue * 0.24) : 1.0
                    transformOrigin: Item.Center
                    anchors.verticalCenter: parent.verticalCenter
                    Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.36 } }
                }

                CutoutText {
                    text: ShellState.osdKind === "volume" ? "VOLUME"
                        : (ShellState.osdKind === "mic" ? "MICROPHONE" : "BRIGHTNESS")
                    color: Theme.gold
                    bottomColor: Theme.goldDeep
                    outlineColor: Theme.ink
                    shadowColor: Theme.ink
                    outlineWidth: 2.8
                    shadowX: 2; shadowY: 3; shadowSteps: 2
                    font.family: Theme.displayFamily
                    font.pixelSize: 24
                    font.weight: Theme.weightHeavy
                    font.letterSpacing: 1.4
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Row {
                anchors.fill: parent
                anchors.topMargin: 4
                spacing: 14

                BlockMeter {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(120, parent.width - pctText.implicitWidth - 18)
                    height: 24
                    slant: 7
                    segments: 12
                    showText: false
                    value: Math.min(1.0, ShellState.osdValue)
                    color: win.accent
                }

                CutoutText {
                    id: pctText
                    anchors.verticalCenter: parent.verticalCenter
                    text: ShellState.osdNote.length > 0 ? ShellState.osdNote : Math.round(ShellState.osdValue * 100) + "%"
                    color: ShellState.osdNote === "MUTED" ? Theme.red : Theme.white
                    outlineColor: Theme.ink
                    shadowColor: Theme.ink
                    outlineWidth: 2
                    shadowX: 1.5; shadowY: 2; shadowSteps: 1
                    font.family: Theme.monoFamily
                    font.pixelSize: 13
                    font.weight: Theme.weightBold
                }
            }
        }
    }
}
