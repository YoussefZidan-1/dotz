import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

// Native Sonic Mania Connectivity & Quick Control Center (replaces nm-applet!).
// Lives inside Drawers.qml unified GPU surface -> 0 extra surfaces when idle!
Item {
    id: cc
    anchors.fill: parent

    property string tab: "wifi"     // "wifi" | "bluetooth"
    property string pwTarget: ""    // SSID currently prompting for password
    property bool entered: false

    Component.onCompleted: {
        Network.activePanel = true
        Network.refreshAll()
        enterTick.restart()
    }
    Component.onDestruction: Network.activePanel = false

    Timer { id: enterTick; interval: 16; onTriggered: cc.entered = true }

    // Click outside to close
    MouseArea {
        anchors.fill: parent
        onClicked: ShellState.closePanel()
    }

    Rectangle {
        id: card
        width: 392
        height: Math.min(parent.height - 96, 560)
        anchors.top: parent.top
        anchors.topMargin: Config.barReserveHeight + 8
        anchors.right: parent.right
        anchors.rightMargin: 18
        color: Theme.surfaceDark
        border.color: Theme.gold
        border.width: 2.5
        scale: cc.entered ? 1.0 : 0.92
        opacity: cc.entered ? 1.0 : 0.0
        transform: Translate {
            y: cc.entered ? 0 : -18
            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
        }
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        // Hard Mania offset shadow
        Rectangle { z: -1; x: 6; y: 6; width: parent.width; height: parent.height; color: Theme.ink }
        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 12

            // Header
            Item {
                width: parent.width; height: 28
                CutoutText {
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                    text: "CONTROL CENTER"
                    color: Theme.gold; outlineColor: Theme.ink; shadowColor: Theme.ink
                    outlineWidth: 2; shadowX: 1.5; shadowY: 2; shadowSteps: 1
                    font.family: Theme.titleFamily; font.pixelSize: 20
                }
                Text {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: Network.ipAddress || (Network.online ? "ONLINE" : "OFFLINE")
                    color: Network.online ? Theme.green : Theme.red
                    font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                }
            }

            // 6 Quick Toggles Grid (3x2)
            Grid {
                width: parent.width
                columns: 3
                spacing: 7
                Repeater {
                    model: [
                        { id: "wifi",  label: "WI-FI",     on: Network.wifiEnabled,      sub: Network.connectedSsid || (Network.wifiEnabled ? "On" : "Off") },
                        { id: "bt",    label: "BLUETOOTH", on: Network.btEnabled,        sub: Network.btConnectedCount > 0 ? (Network.btConnectedCount + " conn") : (Network.btEnabled ? "On" : "Off") },
                        { id: "air",   label: "AIRPLANE",  on: Network.airplaneMode,     sub: Network.airplaneMode ? "On" : "Off" },
                        { id: "night", label: "NIGHT",     on: Network.nightLightOn,     sub: Network.nightLightOn ? "4200K" : "Off" },
                        { id: "sync",  label: "OS SYNC",   on: ThemeEngine.enabled,      sub: ThemeEngine.enabled ? "Auto" : "Off" },
                        { id: "dnd",   label: "QUIET",     on: Notifs.dnd,               sub: Notifs.dnd ? "DND" : "All" }
                    ]
                    Rectangle {
                        id: tile
                        required property var modelData
                        width: (parent.width - 14) / 3
                        height: 46
                        color: modelData.on ? Theme.blue : Theme.surfaceDeep
                        border.color: modelData.on ? Theme.gold : (tm.containsMouse ? Theme.cyan : Theme.gridLine)
                        border.width: modelData.on ? 2 : 1.5
                        Column {
                            anchors.centerIn: parent; width: parent.width - 10; spacing: 1
                            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: tile.modelData.label; color: tile.modelData.on ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: tile.modelData.sub; color: tile.modelData.on ? Theme.white : Theme.textSub; font.family: Theme.uiMonoFamily; font.pixelSize: 9 }
                        }
                        MouseArea {
                            id: tm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const k = tile.modelData.id
                                if (k === "wifi") Network.toggleWifi()
                                else if (k === "bt") Network.toggleBt()
                                else if (k === "air") Network.toggleAirplane()
                                else if (k === "night") Network.toggleNightLight()
                                else if (k === "sync") ThemeEngine.setProp("enabled", !ThemeEngine.enabled, false)
                                else if (k === "dnd") Notifs.toggleDnd()
                            }
                        }
                    }
                }
            }

            // Volume & Brightness Sliders
            Column {
                width: parent.width; spacing: 7
                Row {
                    width: parent.width; spacing: 8
                    Text { width: 42; anchors.verticalCenter: parent.verticalCenter; text: "VOL"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                    Rectangle {
                        id: volBar
                        width: parent.width - 88; height: 14; anchors.verticalCenter: parent.verticalCenter
                        color: Theme.surfaceDeep; border.color: Theme.gridLine; border.width: 1
                        Rectangle { height: parent.height - 2; y: 1; x: 1; width: Math.max(0, (parent.width - 2) * Math.max(0, Math.min(1, Audio.volume))); color: Audio.muted ? Theme.red : Theme.gold }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onPressed: (m) => Audio.setVolume(Math.max(0, Math.min(1, m.x / width)))
                            onPositionChanged: (m) => { if (pressed) Audio.setVolume(Math.max(0, Math.min(1, m.x / width))) }
                        }
                    }
                    Text { width: 30; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: Math.round(Audio.volume * 100) + "%"; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                }
                Row {
                    visible: Brightness.available
                    width: parent.width; spacing: 8
                    Text { width: 42; anchors.verticalCenter: parent.verticalCenter; text: "BRT"; color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                    Rectangle {
                        width: parent.width - 88; height: 14; anchors.verticalCenter: parent.verticalCenter
                        color: Theme.surfaceDeep; border.color: Theme.gridLine; border.width: 1
                        Rectangle { height: parent.height - 2; y: 1; x: 1; width: Math.max(0, (parent.width - 2) * Math.max(0, Math.min(1, Brightness.percent))); color: Theme.cyan }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onPressed: (m) => Brightness.setPercent(Math.max(0.05, Math.min(1, m.x / width)))
                            onPositionChanged: (m) => { if (pressed) Brightness.setPercent(Math.max(0.05, Math.min(1, m.x / width))) }
                        }
                    }
                    Text { width: 30; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: Math.round(Brightness.percent * 100) + "%"; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.gridLine }

            // Tab Bar (WI-FI | BLUETOOTH) + Rescan button
            Item {
                width: parent.width; height: 28
                Row {
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                    ManiaButton { text: "WI-FI"; popOut: false; accent: cc.tab === "wifi"; quiet: cc.tab !== "wifi"; fontSize: 10; barHeight: 24; minWidth: 68; slant: 5; shadowSize: 1; onClicked: { cc.tab = "wifi"; Network.scanWifi(false) } }
                    ManiaButton { text: "BLUETOOTH"; popOut: false; accent: cc.tab === "bluetooth"; quiet: cc.tab !== "bluetooth"; fontSize: 10; barHeight: 24; minWidth: 88; slant: 5; shadowSize: 1; onClicked: { cc.tab = "bluetooth"; Network.refreshBt() } }
                }
                ManiaButton {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: (cc.tab === "wifi" ? (Network.wifiScanning ? "..." : "SCAN") : (Network.btScanning ? "..." : "SCAN"))
                    popOut: false; quiet: true; fontSize: 9; barHeight: 24; minWidth: 60; slant: 5; shadowSize: 1
                    onClicked: { if (cc.tab === "wifi") Network.scanWifi(true); else Network.scanBt() }
                }
            }

            // Error banner (Wi-Fi auth failure etc.)
            Text {
                visible: cc.tab === "wifi" && Network.wifiError.length > 0
                width: parent.width; wrapMode: Text.Wrap
                text: Network.wifiError
                color: Theme.red; font.family: Theme.uiMonoFamily; font.pixelSize: 10
            }

            // WI-FI LIST
            ListView {
                visible: cc.tab === "wifi"
                width: parent.width
                height: Math.max(120, card.height - 295)
                clip: true
                spacing: 5
                model: Network.networks
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: wRow
                    required property var modelData
                    readonly property bool askingPw: cc.pwTarget === modelData.ssid
                    width: ListView.view.width
                    height: askingPw ? 72 : 38
                    color: modelData.active ? Qt.alpha(Theme.blue, 0.45) : Theme.surfaceDeep
                    border.color: modelData.active ? Theme.gold : Theme.gridLine
                    border.width: modelData.active ? 1.5 : 1

                    Column {
                        anchors.fill: parent; anchors.margins: 7; spacing: 5
                        Item {
                            width: parent.width; height: 22
                            Row {
                                anchors.left: parent.left; anchors.right: actRow.left; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                                Text { text: wRow.modelData.signal >= 70 ? "▂▄▆█" : (wRow.modelData.signal >= 40 ? "▂▄▆" : "▂▄"); color: wRow.modelData.active ? Theme.gold : Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 9; anchors.verticalCenter: parent.verticalCenter }
                                Text { elide: Text.ElideRight; width: Math.max(60, parent.width - 68); text: wRow.modelData.ssid; color: wRow.modelData.active ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: wRow.modelData.active; anchors.verticalCenter: parent.verticalCenter }
                                Text { visible: wRow.modelData.security.length > 0 && wRow.modelData.security !== "--"; text: "🔒"; font.pixelSize: 9; anchors.verticalCenter: parent.verticalCenter }
                            }
                            Row {
                                id: actRow; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                                ManiaButton {
                                    visible: wRow.modelData.active
                                    text: "DISC"
                                    popOut: false; danger: true; fontSize: 8; barHeight: 20; minWidth: 48; slant: 4; shadowSize: 1
                                    onClicked: Network.disconnectWifi()
                                }
                                ManiaButton {
                                    visible: !wRow.modelData.active
                                    text: Network.connectingSsid === wRow.modelData.ssid ? "..." : "JOIN"
                                    popOut: false; accent: wRow.modelData.saved; quiet: !wRow.modelData.saved; fontSize: 8; barHeight: 20; minWidth: 48; slant: 4; shadowSize: 1
                                    onClicked: {
                                        if (wRow.modelData.saved || !wRow.modelData.security || wRow.modelData.security === "--") {
                                            Network.connectWifi(wRow.modelData.ssid, "")
                                        } else {
                                            cc.pwTarget = wRow.askingPw ? "" : wRow.modelData.ssid
                                        }
                                    }
                                }
                                ManiaButton {
                                    visible: wRow.modelData.saved && !wRow.modelData.active
                                    text: "✕"
                                    popOut: false; quiet: true; fontSize: 8; barHeight: 20; minWidth: 26; slant: 4; shadowSize: 1
                                    onClicked: Network.forgetWifi(wRow.modelData.ssid)
                                }
                            }
                        }

                        // Inline password prompt for new secured network
                        Row {
                            visible: wRow.askingPw
                            width: parent.width; spacing: 6
                            Rectangle {
                                width: parent.width - 70; height: 26; color: Theme.ink
                                border.color: pwInput.activeFocus ? Theme.gold : Theme.blue; border.width: 1
                                TextInput {
                                    id: pwInput
                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                    verticalAlignment: Text.AlignVCenter; echoMode: TextInput.Password
                                    color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                    onAccepted: { Network.connectWifi(wRow.modelData.ssid, text); cc.pwTarget = "" }
                                }
                            }
                            ManiaButton {
                                text: "OK"
                                popOut: false; accent: true; fontSize: 9; barHeight: 24; minWidth: 56; slant: 4; shadowSize: 1
                                onClicked: { Network.connectWifi(wRow.modelData.ssid, pwInput.text); cc.pwTarget = "" }
                            }
                        }
                    }
                }
            }

            // BLUETOOTH LIST
            ListView {
                visible: cc.tab === "bluetooth"
                width: parent.width
                height: Math.max(120, card.height - 295)
                clip: true
                spacing: 5
                model: Network.btDevices
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: bRow
                    required property var modelData
                    width: ListView.view.width
                    height: 38
                    color: modelData.connected ? Qt.alpha(Theme.blue, 0.45) : Theme.surfaceDeep
                    border.color: modelData.connected ? Theme.gold : Theme.gridLine
                    border.width: modelData.connected ? 1.5 : 1

                    Item {
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                        Column {
                            anchors.left: parent.left; anchors.right: btBtn.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                            Text { width: parent.width; elide: Text.ElideRight; text: bRow.modelData.name; color: bRow.modelData.connected ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: bRow.modelData.connected }
                            Text { text: bRow.modelData.connected ? "CONNECTED" : (bRow.modelData.paired ? "PAIRED" : bRow.modelData.mac); color: Theme.textSub; font.family: Theme.uiMonoFamily; font.pixelSize: 8 }
                        }
                        ManiaButton {
                            id: btBtn; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            text: Network.btBusyMac === bRow.modelData.mac ? "..." : (bRow.modelData.connected ? "DROP" : "PAIR")
                            popOut: false; accent: !bRow.modelData.connected; danger: bRow.modelData.connected
                            fontSize: 8; barHeight: 22; minWidth: 54; slant: 4; shadowSize: 1
                            onClicked: Network.toggleBtDevice(bRow.modelData.mac, bRow.modelData.connected)
                        }
                    }
                }
            }
        }
    }
}
