import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.core.behaviors
import qs.core.kit
import qs.core.surfaces

// First-class "Dotz OS" UI Shell Plugin (macOS / iOS frosted glass inspired).
// Zero duplicated business logic — pure renderer consuming shared dotz services!
Item {
    id: root

    readonly property bool autoHide: !!PluginManager.getSetting(PluginManager.activeUiId, "autoHide", false)
    readonly property bool floatingBar: !!PluginManager.getSetting(PluginManager.activeUiId, "floatingBar", true)
    readonly property bool showActiveTitle: !!PluginManager.getSetting(PluginManager.activeUiId, "showActiveTitle", true)

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: barWin
            required property var modelData
            screen: modelData
            anchors { top: true; left: true; right: true }
            implicitHeight: root.floatingBar ? 48 : 36
            color: "transparent"
            exclusionMode: root.autoHide ? ExclusionMode.Ignore : ExclusionMode.Auto
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "dotz-os-bar"
            mask: Region { item: barWin.shown ? capsule : edgeTrigger }

            AutoHideController {
                id: autoHideCtrl
                enabled: root.autoHide
                holdOpen: ShellState.panel !== ""
            }

            readonly property bool shown: !root.autoHide || autoHideCtrl.revealed || ShellState.panel !== ""

            Rectangle {
                id: capsule
                anchors.horizontalCenter: parent.horizontalCenter
                y: barWin.shown ? (root.floatingBar ? 8 : 0) : -height - 8
                width: root.floatingBar ? (parent.width - 24) : parent.width
                height: 36
                radius: root.floatingBar ? 18 : 0
                color: Qt.alpha(Theme.panel, 0.88)
                border.color: Qt.alpha(Theme.outline, 0.65)
                border.width: root.floatingBar ? 1 : 0
                Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                HoverHandler {
                    onHoveredChanged: autoHideCtrl.panelHovered = hovered
                }

                // LEFT: dotz icon + Workspace pills + Active app title
                Row {
                    anchors.left: parent.left; anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Rectangle {
                        width: 26; height: 26; radius: 13
                        color: Theme.blue
                        Text { anchors.centerIn: parent; text: "◈"; color: Theme.white; font.pixelSize: 13 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ShellState.openSettings() }
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Repeater {
                            model: Workspaces.all
                            Rectangle {
                                required property var modelData
                                readonly property bool isAct: modelData.id === Workspaces.activeId
                                width: isAct ? 26 : 18
                                height: 18
                                radius: 9
                                color: isAct ? Theme.blue : (Workspaces.hasWindows(modelData.id) ? Qt.alpha(Theme.uiText, 0.25) : Qt.alpha(Theme.tagFill, 0.7))
                                Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                Text {
                                    anchors.centerIn: parent
                                    text: String(modelData.id)
                                    color: isAct ? Theme.white : Theme.uiTextSub
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Workspaces.focus(modelData.id) }
                            }
                        }
                    }

                    Text {
                        visible: root.showActiveTitle && Workspaces.activeTitle.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: Workspaces.activeTitle
                        color: Theme.uiTextSub
                        font.family: Theme.bodyFamily; font.pixelSize: 11; font.weight: Font.Medium
                        width: Math.min(220, implicitWidth)
                        elide: Text.ElideRight
                    }
                }

                // CENTER: Crisp macOS-style clock
                Text {
                    anchors.centerIn: parent
                    text: Time.timeDisplay
                    color: Theme.uiText
                    font.family: Theme.bodyFamily; font.pixelSize: 13; font.weight: Font.DemiBold
                }

                // RIGHT: Compact media + shot + volume + control center + notifications + spotlight
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Rectangle {
                        visible: Media.hasPlayer
                        height: 24; width: Math.min(170, medTxt.implicitWidth + 20); radius: 12
                        color: Qt.alpha(Theme.tagFill, 0.85)
                        Text {
                            id: medTxt; anchors.centerIn: parent; width: parent.width - 14; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter
                            text: (Media.playing ? "♪ " : "‖ ") + (Media.title || "Media")
                            color: Theme.uiText; font.family: Theme.bodyFamily; font.pixelSize: 10; font.weight: Font.Medium
                        }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (m) => {
                                if (m.button === Qt.RightButton) ShellState.togglePanel("mediaPopup")
                                else Media.toggle()
                            }
                        }
                    }

                    Rectangle {
                        width: 24; height: 24; radius: 12
                        color: Screenshot.recording ? Theme.red : Qt.alpha(Theme.tagFill, 0.85)
                        Text { anchors.centerIn: parent; text: Screenshot.recording ? "●" : "◎"; color: Screenshot.recording ? Theme.white : Theme.uiText; font.pixelSize: 11 }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: Screenshot.recording ? Screenshot.toggleRecording() : Screenshot.captureRegion()
                        }
                    }

                    Rectangle {
                        height: 24; width: volRow.implicitWidth + 16; radius: 12
                        color: Qt.alpha(Theme.tagFill, 0.85)
                        Row {
                            id: volRow
                            anchors.centerIn: parent
                            spacing: 4
                            DotzIcon { anchors.verticalCenter: parent.verticalCenter; kind: Audio.muted ? "muted" : "volume"; size: 12; level: Audio.volume; color: Audio.muted ? Theme.danger : Theme.uiText }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: Math.round(Audio.shown * 100) + "%"; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ShellState.togglePanel("controlCenter") }
                    }

                    Rectangle {
                        width: 24; height: 24; radius: 12
                        color: Notifs.unreadCount > 0 ? Theme.blue : Qt.alpha(Theme.tagFill, 0.85)
                        Text { anchors.centerIn: parent; text: Notifs.unreadCount > 0 ? String(Math.min(9, Notifs.unreadCount)) : "!"; color: Notifs.unreadCount > 0 ? Theme.white : Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ShellState.togglePanel("notifications") }
                    }

                    Rectangle {
                        width: 24; height: 24; radius: 12
                        color: ShellState.panel === "launcher" ? Theme.blue : Qt.alpha(Theme.tagFill, 0.85)
                        Text { anchors.centerIn: parent; text: "⌕"; color: ShellState.panel === "launcher" ? Theme.white : Theme.uiText; font.pixelSize: 13 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ShellState.togglePanel("launcher") }
                    }
                }
            }

            // Edge hover trigger when auto-hide is enabled
            Item {
                id: edgeTrigger
                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                height: 6
                visible: root.autoHide
                HoverHandler {
                    onHoveredChanged: autoHideCtrl.edgeHovered = hovered
                }
            }
        }
    }

    readonly property bool anyCoreDrawerActive: ShellState.osdVisible
        || Notifs.activeModel.count > 0
        || ShellState.panel === "notifications"
        || ShellState.panel === "mediaPopup"
        || ShellState.panel === "power"
        || Alarms.ringing

    LazyLoader {
        active: root.anyCoreDrawerActive
        OverlayHost {
            showOsd: ShellState.osdVisible
            showNotifs: Notifs.activeModel.count > 0
            showNotifCenter: ShellState.panel === "notifications"
            showMediaPopup: ShellState.panel === "mediaPopup"
            showPower: ShellState.panel === "power"
            showAlarm: Alarms.ringing
        }
    }

    LazyLoader {
        active: ShellState.panel === "dashboard"
        PanelWindow {
            screen: ShellState.overlayScreen()
            anchors { top: true; bottom: true; left: true; right: true }
            color: Qt.alpha(Theme.scrim, 0.42)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "dotz-os-hub"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: ShellState.closePanel()
                MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }
                HubSurface {
                    anchors.centerIn: parent
                    width: Math.min(720, parent.width - 48)
                    height: Math.min(540, parent.height - 96)
                }
            }
        }
    }

    LazyLoader {
        active: ShellState.panel === "controlCenter"
        DotzControlCenter {}
    }

    LazyLoader {
        active: ShellState.panel === "launcher"
        DotzLauncher {}
    }
}
