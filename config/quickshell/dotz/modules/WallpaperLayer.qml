import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Lightweight native wallpaper layer used ONLY when 3-layer Depth mode is OFF.
// Replaces external `awww-daemon` with zero extra daemon overhead and silky crossfade!
PanelWindow {
    id: wpLayer
    required property ShellScreen modelData
    screen: modelData
    anchors { top: true; bottom: true; left: true; right: true }
    color: "#090D22"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "dotz-wallpaper"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    function encodeFilePath(p) {
        if (!p) return ""
        return "file://" + String(p).split("/").map(seg => encodeURIComponent(seg)).join("/")
    }

    property string srcA: ""
    property string srcB: ""
    property bool showA: true

    readonly property string targetUrl: wpLayer.encodeFilePath(Depth.wallpaperPath || ((Quickshell.env("HOME") || "") + "/Wallpapers/lowpoly_street.png"))

    onTargetUrlChanged: {
        if (!targetUrl) return
        if (srcA === "" && srcB === "") {
            srcA = targetUrl
            showA = true
        } else if (showA) {
            srcB = targetUrl
            showA = false
        } else {
            srcA = targetUrl
            showA = true
        }
    }

    Component.onCompleted: {
        srcA = targetUrl
        showA = true
    }

    Image {
        anchors.fill: parent
        source: wpLayer.srcA
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        opacity: wpLayer.showA ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 480; easing.type: Easing.OutCubic } }
    }

    Image {
        anchors.fill: parent
        source: wpLayer.srcB
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        opacity: wpLayer.showA ? 0.0 : 1.0
        Behavior on opacity { NumberAnimation { duration: 480; easing.type: Easing.OutCubic } }
    }
}
