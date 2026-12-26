import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import "components"

// Authentic Minecraft Book / Log Notifications History panel!
PanelWindow {
    id: win
    screen: ShellState.overlayScreen()
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-mc-notifs"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    Component.onCompleted: { Notifs.markAllRead(); keyScope.forceActiveFocus() }

    Rectangle {
        anchors.fill: parent; color: "#000000"; opacity: 0.48
        MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }
    }

    Item {
        id: keyScope
        anchors.fill: parent; focus: true
        Keys.onEscapePressed: ShellState.closePanel()

        McPanel {
            width: 400
            height: 460
            anchors.right: parent.right; anchors.rightMargin: 16
            anchors.bottom: parent.bottom; anchors.bottomMargin: 98
            pad: 12

            MouseArea { anchors.fill: parent }

            Column {
                anchors.fill: parent; spacing: 10

                Item {
                    width: parent.width; height: 26
                    Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Advancements & Log (" + Notifs.historyModel.count + ")"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true }
                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                        McButton { text: "Clear"; minWidth: 54; barHeight: 22; fontSize: 10; onClicked: Notifs.clearHistory() }
                        McButton { text: "×"; minWidth: 24; barHeight: 22; fontSize: 11; onClicked: ShellState.closePanel() }
                    }
                }

                Rectangle { width: parent.width; height: 2; color: Theme.gridLine }

                ListView {
                    width: parent.width
                    height: parent.height - 48
                    clip: true; spacing: 6
                    model: Notifs.historyModel
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        required property int index
                        required property string appName
                        required property string summary
                        required property string body
                        required property string timestamp
                        width: ListView.view.width
                        height: 58
                        color: Theme.surfaceDeep
                        Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: Theme.isDark ? "#0D0D0D" : "#373737" }
                        Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.isDark ? "#0D0D0D" : "#373737" }
                        Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: Theme.isDark ? "#525252" : "#FFFFFF" }
                        Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: Theme.isDark ? "#525252" : "#FFFFFF" }

                        Column {
                            anchors.left: parent.left; anchors.leftMargin: 8; anchors.right: actRow.left; anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter; spacing: 2
                            Text { width: parent.width; elide: Text.ElideRight; text: appName + "  [" + timestamp + "]"; color: "#FFFF55"; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                            Text { width: parent.width; elide: Text.ElideRight; text: summary; color: "#FFFFFF"; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true }
                            Text { width: parent.width; elide: Text.ElideRight; text: body; color: "#E0E0E0"; font.family: Theme.uiMonoFamily; font.pixelSize: 9 }
                        }
                        Row {
                            id: actRow
                            anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            McButton {
                                text: Notifs.isAppMuted(appName) ? "Muted" : "Mute"
                                minWidth: 40; barHeight: 22; fontSize: 9
                                darkMode: Notifs.isAppMuted(appName)
                                onClicked: Notifs.toggleMuteApp(appName)
                            }
                            McButton {
                                text: "×"; minWidth: 22; barHeight: 22; fontSize: 10
                                onClicked: Notifs.removeHistoryAt(index)
                            }
                        }
                    }
                }
            }
        }
    }
}
