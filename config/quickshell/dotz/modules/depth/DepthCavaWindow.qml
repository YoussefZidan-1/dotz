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

    screen: targetScreen
    anchors {
        top: true
        left: true
    }
    margins.left: Math.round(boxX)
    margins.top: Math.round(boxY)
    implicitWidth: Math.max(16, Math.round(boxW))
    implicitHeight: Math.max(16, Math.round(boxH))
    color: "transparent"
    mask: Region {}
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "dotz-depth-cava"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Item {
        anchors.fill: parent
        clip: true

        // Layer 2: Live CAVA widget centered inside its tight surface
        DepthWidgetItem {
            anchors.centerIn: parent
            widget: cavaWin.widget
            uiScale: cavaWin.uiScale
            previewMode: false
        }

        // Layer 3: Foreground cutout aligned exactly to the desktop coordinates
        Image {
            x: -Math.round(cavaWin.boxX)
            y: -Math.round(cavaWin.boxY)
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
