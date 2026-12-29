import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

// Focused Notifications settings: DND, Muted Apps manager, toast sizing, and safe cleanup.
Item {
    id: tabRoot
    required property var host
    width: parent ? parent.width : 600
    implicitHeight: innerSlide.height
    height: implicitHeight

    readonly property var mutedAppKeys: {
        const m = Notifs.mutedApps || ({})
        return Object.keys(m).filter(k => !!m[k]).sort()
    }

    ManiaSlideItem {
        id: innerSlide
        visible: true
        width: tabRoot.width
        height: alCol.implicitHeight
        token: tabRoot.host.pageToken
        active: tabRoot.host.visible && tabRoot.visible
        delay: 10

        Column {
            id: alCol
            width: parent.width
            spacing: 14

            PageHeader {
                title: "Notifications"
                subtitle: "Manage Do Not Disturb, muted apps, toast positioning, and saved history."
                statusText: Notifs.dnd ? "DND ON" : "ACTIVE"
                statusColor: Notifs.dnd ? Theme.gold : Theme.green

                ManiaButton {
                    text: "Test Alert"
                    accent: true; popOut: false; fontSize: 10; barHeight: 26; minWidth: 88
                    slant: Theme.chromeIsSlanted ? 4 : 0; shadowSize: 1
                    onClicked: Notifs.pushTest("SETTINGS", "Looking Good!", "Live notification preview from dotz Settings.", 1)
                }
            }

            // 1) BEHAVIOR & MUTED APPS
            SettingCard {
                title: "BEHAVIOR"
                subtitle: "Control popups and silence noisy apps."
                titleColor: Theme.gold

                SettingRow {
                    title: "Do Not Disturb"
                    desc: "Hide popup banners while continuing to save alerts in Notification Center."
                    rowId: "notif_dnd"
                    highlighted: tabRoot.host.highlightRowId === "notif_dnd"
                    TogglePill {
                        checked: Notifs.dnd
                        onToggled: { Notifs.toggleDnd(); tabRoot.host.flashSaved() }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Notification Timer"
                    desc: "How long toast alerts stay on screen before auto-dismissing (hover pauses the timer)."
                    rowId: "notif_timeout"
                    highlighted: tabRoot.host.highlightRowId === "notif_timeout"
                    Stepper {
                        value: Config.notifTimeoutSec
                        step: 1
                        minVal: 2
                        maxVal: 30
                        suffix: " s"
                        onStepped: (v) => tabRoot.host.setCfg("notifications.timeoutSec", Math.round(v))
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                Column {
                    width: parent.width
                    spacing: 8
                    SettingRow {
                        title: "Muted Apps"
                        desc: tabRoot.mutedAppKeys.length > 0
                            ? "Click any muted app below to allow its alerts again."
                            : "No apps are muted right now. You can mute apps from Notification Center."
                        rowId: "notif_muted_apps"
                        highlighted: tabRoot.host.highlightRowId === "notif_muted_apps"
                    }
                    Flow {
                        visible: tabRoot.mutedAppKeys.length > 0
                        width: parent.width
                        spacing: 8
                        Repeater {
                            model: tabRoot.mutedAppKeys
                            Rectangle {
                                id: mChip
                                required property string modelData
                                width: mRow.implicitWidth + 16; height: 26
                                radius: Theme.chromeIsSlanted ? 0 : 13
                                color: Theme.surfaceDeep
                                border.color: mMouse.containsMouse ? Theme.gold : Theme.gridLine
                                border.width: 1
                                Row {
                                    id: mRow; anchors.centerIn: parent; spacing: 6
                                    Text {
                                        text: mChip.modelData
                                        color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true
                                        textFormat: Text.PlainText
                                    }
                                    Text {
                                        text: "✕"
                                        color: mMouse.containsMouse ? Theme.gold : Theme.uiTextSub
                                        font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                                    }
                                }
                                MouseArea {
                                    id: mMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { Notifs.toggleMuteApp(mChip.modelData); tabRoot.host.flashSaved() }
                                }
                            }
                        }
                    }
                }
            }

            // 2) POSITION & SIZE
            SettingCard {
                title: "POSITION & SIZE"
                subtitle: "Toast card dimensions and screen offsets."
                titleColor: Theme.cyan
                rowId: "notif_size"
                highlighted: tabRoot.host.highlightRowId === "notif_size"

                SettingRow {
                    title: "Notification Width"
                    desc: "Horizontal width of incoming toast cards."
                    Stepper { value: Config.notifWidth; step: 20; minVal: 300; maxVal: 580; suffix: " px"; onStepped: (v) => tabRoot.host.setCfg("notifications.width", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Distance From Top"
                    desc: "Vertical gap between the top edge and notification toasts."
                    Stepper { value: Config.notifTopMargin; step: 4; minVal: 56; maxVal: 180; suffix: " px"; onStepped: (v) => tabRoot.host.setCfg("notifications.topMargin", Math.round(v)) }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
                SettingRow {
                    title: "Volume / Brightness Bar Offset"
                    desc: "Distance above the bottom edge for OSD popup bars."
                    Stepper { value: Config.osdBottomMargin; step: 6; minVal: 20; maxVal: 180; suffix: " px"; onStepped: (v) => tabRoot.host.setCfg("osd.bottomMargin", Math.round(v)) }
                }
            }

            // 3) HISTORY CLEANUP
            SettingCard {
                title: "HISTORY CLEANUP"
                subtitle: "Remove stored notifications from disk."
                titleColor: Theme.red

                SettingRow {
                    title: "Clear Notification History"
                    desc: Notifs.historyModel.count + " saved notifications stored on disk."
                    rowId: "notif_clear"
                    highlighted: tabRoot.host.highlightRowId === "notif_clear"
                    ConfirmButton {
                        text: "Clear All History"
                        confirmText: "Click Again to Clear"
                        onConfirmed: { Notifs.clearHistory(); tabRoot.host.flashSaved() }
                    }
                }
            }
        }
    }
}
