import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Lightweight native wallpaper layer used ONLY when 3-layer Depth mode is OFF.
// Replaces external `awww-daemon`, clamps decoded texture to screen resolution
// (`sourceSize`), disables duplicate image cache, and releases the old crossfade
// texture immediately once the 480ms transition finishes!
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

    readonly property real dpr: (modelData && modelData.devicePixelRatio > 0) ? modelData.devicePixelRatio : 1.0
    readonly property int physW: Math.max(1, Math.round(wpLayer.width * wpLayer.dpr))
    readonly property int physH: Math.max(1, Math.round(wpLayer.height * wpLayer.dpr))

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
            dropOldTimer.restart()
        } else {
            srcA = targetUrl
            showA = true
            dropOldTimer.restart()
        }
    }

    Timer {
        id: dropOldTimer
        interval: 520
        onTriggered: {
            if (wpLayer.showA) wpLayer.srcB = ""
            else wpLayer.srcA = ""
        }
    }

    Component.onCompleted: {
        srcA = targetUrl
        showA = true
    }

    Image {
        anchors.fill: parent
        source: wpLayer.srcA
        sourceSize.width: wpLayer.physW
        sourceSize.height: wpLayer.physH
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        opacity: wpLayer.showA ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 480; easing.type: Easing.OutCubic } }
    }

    Image {
        anchors.fill: parent
        source: wpLayer.srcB
        sourceSize.width: wpLayer.physW
        sourceSize.height: wpLayer.physH
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        opacity: wpLayer.showA ? 0.0 : 1.0
        Behavior on opacity { NumberAnimation { duration: 480; easing.type: Easing.OutCubic } }
    }
}
