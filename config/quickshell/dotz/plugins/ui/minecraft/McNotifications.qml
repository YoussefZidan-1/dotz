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

    property string searchQuery: ""
    Component.onCompleted: { Notifs.markAllRead(); keyScope.forceActiveFocus() }

    Rectangle {
        anchors.fill: parent; color: Theme.scrim; opacity: 0.48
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
                        McButton {
                            text: Notifs.dnd ? "DND: On" : "DND"
                            minWidth: 58; barHeight: 22; fontSize: 10
                            darkMode: Notifs.dnd
                            onClicked: Notifs.toggleDnd()
                        }
                        McButton { text: "Clear"; minWidth: 50; barHeight: 22; fontSize: 10; onClicked: Notifs.clearHistory() }
                        McButton { text: "×"; minWidth: 24; barHeight: 22; fontSize: 11; onClicked: ShellState.closePanel() }
                    }
                }

                Rectangle {
                    width: parent.width; height: 26
                    color: Theme.bgAlt; border.color: Theme.border; border.width: 2
                    TextInput {
                        id: searchIn
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: Text.AlignVCenter
                        color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                        onTextChanged: win.searchQuery = text
                        Text {
                            visible: searchIn.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Filter notifications..."
                            color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                        }
                    }
                }

                Rectangle { width: parent.width; height: 2; color: Theme.gridLine }

                ListView {
                    width: parent.width
                    height: parent.height - 84
                    clip: true; spacing: 6
                    model: Notifs.historyModel
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        required property int index
                        required property string appName
                        required property string summary
                        required property string body
                        required property string timestamp
                        readonly property string _q: win.searchQuery.trim().toLowerCase()
                        readonly property bool matches: _q.length === 0
                            || (appName + " " + summary + " " + body).toLowerCase().indexOf(_q) >= 0
                        visible: matches
                        width: ListView.view.width
                        height: matches ? Math.max(60, hCol.implicitHeight + 16) : 0
                        color: Theme.bgAlt
                        Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: Theme.chromeInsetDark }
                        Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.chromeInsetDark }
                        Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: Theme.chromeInsetLight }
                        Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: Theme.chromeInsetLight }

                        Column {
                            id: hCol
                            anchors.left: parent.left; anchors.leftMargin: 10; anchors.right: actRow.left; anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter; spacing: 2
                            Text { width: parent.width; elide: Text.ElideRight; text: appName + "  [" + timestamp + "]"; color: Theme.secondary; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true; textFormat: Text.PlainText }
                            Text { width: parent.width; elide: Text.ElideRight; text: summary; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true; textFormat: Text.PlainText }
                            Text { visible: body.length > 0; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; text: body; color: Qt.alpha(Theme.white, 0.78); font.family: Theme.uiMonoFamily; font.pixelSize: 9; textFormat: Text.PlainText }
                        }
                        Row {
                            id: actRow
                            anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            McButton {
                                text: "Copy"
                                minWidth: 38; barHeight: 22; fontSize: 9
                                onClicked: Clipboard.copyText(summary + (body ? ("\n" + body) : ""), "ALERT", false)
                            }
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
