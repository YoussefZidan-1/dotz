import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.core.kit
import "components"

// Authentic Minecraft "Advancement Made!" Top-Right Toasts!
// High-contrast obsidian panel with double bevel, thumbnail preview & clickable actions!
PanelWindow {
    id: toastWin
    screen: ShellState.overlayScreen()
    anchors { top: true; right: true }
    implicitWidth: 336
    implicitHeight: Math.min(520, Math.max(10, list.contentHeight + 24))
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-mc-toasts"
    mask: Region { item: list }

    ListView {
        id: list
        anchors.top: parent.top; anchors.right: parent.right
        anchors.topMargin: 12; anchors.rightMargin: 12
        width: 312
        height: contentHeight
        spacing: 8
        interactive: false
        model: Notifs.activeModel

        add: Transition {
            NumberAnimation { property: "x"; from: 340; to: 0; duration: 220; easing.type: Easing.OutCubic }
        }
        remove: Transition {
            NumberAnimation { property: "x"; from: 0; to: 340; duration: 200; easing.type: Easing.InCubic }
        }

        delegate: Rectangle {
            id: toast
            required property int uid
            required property bool isMock
            required property string appName
            required property string summary
            required property string body
            required property string image
            required property string appIcon
            required property int expireMs
            property real remainingMs: Math.max(2000, expireMs)
            onSummaryChanged: remainingMs = Math.max(2000, expireMs)
            onBodyChanged: remainingMs = Math.max(2000, expireMs)
            onExpireMsChanged: remainingMs = Math.max(2000, expireMs)
            readonly property real ttl: Math.max(0, Math.min(1, remainingMs / Math.max(2000, expireMs)))
            readonly property string imgUrl: {
                if (image) {
                    if (image.indexOf("/") === 0) return PluginManager.fileUrl(image)
                    if (image.indexOf("file:") === 0 || image.indexOf("image:") === 0) return image
                }
                if (appIcon) {
                    if (appIcon.indexOf("/") === 0) return PluginManager.fileUrl(appIcon)
                    if (appIcon.indexOf("file:") === 0 || appIcon.indexOf("image:") === 0) return appIcon
                    return Quickshell.iconPath(appIcon, "")
                }
                return ""
            }
            readonly property var actionList: Notifs.actionsFor(uid)

            HoverHandler { id: toastHover }

            Timer {
                id: ttlTimer
                interval: 50
                repeat: true
                running: !toastHover.hovered
                onTriggered: {
                    toast.remainingMs = Math.max(0, toast.remainingMs - 50)
                    if (toast.remainingMs <= 0) {
                        ttlTimer.stop()
                        Notifs.expire(toast.uid, toast.isMock)
                    }
                }
            }

            width: 312
            height: Math.max(66, tRow.implicitHeight + 22)
            color: Theme.bgAlt
            border.color: Theme.borderStrong
            border.width: 2

            // Classic Advancement double inner bevel
            Rectangle {
                anchors.fill: parent; anchors.margins: 2
                color: "transparent"; border.color: Theme.bevelDark; border.width: 2
            }

            // Bottom pixel countdown bar (pauses cleanly on hover)
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 4
                height: 2
                color: Qt.alpha(Theme.track, 0.85)
                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * toast.ttl
                    color: toastHover.hovered ? Theme.info : Theme.secondary
                }
            }

            Row {
                id: tRow
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 10

                Rectangle {
                    width: 40; height: 40; anchors.top: parent.top
                    color: Theme.track; border.color: Theme.border; border.width: 2
                    clip: true

                    Image {
                        id: tImg
                        anchors.fill: parent
                        visible: status === Image.Ready
                        source: toast.imgUrl
                        sourceSize.width: 96
                        sourceSize.height: 96
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                    }
                    DotzIcon {
                        visible: tImg.status !== Image.Ready
                        anchors.centerIn: parent
                        kind: "star"; size: 22; color: Theme.secondary
                    }
                }

                Column {
                    width: parent.width - 50
                    spacing: 2

                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: toast.appName || "Advancement Made!"
                        color: Theme.secondary
                        font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                        textFormat: Text.PlainText
                    }
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: toast.summary || toast.body
                        color: Theme.white
                        font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true
                        textFormat: Text.PlainText
                    }
                    Text {
                        visible: toast.body.length > 0 && toast.summary.length > 0
                        width: parent.width; elide: Text.ElideRight
                        text: toast.body
                        color: Qt.alpha(Theme.white, 0.78)
                        font.family: Theme.uiMonoFamily; font.pixelSize: 9
                        textFormat: Text.PlainText
                    }
                    Row {
                        visible: toast.actionList.length > 0
                        topPadding: 5
                        spacing: 5
                        Repeater {
                            model: toast.actionList
                            McButton {
                                required property var modelData
                                text: modelData.text
                                minWidth: 50
                                barHeight: 20
                                fontSize: 9
                                darkMode: true
                                onClicked: {
                                    Notifs.runAction(toast.uid, modelData.idx)
                                    Notifs.dismiss(toast.uid, toast.isMock)
                                }
                            }
                        }
                    }
                }
            }

            MouseArea {
                z: -1
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: Notifs.dismiss(toast.uid, toast.isMock)
            }
        }
    }
}
