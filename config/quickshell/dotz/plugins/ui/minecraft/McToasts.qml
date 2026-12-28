import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.core.kit

// Authentic Minecraft "Advancement Made!" Top-Right Toasts!
// Replaces Sonic Mania NotificationLayer completely inside Minecraft Classic shell.
PanelWindow {
    id: toastWin
    screen: ShellState.overlayScreen()
    anchors { top: true; right: true }
    implicitWidth: 320
    implicitHeight: Math.min(480, Math.max(10, list.contentHeight + 24))
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-mc-toasts"
    mask: Region { item: list }

    ListView {
        id: list
        anchors.top: parent.top; anchors.right: parent.right
        anchors.topMargin: 12; anchors.rightMargin: 12
        width: 296
        height: contentHeight
        spacing: 8
        interactive: false
        model: Notifs.activeModel

        add: Transition {
            NumberAnimation { property: "x"; from: 320; to: 0; duration: 220; easing.type: Easing.OutCubic }
        }
        remove: Transition {
            NumberAnimation { property: "x"; from: 0; to: 320; duration: 200; easing.type: Easing.InCubic }
        }

        delegate: Rectangle {
            id: toast
            required property int uid
            required property bool isMock
            required property string appName
            required property string summary
            required property string body
            width: 296
            height: 62
            color: "#212121"
            border.color: "#000000"
            border.width: 2

            // Classic Advancement double inner bevel
            Rectangle {
                anchors.fill: parent; anchors.margins: 2
                color: "transparent"; border.color: "#555555"; border.width: 2
            }

            Row {
                anchors.fill: parent; anchors.margins: 10; spacing: 10
                Rectangle {
                    width: 34; height: 34; anchors.verticalCenter: parent.verticalCenter
                    color: "#8B8B8B"; border.color: "#373737"; border.width: 2
                    DotzIcon { anchors.centerIn: parent; kind: "star"; size: 22; color: Theme.secondary }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 46; spacing: 2
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: toast.appName || "Advancement Made!"
                        color: "#FFFF55"
                        font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true
                    }
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: toast.summary || toast.body
                        color: "#FFFFFF"
                        font.family: Theme.uiMonoFamily; font.pixelSize: 10
                    }
                }
            }

            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: Notifs.dismiss(toast.uid, toast.isMock)
            }
        }
    }
}
