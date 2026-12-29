import QtQuick
import qs.theme
import qs.components
import qs.services

// Drill-in Power, Profiles, Keep-Awake & Battery Health page:
//   - powerprofilesctl selector (auto-hides gracefully if unavailable)
//   - Keep-Awake (Caffeine) timed selector with live countdown
//   - Battery Health / Wattage / Cycles / Time Remaining from /sys/class/power_supply/BAT*
//   - Session actions with 2-click inline confirm on destructive actions
Column {
    id: pg

    property var host: null
    width: parent ? parent.width : 420
    spacing: 10

    property string confirmAction: ""
    onConfirmActionChanged: if (confirmAction) confirmDisarm.restart()
    Timer { id: confirmDisarm; interval: 3500; onTriggered: pg.confirmAction = "" }

    Component.onCompleted: Power.refresh()

    // Power Profiles
    CcSectionCard {
        title: "POWER PROFILE"
        titleColor: Theme.gold

        Text {
            visible: !Power.profilesAvailable
            width: parent.width; wrapMode: Text.Wrap
            text: "Install power-profiles-daemon (powerprofilesctl) to switch CPU power profiles."
            color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
        }

        Row {
            visible: Power.profilesAvailable
            width: parent.width; spacing: 6
            readonly property real bw: Math.floor((width - (Power.availableProfiles.length - 1) * 6) / Math.max(1, Power.availableProfiles.length))
            Repeater {
                model: Power.availableProfiles
                CcActionBtn {
                    required property string modelData
                    width: parent.bw; height: 34; fontSize: 10
                    active: Power.activeProfile === modelData
                    label: Power.profileLabel(modelData).toUpperCase()
                    onClicked: Power.setProfile(modelData)
                }
            }
        }
    }

    // Keep Awake (Caffeine)
    CcSectionCard {
        title: "KEEP AWAKE (CAFFEINE)"
        titleColor: Theme.cyan

        Row {
            width: parent.width; spacing: 6
            readonly property var opts: [
                { l: "OFF", m: 0 },
                { l: "15M", m: 15 },
                { l: "30M", m: 30 },
                { l: "1H",  m: 60 },
                { l: "ON",  m: -1 }
            ]
            readonly property real bw: Math.floor((width - 24) / 5)
            Repeater {
                model: parent.opts
                CcActionBtn {
                    required property var modelData
                    width: parent.bw; height: 28; fontSize: 9
                    active: Power.caffeineMode === modelData.m
                    label: modelData.l
                    onClicked: Power.setCaffeineMinutes(modelData.m)
                }
            }
        }

        Text {
            visible: Power.caffeineActive
            text: "Active via systemd-inhibit · Remaining: " + Power.caffeineRemainingText
            color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
        }
    }

    // Battery Health Card
    CcSectionCard {
        visible: Power.hasBattery
        title: "BATTERY HEALTH"
        titleColor: Power.charging ? Theme.green : Theme.gold

        Item {
            width: parent.width; height: 20
            Text {
                anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                text: Power.percentage + "%  ·  " + Power.statusText
                color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 12; font.bold: true
            }
            Text {
                visible: Power.timeRemainingText.length > 0
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                text: Power.timeRemainingText
                color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
            }
        }

        Rectangle {
            width: parent.width; height: 10; color: Theme.track; border.color: Theme.ink; border.width: 1
            Rectangle {
                height: parent.height - 2; x: 1; y: 1
                width: Math.max(0, (parent.width - 2) * (Math.max(0, Math.min(100, Power.percentage)) / 100.0))
                color: Power.charging ? Theme.green : (Power.percentage <= 20 ? Theme.red : Theme.gold)
            }
        }

        Flow {
            width: parent.width; spacing: 12
            Text {
                visible: Power.powerWatts > 0
                text: "DRAW: " + Power.powerWatts.toFixed(1) + " W"
                color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
            }
            Text {
                visible: Power.healthPct >= 0
                text: "HEALTH: " + Power.healthPct + "%"
                color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
            }
            Text {
                visible: Power.cycleCount >= 0
                text: "CYCLES: " + Power.cycleCount
                color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
            }
        }
    }

    // Session Actions
    CcSectionCard {
        title: "SESSION"
        titleColor: Theme.red

        Grid {
            width: parent.width; columns: 2; columnSpacing: 6; rowSpacing: 6
            readonly property real bw: Math.floor((width - 6) / 2)

            CcActionBtn {
                width: parent.bw; height: 30; fontSize: 10; label: "LOCK"
                onClicked: { ShellState.closePanel(); ShellState.lockScreen() }
            }
            CcActionBtn {
                width: parent.bw; height: 30; fontSize: 10; label: "SUSPEND"
                onClicked: { ShellState.closePanel(); ShellState.runPowerAction("suspend", "SUSPEND") }
            }
            CcActionBtn {
                width: parent.bw; height: 30; fontSize: 10
                danger: pg.confirmAction === "logout"
                label: pg.confirmAction === "logout" ? "CONFIRM LOG OUT" : "LOG OUT"
                onClicked: {
                    if (pg.confirmAction !== "logout") { pg.confirmAction = "logout"; return }
                    pg.confirmAction = ""; ShellState.closePanel(); ShellState.exitSession()
                }
            }
            CcActionBtn {
                width: parent.bw; height: 30; fontSize: 10
                danger: pg.confirmAction === "reboot"
                label: pg.confirmAction === "reboot" ? "CONFIRM REBOOT" : "REBOOT"
                onClicked: {
                    if (pg.confirmAction !== "reboot") { pg.confirmAction = "reboot"; return }
                    pg.confirmAction = ""; ShellState.closePanel(); ShellState.runPowerAction("reboot", "REBOOT")
                }
            }
        }

        CcActionBtn {
            width: parent.width; height: 32; fontSize: 10
            danger: pg.confirmAction === "poweroff"
            label: pg.confirmAction === "poweroff" ? "CONFIRM POWER OFF" : "POWER OFF"
            onClicked: {
                if (pg.confirmAction !== "poweroff") { pg.confirmAction = "poweroff"; return }
                pg.confirmAction = ""; ShellState.closePanel(); ShellState.runPowerAction("poweroff", "POWER OFF")
            }
        }
    }
}
