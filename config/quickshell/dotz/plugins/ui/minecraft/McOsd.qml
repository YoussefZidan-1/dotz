import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services

// Authentic Minecraft Action-Bar OSD (Volume & Brightness).
// Replaces Sonic Mania Osd.qml completely when Minecraft Classic shell is active!
PanelWindow {
    id: osdWin
    screen: ShellState.overlayScreen()
    anchors { bottom: true; left: true; right: true }
    implicitHeight: 170
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-mc-osd"

    readonly property bool isBright: ShellState.osdKind === "bright"
    readonly property bool isMic: ShellState.osdKind === "mic"
    readonly property bool isLayout: ShellState.osdKind === "layout"
    readonly property string label: isLayout ? "Layout" : (isMic ? (Audio.micMuted ? "Mic Muted" : "Mic") : (isBright ? "Brightness" : (Audio.muted ? "Muted" : "Volume")))
    readonly property color barCol: isLayout ? Theme.warning : (isBright ? Theme.info : ((isMic ? Audio.micMuted : Audio.muted) ? Theme.danger : Theme.success))

    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 108
        width: 240
        height: 46
        opacity: ShellState.osdVisible ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Theme.scrim, 0.88)
            border.color: Theme.outline
            border.width: 2
            Rectangle {
                anchors.fill: parent; anchors.margins: 2
                color: "transparent"; border.color: Theme.accent; border.width: 1
            }

            Column {
                anchors.centerIn: parent
                width: parent.width - 24
                spacing: 5
                Item {
                    width: parent.width; height: 14
                    Text {
                        anchors.left: parent.left
                        text: osdWin.label
                        color: Theme.white
                        font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true
                        style: Text.Raised; styleColor: Theme.textShadow
                    }
                    Text {
                        anchors.right: parent.right
                        text: osdWin.isLayout
                            ? String(ShellState.osdNote || "")
                            : (ShellState.osdNote && String(ShellState.osdNote).indexOf("%") >= 0
                                ? String(ShellState.osdNote)
                                : Math.round(ShellState.osdValue * 100) + "%")
                        color: osdWin.barCol
                        font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true
                    }
                }
                Rectangle {
                    visible: !osdWin.isLayout
                    width: parent.width; height: 8
                    color: Theme.track; border.color: Theme.outline; border.width: 1
                    Rectangle {
                        x: 1; y: 1; height: parent.height - 2
                        width: Math.max(0, (parent.width - 2) * Math.max(0, Math.min(1, ShellState.osdValue)))
                        color: osdWin.barCol
                        Behavior on width { NumberAnimation { duration: 60 } }
                    }
                }
            }
        }
    }
}
