import QtQuick
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

// Unified right-end utility dock: SystemTray icons + Volume/Mute + Notification Bell.
Slant {
    id: utilityDock
    property bool hasTray: false
    property bool showControl: true
    property bool showVolume: true
    property bool showNotifs: true
    property var hoveredTrayKeys: ({})
    readonly property bool hovered: Object.keys(hoveredTrayKeys).length > 0 || recMouse.containsMouse || volMouse.containsMouse || bellMouse.containsMouse

    function setTrayHover(key, on) {
        const next = Object.assign({}, hoveredTrayKeys)
        if (on) next[key] = true
        else delete next[key]
        hoveredTrayKeys = next
    }

    signal trayClicked(var item, real screenX, real screenY)

    width: dockRow.implicitWidth + 40
    height: 34
    slant: 10
    fill: Theme.ink
    borderColor: hovered ? Theme.gold : Theme.ink
    borderWidth: hovered ? 1.5 : 0
    shadowVisible: true
    shadowColor: hovered ? Theme.crimson : (Audio.muted ? Theme.red : Theme.blue)
    shadowX: 4
    shadowY: 4
    padLeft: 10
    padRight: 10

    Behavior on shadowColor { ColorAnimation { duration: 130 } }

    Row {
        id: dockRow
        anchors.centerIn: parent
        spacing: 9

        // System tray icons (WiFi, USB, Bluetooth, etc.)
        Repeater {
            model: SystemTray.items ? SystemTray.items.values : []
            Item {
                id: trayItem
                required property var modelData
                width: 22
                required property int index
                readonly property string hoverKey: String(trayItem.modelData.id || trayItem.modelData.title || index)
                Component.onDestruction: utilityDock.setTrayHover(hoverKey, false)
                height: 26
                anchors.verticalCenter: parent.verticalCenter

                IconImage {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: trayMouse.containsMouse ? -3 : 0
                    scale: trayMouse.containsMouse ? 1.18 : 1.0
                    source: trayItem.modelData.icon
                    implicitSize: 18
                    Behavior on anchors.verticalCenterOffset { SpringAnimation { spring: 6.0; damping: 0.34 } }
                    Behavior on scale { SpringAnimation { spring: 5.8; damping: 0.32 } }
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: -1
                    width: trayMouse.containsMouse ? 14 : 0
                    height: 2.5
                    color: Theme.gold
                    Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    id: trayMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onEntered: utilityDock.setTrayHover(trayItem.hoverKey, true)
                    onExited: utilityDock.setTrayHover(trayItem.hoverKey, false)
                    onClicked: (m) => {
                        const item = trayItem.modelData
                        const pt = trayMouse.mapToItem(null, trayMouse.width / 2, trayMouse.height + 6)
                        if (m.button === Qt.LeftButton || m.button === Qt.RightButton) {
                            if (item.hasMenu) utilityDock.trayClicked(item, pt.x, pt.y)
                            else item.activate()
                        } else if (m.button === Qt.MiddleButton) {
                            item.secondaryActivate()
                        }
                    }
                }
            }
        }

        // Subtle divider between tray icons and mute icon
        Rectangle {
            visible: utilityDock.hasTray && (utilityDock.showControl || utilityDock.showVolume || utilityDock.showNotifs)
            width: 2
            height: 16
            color: Theme.ringSlate
            opacity: 0.7
            anchors.verticalCenter: parent.verticalCenter
        }

        // Live Recording pill button inside the tray dock (left-click stop, right-click pause/resume)
        Item {
            id: recWrap
            visible: Screenshot.recording
            width: recRow.implicitWidth + 12
            height: 24
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                anchors.fill: parent
                radius: 4
                color: Screenshot.recordingPaused ? Theme.goldDeep : Theme.red
                border.color: recMouse.containsMouse ? Theme.gold : Theme.ink
                border.width: 1.5
            }

            Row {
                id: recRow
                anchors.centerIn: parent
                spacing: 5

                Rectangle {
                    width: 7; height: 7; radius: 3.5
                    color: Screenshot.recordingPaused ? Theme.ink : Theme.white
                    anchors.verticalCenter: parent.verticalCenter
                    SequentialAnimation on opacity {
                        running: Screenshot.recording && !Screenshot.recordingPaused && !Config.reducedMotion
                        loops: Animation.Infinite
                        NumberAnimation { from: 1.0; to: 0.25; duration: 600; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.25; to: 1.0; duration: 600; easing.type: Easing.InOutSine }
                    }
                }

                Text {
                    text: (Screenshot.recordingPaused ? "II " : "") + Screenshot.recordingTimeText
                    color: Screenshot.recordingPaused ? Theme.ink : Theme.white
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 10
                    font.bold: true
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                }
            }

            MouseArea {
                id: recMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (m) => {
                    if (m.button === Qt.RightButton) Screenshot.togglePauseRecording()
                    else Screenshot.toggleRecording()
                }
            }
        }

        // Crisp 16-bit pixel Control Center icon (matches speaker & bell sprites!)
        Item {
            id: netWrap
            visible: utilityDock.showControl
            width: 26
            height: 26
            anchors.verticalCenter: parent.verticalCenter

            PixelIcon {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: (netMouse.containsMouse || ShellState.panel === "controlCenter") ? -3 : 0
                scale: netMouse.containsMouse ? 1.16 : 1.0
                kind: "control"
                size: 22
                Behavior on anchors.verticalCenterOffset { SpringAnimation { spring: 6.0; damping: 0.34 } }
                Behavior on scale { SpringAnimation { spring: 6.0; damping: 0.32 } }
            }

            Rectangle {
                visible: !Network.online
                anchors.right: parent.right; anchors.top: parent.top
                anchors.rightMargin: -2; anchors.topMargin: -1
                width: 7; height: 7; radius: 3.5
                color: Theme.red; border.color: Theme.ink; border.width: 1.2
            }

            Rectangle {
                visible: Network.online && Network.btConnectedCount > 0
                anchors.right: parent.right; anchors.top: parent.top
                anchors.rightMargin: -2; anchors.topMargin: -1
                width: 7; height: 7; radius: 3.5
                color: Theme.cyan; border.color: Theme.ink; border.width: 1.2
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom; anchors.bottomMargin: -1
                width: (netMouse.containsMouse || ShellState.panel === "controlCenter") ? 16 : 0
                height: 2.5
                color: Theme.gold
                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                id: netMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: ShellState.togglePanel("controlCenter")
            }
        }

        // Crisp pixel speaker / mute icon (click = mute, wheel = volume)
        Item {
            id: volWrap
            visible: utilityDock.showVolume
            width: 26
            height: 26
            anchors.verticalCenter: parent.verticalCenter

            PixelIcon {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: (volMouse.containsMouse || Audio.muted) ? -3 : 0
                scale: volMouse.containsMouse ? 1.16 : 1.0
                kind: Audio.muted ? "muted" : "speaker"
                size: 22
                level: Audio.volume
                color: Audio.muted ? Theme.red : Theme.gold
                accentColor: Audio.muted ? Theme.crimson : Theme.goldDeep

                Behavior on anchors.verticalCenterOffset { SpringAnimation { spring: 6.0; damping: 0.34 } }
                Behavior on scale { SpringAnimation { spring: 6.0; damping: 0.32 } }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: -1
                width: volMouse.containsMouse ? 16 : 0
                height: 2.5
                color: Audio.muted ? Theme.red : Theme.gold
                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                id: volMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Audio.toggleMute()
                onWheel: (w) => {
                    Audio.nudge(w.angleDelta.y > 0 ? 0.05 : -0.05)
                    w.accepted = true
                }
            }
        }

        // Notification Center bell icon + unread badge
        Item {
            id: bellWrap
            visible: utilityDock.showNotifs
            width: 26
            height: 26
            anchors.verticalCenter: parent.verticalCenter

            PixelIcon {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: (bellMouse.containsMouse || ShellState.panel === "notifications") ? -3 : 0
                scale: bellMouse.containsMouse ? 1.16 : 1.0
                kind: "bell"
                size: 21
                color: Notifs.dnd ? Theme.red : ((ShellState.panel === "notifications" || Notifs.unreadCount > 0) ? Theme.gold : Theme.white)
                accentColor: Notifs.dnd ? Theme.crimson : Theme.goldDeep

                Behavior on anchors.verticalCenterOffset { SpringAnimation { spring: 6.0; damping: 0.34 } }
                Behavior on scale { SpringAnimation { spring: 6.0; damping: 0.32 } }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: -1
                width: (bellMouse.containsMouse || ShellState.panel === "notifications") ? 16 : 0
                height: 2.5
                color: Theme.gold
                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            }

            Rectangle {
                visible: Notifs.unreadCount > 0
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.rightMargin: -4
                anchors.topMargin: -4
                width: Math.max(14, unreadLbl.implicitWidth + 6)
                height: 14
                radius: 7
                color: Theme.red
                border.color: Theme.ink
                border.width: 1.5

                Text {
                    id: unreadLbl
                    anchors.centerIn: parent
                    text: Notifs.unreadCount > 9 ? "9+" : String(Notifs.unreadCount)
                    color: Theme.white
                    font.family: Theme.monoFamily
                    font.pixelSize: 10
                }
            }

            MouseArea {
                id: bellMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (m) => {
                    if (m.button === Qt.MiddleButton) Notifs.toggleDnd()
                    else if (m.button === Qt.RightButton) Notifs.markAllRead()
                    else ShellState.togglePanel("notifications")
                }
            }
        }
    }

    // Compact hover tooltip for dock utility icons (non-interactive)
    Rectangle {
        readonly property string tipText: recMouse.containsMouse
            ? ((Screenshot.recordingPaused ? "PAUSED " : "REC ") + Screenshot.recordingTimeText + " · L-STOP / R-PAUSE")
            : (netMouse.containsMouse
                ? (Network.online ? ("NET · " + (Network.connectedSsid || "ONLINE")) : "OFFLINE")
                : (volMouse.containsMouse
                    ? (Audio.muted ? "MUTED · CLICK UNMUTE" : ("VOL " + Math.round(Audio.shown * 100) + "%"))
                    : (bellMouse.containsMouse
                        ? (Notifs.dnd ? "DND ON · MID-CLICK OFF" : (Notifs.unreadCount + " UNREAD · MID DND"))
                        : "")))
        visible: tipText.length > 0
        z: 30
        anchors.top: parent.bottom
        anchors.topMargin: 8
        anchors.horizontalCenter: parent.horizontalCenter
        width: tipLbl.implicitWidth + 14
        height: 20
        color: Theme.ink
        border.color: Theme.gold
        border.width: 1.5

        Text {
            id: tipLbl
            anchors.centerIn: parent
            text: parent.tipText
            color: Theme.gold
            font.family: Theme.uiMonoFamily
            font.pixelSize: 9
            font.bold: true
            textFormat: Text.PlainText
        }
    }
}
