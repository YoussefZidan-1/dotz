import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Tight per-widget PanelWindow for live 60 FPS Depth CAVA visualizers.
// Keeps the full-screen 1080p DepthWallpaper surface completely static (0 swaps/s)
// while preserving exact Layer 3 foreground cutout occlusion!
PanelWindow {
    id: cavaWin

    required property ShellScreen targetScreen
    required property var widget
    required property string fgUrl
    required property int stageW
    required property int stageH
    required property int physW
    required property int physH
    required property real uiScale
    required property real boxX
    required property real boxY
    required property real boxW
    required property real boxH

    // Clamp surface strictly inside the monitor while preserving exact desktop coords inside.
    readonly property real clampedX: Math.max(0, Math.min(stageW - 1, Math.round(boxX)))
    readonly property real clampedY: Math.max(0, Math.min(stageH - 1, Math.round(boxY)))
    readonly property real clampedR: Math.max(clampedX + 16, Math.min(stageW, Math.round(boxX + boxW)))
    readonly property real clampedB: Math.max(clampedY + 16, Math.min(stageH, Math.round(boxY + boxH)))
    readonly property real innerOffsetX: Math.round(boxX) - clampedX
    readonly property real innerOffsetY: Math.round(boxY) - clampedY

    screen: targetScreen
    anchors {
        top: true
        left: true
    }
    margins.left: clampedX
    margins.top: clampedY
    implicitWidth: Math.max(16, clampedR - clampedX)
    implicitHeight: Math.max(16, clampedB - clampedY)
    color: "transparent"
    mask: Region {}
    exclusionMode: ExclusionMode.Ignore
    // Bottom sits strictly ABOVE dotz-depth-wallpaper (Background) and BELOW tiled windows!
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "dotz-depth-cava"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Item {
        anchors.fill: parent
        clip: true

        // Layer 2: Live CAVA widget aligned to its true desktop center
        DepthWidgetItem {
            x: cavaWin.innerOffsetX + (cavaWin.boxW - width) / 2
            y: cavaWin.innerOffsetY + (cavaWin.boxH - height) / 2
            widget: cavaWin.widget
            uiScale: cavaWin.uiScale
            previewMode: false
        }

        // Layer 3: Foreground cutout aligned exactly to desktop coordinates
        Image {
            x: -cavaWin.clampedX
            y: -cavaWin.clampedY
            width: Math.max(1, cavaWin.stageW)
            height: Math.max(1, cavaWin.stageH)
            source: cavaWin.fgUrl
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: cavaWin.physW
            sourceSize.height: cavaWin.physH
            asynchronous: true
            cache: true
            smooth: true
            visible: status === Image.Ready && cavaWin.fgUrl.length > 0
        }
    }
}
