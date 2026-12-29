import QtQuick
import qs.theme
import qs.components
import qs.services

// Drill-in Pro Bluetooth Manager:
//   - Device type glyphs derived from BlueZ Icon property
//   - Live Battery % badge when reported
//   - 8s Scan countdown bar, Pair/Connect/Disconnect, 2-click Forget
Column {
    id: pg

    property var host: null
    width: parent ? parent.width : 420
    spacing: 10

    property string confirmForgetMac: ""
    onConfirmForgetMacChanged: if (confirmForgetMac) confirmDisarm.restart()
    Timer { id: confirmDisarm; interval: 3500; onTriggered: pg.confirmForgetMac = "" }

    readonly property var connectedDevs: (Network.btDevices || []).filter(d => d.connected)
    readonly property var pairedDevs: (Network.btDevices || []).filter(d => !d.connected && d.paired)
    readonly property var nearbyDevs: (Network.btDevices || []).filter(d => !d.connected && !d.paired)

    function iconGlyph(iconName) {
        const s = String(iconName || "").toLowerCase()
        if (s.indexOf("head") >= 0 || s.indexOf("ear") >= 0 || s.indexOf("audio") >= 0) return "♪"
        if (s.indexOf("keyboard") >= 0) return "⌨"
        if (s.indexOf("mouse") >= 0) return "◉"
        if (s.indexOf("gaming") >= 0 || s.indexOf("joy") >= 0) return "⊞"
        if (s.indexOf("phone") >= 0) return "▯"
        return "◇"
    }

    Component.onCompleted: Network.refreshBt()

    // Header actions
    Row {
        width: parent.width; spacing: 6
        CcActionBtn {
            width: Math.floor((parent.width - 6) / 2); height: 28
            active: Network.btEnabled
            label: Network.btEnabled ? "BT POWER ON" : "BT POWER OFF"
            onClicked: Network.toggleBt()
        }
        CcActionBtn {
            width: Math.floor((parent.width - 6) / 2); height: 28
            busy: Network.btScanning
            enabledBtn: Network.btEnabled
            label: Network.btScanning ? ("SCANNING " + Network.btScanRemainingSec + "s") : "SCAN NEARBY"
            onClicked: Network.scanBt()
        }
    }

    // Scan countdown bar
    Rectangle {
        visible: Network.btScanning
        width: parent.width; height: 5; color: Theme.track
        Rectangle {
            height: parent.height
            width: parent.width * (Network.btScanRemainingSec / 8.0)
            color: Theme.cyan
            Behavior on width { NumberAnimation { duration: 950 } }
        }
    }

    // Inline error
    Rectangle {
        visible: Network.btError.length > 0
        width: parent.width; height: bErrTxt.implicitHeight + 12
        color: Qt.alpha(Theme.red, 0.22); border.color: Theme.red; border.width: 1
        Text {
            id: bErrTxt; anchors.fill: parent; anchors.margins: 6; wrapMode: Text.Wrap
            text: Network.btError; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10
        }
    }

    Text {
        visible: !Network.btAvailable || !Network.btEnabled
        width: parent.width; wrapMode: Text.Wrap
        text: !Network.btAvailable ? "Bluetooth service is offline or unavailable." : "Turn Bluetooth on to connect or scan for devices."
        color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
    }

    // Connected devices
    CcSectionCard {
        visible: Network.btEnabled && pg.connectedDevs.length > 0
        title: "CONNECTED (" + pg.connectedDevs.length + ")"
        titleColor: Theme.green

        Repeater {
            model: pg.connectedDevs
            Rectangle {
                id: cRow
                required property var modelData
                width: parent.width; height: 46
                color: Theme.surfaceDeep; border.color: Theme.green; border.width: 1.5

                Row {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 8; spacing: 8
                    Text { anchors.verticalCenter: parent.verticalCenter; text: pg.iconGlyph(cRow.modelData.icon); color: Theme.green; font.pixelSize: 16; width: 20; horizontalAlignment: Text.AlignHCenter }
                    Column {
                        width: Math.max(60, parent.width - 150)
                        anchors.verticalCenter: parent.verticalCenter; spacing: 1
                        Text { width: parent.width; text: cRow.modelData.name; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true; elide: Text.ElideRight; textFormat: Text.PlainText }
                        Text {
                            width: parent.width
                            text: "Connected" + (cRow.modelData.battery >= 0 ? (" · Battery " + cRow.modelData.battery + "%") : "")
                            color: Theme.green; font.family: Theme.uiMonoFamily; font.pixelSize: 9
                        }
                    }
                    CcActionBtn {
                        width: 70; height: 24; fontSize: 9; anchors.verticalCenter: parent.verticalCenter
                        busy: Network.btBusyMac === cRow.modelData.mac
                        label: "DISC"
                        onClicked: Network.toggleBtDevice(cRow.modelData.mac, true)
                    }
                    CcActionBtn {
                        width: 44; height: 24; fontSize: 9; anchors.verticalCenter: parent.verticalCenter
                        danger: pg.confirmForgetMac === cRow.modelData.mac
                        label: pg.confirmForgetMac === cRow.modelData.mac ? "SURE" : "×"
                        onClicked: {
                            if (pg.confirmForgetMac !== cRow.modelData.mac) { pg.confirmForgetMac = cRow.modelData.mac; return }
                            pg.confirmForgetMac = ""; Network.forgetBtDevice(cRow.modelData.mac)
                        }
                    }
                }
            }
        }
    }

    // Paired devices
    CcSectionCard {
        visible: Network.btEnabled && pg.pairedDevs.length > 0
        title: "PAIRED (" + pg.pairedDevs.length + ")"
        titleColor: Theme.gold

        Repeater {
            model: pg.pairedDevs
            Rectangle {
                id: pRow
                required property var modelData
                width: parent.width; height: 42
                color: Theme.surfaceDeep; border.color: Theme.gridLine; border.width: 1

                Row {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 8; spacing: 8
                    Text { anchors.verticalCenter: parent.verticalCenter; text: pg.iconGlyph(pRow.modelData.icon); color: Theme.cyan; font.pixelSize: 15; width: 20; horizontalAlignment: Text.AlignHCenter }
                    Text { width: Math.max(60, parent.width - 150); anchors.verticalCenter: parent.verticalCenter; text: pRow.modelData.name; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; elide: Text.ElideRight; textFormat: Text.PlainText }
                    CcActionBtn {
                        width: 70; height: 24; fontSize: 9; anchors.verticalCenter: parent.verticalCenter
                        busy: Network.btBusyMac === pRow.modelData.mac
                        label: Network.btBusyMac === pRow.modelData.mac ? "..." : "LINK"
                        onClicked: Network.toggleBtDevice(pRow.modelData.mac, false)
                    }
                    CcActionBtn {
                        width: 44; height: 24; fontSize: 9; anchors.verticalCenter: parent.verticalCenter
                        danger: pg.confirmForgetMac === pRow.modelData.mac
                        label: pg.confirmForgetMac === pRow.modelData.mac ? "SURE" : "×"
                        onClicked: {
                            if (pg.confirmForgetMac !== pRow.modelData.mac) { pg.confirmForgetMac = pRow.modelData.mac; return }
                            pg.confirmForgetMac = ""; Network.forgetBtDevice(pRow.modelData.mac)
                        }
                    }
                }
            }
        }
    }

    // Nearby unpaired devices
    CcSectionCard {
        visible: Network.btEnabled && (pg.nearbyDevs.length > 0 || pg.connectedDevs.length === 0 && pg.pairedDevs.length === 0)
        title: "NEARBY (" + pg.nearbyDevs.length + ")"
        titleColor: Theme.cyan

        Text {
            visible: pg.nearbyDevs.length === 0
            text: Network.btScanning ? "Searching for Bluetooth devices..." : "No nearby devices. Tap SCAN NEARBY."
            color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
        }

        Repeater {
            model: pg.nearbyDevs
            Rectangle {
                id: nRow
                required property var modelData
                width: parent.width; height: 40
                color: Theme.surfaceDeep; border.color: Theme.gridLine; border.width: 1

                Row {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 8; spacing: 8
                    Text { anchors.verticalCenter: parent.verticalCenter; text: pg.iconGlyph(nRow.modelData.icon); color: Theme.uiTextSub; font.pixelSize: 14; width: 20; horizontalAlignment: Text.AlignHCenter }
                    Text { width: Math.max(60, parent.width - 102); anchors.verticalCenter: parent.verticalCenter; text: nRow.modelData.name; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; elide: Text.ElideRight; textFormat: Text.PlainText }
                    CcActionBtn {
                        width: 66; height: 24; fontSize: 9; anchors.verticalCenter: parent.verticalCenter
                        busy: Network.btBusyMac === nRow.modelData.mac
                        label: Network.btBusyMac === nRow.modelData.mac ? "PAIR..." : "PAIR"
                        onClicked: Network.toggleBtDevice(nRow.modelData.mac, false)
                    }
                }
            }
        }
    }
}
