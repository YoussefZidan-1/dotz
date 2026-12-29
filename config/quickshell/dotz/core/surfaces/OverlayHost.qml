import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.core.kit

// Skin-neutral unified overlay surface powered by core/kit & Theme.* tokens.
// Hosts OSD, toast notifications, notification center, media popup, power menu,
// and alarm ring in ONE lazy PanelWindow with click-through Region masking.
// Reusable by any UI plugin with zero dependency on qs.modules!
PanelWindow {
    id: win

    property bool showOsd: ShellState.osdVisible
    property bool showNotifs: Notifs.activeModel.count > 0
    property bool showNotifCenter: ShellState.panel === "notifications"
    property bool showMediaPopup: ShellState.panel === "mediaPopup"
    property bool showPower: ShellState.panel === "power"
    property bool showAlarm: Alarms.ringing

    readonly property bool modalOpen: win.showNotifCenter || win.showMediaPopup || win.showPower

    screen: ShellState.overlayScreen()
    anchors { top: true; left: true; right: true; bottom: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-core-overlays"
    WlrLayershell.keyboardFocus: (win.modalOpen || win.showAlarm) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: win.modalOpen ? fullRegion : passiveRegion

    Region { id: fullRegion; item: rootArea }
    Region {
        id: passiveRegion
        Region { item: toastCol.visible ? toastCol : emptyHit }
        Region { item: alarmCard.visible ? alarmCard : emptyHit }
    }

    Item {
        id: rootArea
        anchors.fill: parent
        focus: win.modalOpen || win.showAlarm
        Keys.onEscapePressed: {
            if (win.showAlarm) Alarms.stopRinging()
            else if (win.modalOpen) ShellState.closePanel()
        }

        Item { id: emptyHit; x: 0; y: 0; width: 0; height: 0 }

        // Scrim for modal overlays
        Rectangle {
            visible: win.modalOpen
            anchors.fill: parent
            color: Qt.alpha(Theme.scrim, 0.48)
            MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }
        }

        // ---- OSD Pill ----
        DotzPanel {
            visible: win.showOsd
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Config.osdBottomMargin
            anchors.horizontalCenter: parent.horizontalCenter
            width: 248
            height: 54
            padding: 12

            Column {
                anchors.fill: parent
                spacing: 6
                Item {
                    width: parent.width; height: 16
                    Text {
                        anchors.left: parent.left
                        text: String(ShellState.osdKind || "VOLUME").toUpperCase()
                        color: Theme.uiText
                        font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                    }
                    Text {
                        anchors.right: parent.right
                        text: ShellState.osdKind === "layout"
                            ? String(ShellState.osdNote || "")
                            : (Math.round(Math.max(0, Math.min(1, Number(ShellState.osdValue) || 0)) * 100) + "%")
                        color: Theme.secondary
                        font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                    }
                }
                Rectangle {
                    visible: ShellState.osdKind !== "layout"
                    width: parent.width; height: 8; radius: 4
                    color: Theme.track
                    Rectangle {
                        height: parent.height; radius: 4
                        width: Math.max(0, parent.width * Math.max(0, Math.min(1, Number(ShellState.osdValue) || 0)))
                        color: Theme.accent
                    }
                }
            }
        }

        // ---- Toast Stack ----
        Column {
            id: toastCol
            visible: win.showNotifs
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: Config.notifTopMargin
            anchors.rightMargin: Config.notifRightMargin
            width: 320
            spacing: 8

            Repeater {
                model: Notifs.activeModel
                DotzPanel {
                    id: tCard
                    required property int uid
                    required property bool isMock
                    required property string appName
                    required property string summary
                    required property string body
                    required property int expireMs
                    property real remainingMs: Math.max(2000, expireMs)
                    onSummaryChanged: remainingMs = Math.max(2000, expireMs)
                    onBodyChanged: remainingMs = Math.max(2000, expireMs)
                    onExpireMsChanged: remainingMs = Math.max(2000, expireMs)
                    readonly property real ttl: Math.max(0, Math.min(1, remainingMs / Math.max(2000, expireMs)))
                    width: toastCol.width
                    height: tCol.implicitHeight + 24
                    padding: 10

                    HoverHandler { id: cardHover }

                    Timer {
                        id: cardTtlTimer
                        interval: 50
                        repeat: true
                        running: !cardHover.hovered
                        onTriggered: {
                            tCard.remainingMs = Math.max(0, tCard.remainingMs - 50)
                            if (tCard.remainingMs <= 0) {
                                cardTtlTimer.stop()
                                Notifs.expire(tCard.uid, tCard.isMock)
                            }
                        }
                    }

                    Column {
                        id: tCol
                        width: parent.width
                        spacing: 3
                        Text { width: parent.width; elide: Text.ElideRight; text: tCard.appName || "Notification"; color: Theme.secondary; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true; textFormat: Text.PlainText }
                        Text { width: parent.width; elide: Text.ElideRight; text: tCard.summary || ""; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true; textFormat: Text.PlainText }
                        Text { visible: tCard.body.length > 0; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; text: tCard.body; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; textFormat: Text.PlainText }
                    }
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: -4
                        height: 2
                        color: Qt.alpha(Theme.track, 0.7)
                        Rectangle {
                            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                            width: parent.width * tCard.ttl
                            color: cardHover.hovered ? Theme.info : Theme.accent
                        }
                    }
                    MouseArea { anchors.fill: parent; onClicked: Notifs.dismiss(tCard.uid, tCard.isMock) }
                }
            }
        }

        // ---- Alarm Ring ----
        DotzPanel {
            id: alarmCard
            visible: win.showAlarm
            anchors.top: parent.top
            anchors.topMargin: Config.alarmTopMargin
            anchors.horizontalCenter: parent.horizontalCenter
            width: 360
            height: 112
            padding: 16

            Column {
                anchors.fill: parent
                spacing: 10
                Row {
                    width: parent.width
                    spacing: 10
                    DotzBadge { text: "ALARM"; tone: "warning"; anchors.verticalCenter: parent.verticalCenter }
                    Text {
                        text: (Alarms.ringLabel || "Alarm!") + "  ·  " + (Alarms.ringTime || Time.timeDisplay)
                        color: Theme.uiText
                        font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
                        elide: Text.ElideRight
                        width: Math.max(80, parent.width - 80)
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                    }
                }
                Row {
                    spacing: 8
                    DotzButton { text: "Snooze 5m"; compact: true; onClicked: Alarms.snooze(5) }
                    DotzButton { text: "Dismiss"; compact: true; variant: "danger"; onClicked: Alarms.stopRinging() }
                }
            }
        }

        // ---- Notification Center ----
        DotzPanel {
            visible: win.showNotifCenter
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 52
            anchors.rightMargin: 16
            width: Math.min(380, parent.width - 32)
            height: Math.min(480, parent.height - 96)
            padding: 14

            Column {
                anchors.fill: parent
                spacing: 10
                Item {
                    width: parent.width; height: 28
                    Text {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        text: "Notifications (" + Notifs.historyModel.count + ")"
                        color: Theme.uiText
                        font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true
                    }
                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                        DotzButton { text: Notifs.dnd ? "DND On" : "DND"; compact: true; variant: Notifs.dnd ? "primary" : "ghost"; onClicked: Notifs.toggleDnd() }
                        DotzButton { text: "Clear"; compact: true; variant: "ghost"; onClicked: Notifs.clearHistory() }
                        DotzButton { text: "×"; compact: true; variant: "ghost"; onClicked: ShellState.closePanel() }
                    }
                }
                ListView {
                    width: parent.width
                    height: Math.max(80, parent.height - 38)
                    clip: true
                    spacing: 6
                    model: Notifs.historyModel
                    delegate: DotzCard {
                        id: hRow
                        required property int uid
                        required property string appName
                        required property string summary
                        required property string body
                        required property string timestamp
                        width: ListView.view ? ListView.view.width : 300
                        padding: 10
                        Column {
                            width: parent.width; spacing: 2
                            Text { width: parent.width; elide: Text.ElideRight; text: hRow.appName + "  ·  " + hRow.timestamp; color: Theme.secondary; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true; textFormat: Text.PlainText }
                            Text { width: parent.width; elide: Text.ElideRight; text: hRow.summary; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true; textFormat: Text.PlainText }
                            Text { visible: hRow.body.length > 0; width: parent.width; elide: Text.ElideRight; text: hRow.body; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; textFormat: Text.PlainText }
                        }
                    }
                }
            }
        }

        // ---- Media Popup ----
        DotzPanel {
            visible: win.showMediaPopup
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 52
            anchors.rightMargin: 16
            width: 340
            height: Math.min(parent.height - 96, Math.max(120, mediaView.implicitHeight + 28))
            padding: 14

            Flickable {
                anchors.fill: parent
                contentWidth: width
                contentHeight: mediaView.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                MediaView {
                    id: mediaView
                    width: parent.width
                }
            }
        }

        // ---- Power Menu ----
        DotzPanel {
            visible: win.showPower
            anchors.centerIn: parent
            width: 300
            height: pCol.implicitHeight + 36
            padding: 18

            Column {
                id: pCol
                width: parent.width
                spacing: 8
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Session & Power"
                    color: Theme.uiText
                    font.family: Theme.uiMonoFamily; font.pixelSize: 15; font.bold: true
                }
                DotzButton { width: parent.width; text: "Lock Screen"; compact: true; onClicked: { ShellState.closePanel(); ShellState.lockScreen() } }
                DotzButton { width: parent.width; text: "Suspend"; compact: true; onClicked: { ShellState.closePanel(); ShellState.runPowerAction("suspend", "SUSPEND") } }
                DotzButton { width: parent.width; text: "Log Out"; compact: true; onClicked: { ShellState.closePanel(); ShellState.exitSession() } }
                DotzButton { width: parent.width; text: "Reboot"; compact: true; variant: "primary"; onClicked: { ShellState.closePanel(); ShellState.runPowerAction("reboot", "REBOOT") } }
                DotzButton { width: parent.width; text: "Power Off"; compact: true; variant: "danger"; onClicked: { ShellState.closePanel(); ShellState.runPowerAction("poweroff", "POWER OFF") } }
                DotzButton { width: parent.width; text: "Cancel"; compact: true; variant: "ghost"; onClicked: ShellState.closePanel() }
            }
        }
    }
}
