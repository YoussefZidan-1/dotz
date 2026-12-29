import QtQuick
import qs.theme
import qs.components
import qs.services

// Drill-in Pro Wi-Fi Manager:
//   - Connected hero card (Band, Freq, Rate, IPv4 copy, Gateway, DNS, QR Share, Disconnect, 2-click Forget by UUID)
//   - Inline Hidden SSID connect form (password piped via stdin)
//   - Available & Saved networks list with inline password prompt + show/hide toggle
Column {
    id: pg

    property var host: null
    width: parent ? parent.width : 420
    spacing: 10

    property string pwTarget: ""
    property bool showPw: false
    property bool hiddenOpen: false
    property string hiddenSec: "wpa"
    property bool showHiddenPw: false
    property string confirmForgetId: ""
    onConfirmForgetIdChanged: if (confirmForgetId) confirmDisarm.restart()
    Timer { id: confirmDisarm; interval: 3500; onTriggered: pg.confirmForgetId = "" }
    property string qrPath: ""
    property string qrError: ""
    property bool qrLoading: false

    function handleEscape() {
        if (pg.qrPath.length > 0 || pg.qrError.length > 0) {
            pg.qrPath = ""; pg.qrError = ""
            return true
        }
        if (pg.hiddenOpen) {
            pg.hiddenOpen = false
            if (pg.host) pg.host.hasActiveTextInput = false
            return true
        }
        if (pg.pwTarget.length > 0) {
            pg.pwTarget = ""
            if (pg.host) pg.host.hasActiveTextInput = false
            return true
        }
        return false
    }

    Component.onCompleted: {
        Network.refreshWifiInfo()
        Network.scanWifi(false)
    }

    onVisibleChanged: {
        if (!visible && pg.host) pg.host.hasActiveTextInput = false
    }

    // Header actions
    Row {
        width: parent.width
        spacing: 6
        CcActionBtn {
            width: Math.floor((parent.width - 12) * 0.34); height: 28
            active: Network.wifiEnabled
            label: Network.wifiEnabled ? "WI-FI ON" : "WI-FI OFF"
            onClicked: Network.toggleWifi()
        }
        CcActionBtn {
            width: Math.floor((parent.width - 12) * 0.33); height: 28
            busy: Network.wifiScanning
            enabledBtn: Network.wifiEnabled
            label: Network.wifiScanning ? "SCAN..." : "RESCAN"
            onClicked: Network.scanWifi(true)
        }
        CcActionBtn {
            width: Math.floor((parent.width - 12) * 0.33); height: 28
            active: pg.hiddenOpen
            enabledBtn: Network.wifiEnabled
            label: "+ HIDDEN"
            onClicked: {
                pg.hiddenOpen = !pg.hiddenOpen
                pg.pwTarget = ""
                if (pg.hiddenOpen) hiddenSsidIn.forceActiveFocus()
            }
        }
    }

    // Inline error banner
    Rectangle {
        visible: Network.wifiError.length > 0
        width: parent.width
        height: errRow.implicitHeight + 12
        color: Qt.alpha(Theme.red, 0.22)
        border.color: Theme.red
        border.width: 1.5

        Row {
            id: errRow
            anchors.fill: parent
            anchors.margins: 6
            spacing: 6
            Text {
                width: Math.max(80, parent.width - 54)
                anchors.verticalCenter: parent.verticalCenter
                wrapMode: Text.Wrap
                text: Network.wifiError
                color: Theme.uiText
                font.family: Theme.uiMonoFamily
                font.pixelSize: 10
                textFormat: Text.PlainText
            }
            CcActionBtn {
                width: 48; height: 22; fontSize: 9; label: "OK"
                anchors.verticalCenter: parent.verticalCenter
                onClicked: Network.wifiError = ""
            }
        }
    }

    // Hidden SSID inline form
    CcSectionCard {
        visible: pg.hiddenOpen
        title: "CONNECT TO HIDDEN NETWORK"
        titleColor: Theme.cyan

        Rectangle {
            width: parent.width; height: 30
            color: Theme.ink; border.color: hiddenSsidIn.activeFocus ? Theme.gold : Theme.gridLine; border.width: 1.5
            TextInput {
                id: hiddenSsidIn
                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: Text.AlignVCenter
                color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                onActiveFocusChanged: if (pg.host) pg.host.hasActiveTextInput = activeFocus || hiddenPwIn.activeFocus
                onAccepted: {
                    if (pg.hiddenSec === "open") {
                        Network.connectHiddenWifi(text, "open", "")
                        text = ""; hiddenPwIn.text = ""; pg.hiddenOpen = false
                    } else hiddenPwIn.forceActiveFocus()
                }
                Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Network SSID..."; color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
            }
        }

        Row {
            width: parent.width; spacing: 6
            CcActionBtn { width: 82; height: 24; fontSize: 9; active: pg.hiddenSec === "wpa"; label: "WPA / WPA2"; onClicked: pg.hiddenSec = "wpa" }
            CcActionBtn { width: 62; height: 24; fontSize: 9; active: pg.hiddenSec === "open"; label: "OPEN"; onClicked: pg.hiddenSec = "open" }
        }

        Row {
            visible: pg.hiddenSec !== "open"
            width: parent.width; spacing: 6
            Rectangle {
                width: Math.max(80, parent.width - 58); height: 30
                color: Theme.ink; border.color: hiddenPwIn.activeFocus ? Theme.gold : Theme.gridLine; border.width: 1.5
                TextInput {
                    id: hiddenPwIn
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: Text.AlignVCenter
                    echoMode: pg.showHiddenPw ? TextInput.Normal : TextInput.Password
                    color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                    onActiveFocusChanged: if (pg.host) pg.host.hasActiveTextInput = activeFocus || hiddenSsidIn.activeFocus
                    onAccepted: {
                        Network.connectHiddenWifi(hiddenSsidIn.text, pg.hiddenSec, text)
                        hiddenSsidIn.text = ""; text = ""; pg.hiddenOpen = false
                    }
                    Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Password..."; color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                }
            }
            CcActionBtn { width: 52; height: 30; fontSize: 9; label: pg.showHiddenPw ? "HIDE" : "SHOW"; onClicked: pg.showHiddenPw = !pg.showHiddenPw }
        }

        Row {
            width: parent.width; spacing: 6
            CcActionBtn {
                width: 92; height: 26; active: true; label: "CONNECT"
                onClicked: {
                    Network.connectHiddenWifi(hiddenSsidIn.text, pg.hiddenSec, hiddenPwIn.text)
                    hiddenSsidIn.text = ""; hiddenPwIn.text = ""; pg.hiddenOpen = false
                }
            }
            CcActionBtn { width: 72; height: 26; label: "CANCEL"; onClicked: { hiddenSsidIn.text = ""; hiddenPwIn.text = ""; pg.hiddenOpen = false } }
        }
    }

    // Connected Network Hero Card
    CcSectionCard {
        visible: Network.wifiEnabled && Network.connectedSsid.length > 0
        title: "CONNECTED"
        titleColor: Theme.green

        Row {
            width: parent.width; spacing: 10
            CcSignalBars { anchors.verticalCenter: parent.verticalCenter; signalPct: Network.signal; activeColor: Theme.green }
            Column {
                width: Math.max(80, parent.width - 78)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text { width: parent.width; text: Network.connectedSsid; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 13; font.bold: true; elide: Text.ElideRight; textFormat: Text.PlainText }
                Text {
                    width: parent.width
                    text: [
                        Network.signal + "%",
                        Network.wifiInfo.band || "",
                        Network.wifiInfo.rate || ""
                    ].filter(x => x.length > 0).join(" · ")
                    color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; elide: Text.ElideRight
                }
            }
            CcActionBtn {
                width: 52; height: 26; fontSize: 9; label: pg.qrPath ? "HIDE" : "QR"
                active: pg.qrPath.length > 0
                busy: pg.qrLoading
                onClicked: {
                    if (pg.qrPath.length > 0) { pg.qrPath = ""; pg.qrError = ""; return }
                    pg.qrLoading = true; pg.qrError = ""
                    Network.generateWifiQr(Network.connectedSsid, (res) => {
                        pg.qrLoading = false
                        if (res && res.ok && res.path) pg.qrPath = String(res.path)
                        else pg.qrError = String((res && res.error) || "QR failed")
                    })
                }
            }
        }

        // Metadata pills
        Column {
            width: parent.width; spacing: 2
            visible: Network.ipAddress.length > 0 || !!(Network.wifiInfo.gw) || !!(Network.wifiInfo.dns)
            Text {
                visible: Network.ipAddress.length > 0
                width: parent.width
                text: "IPv4: " + Network.ipAddress + (Network.wifiInfo.gw ? ("   GW: " + Network.wifiInfo.gw) : "")
                color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 10; elide: Text.ElideRight
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Clipboard.copyText(Network.ipAddress, "IPv4", false) }
            }
            Text {
                visible: !!(Network.wifiInfo.dns)
                width: parent.width
                text: "DNS: " + String(Network.wifiInfo.dns || "")
                color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10; elide: Text.ElideRight
            }
        }

        // Scannable QR overlay
        Column {
            visible: pg.qrPath.length > 0 || pg.qrError.length > 0
            width: parent.width; spacing: 6
            Rectangle {
                visible: pg.qrPath.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                width: 164; height: 164
                color: Theme.white
                border.color: Theme.gold; border.width: 2
                Image {
                    anchors.fill: parent; anchors.margins: 6
                    source: pg.qrPath ? PluginManager.fileUrl(pg.qrPath) : ""
                    fillMode: Image.PreserveAspectFit
                    smooth: false; cache: false
                }
            }
            Text { visible: pg.qrError.length > 0; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: pg.qrError; color: Theme.red; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
        }

        Row {
            width: parent.width; spacing: 6
            CcActionBtn {
                width: Math.floor((parent.width - 6) / 2); height: 26; fontSize: 9; label: "DISCONNECT"
                onClicked: { pg.qrPath = ""; Network.disconnectWifi() }
            }
            CcActionBtn {
                width: Math.floor((parent.width - 6) / 2); height: 26; fontSize: 9
                readonly property string fid: String(Network.wifiInfo.uuid || Network.connectedSsid)
                danger: pg.confirmForgetId === fid
                label: pg.confirmForgetId === fid ? "CONFIRM FORGET" : "FORGET"
                onClicked: {
                    if (pg.confirmForgetId !== fid) { pg.confirmForgetId = fid; return }
                    pg.confirmForgetId = ""; pg.qrPath = ""
                    Network.forgetWifi(fid)
                }
            }
        }
    }

    // Available & Saved Networks
    CcSectionCard {
        visible: Network.wifiEnabled
        title: "NETWORKS (" + Network.networks.length + ")"
        titleColor: Theme.gold

        Text {
            visible: Network.networks.length === 0
            text: Network.wifiScanning ? "Scanning nearby networks..." : "No Wi-Fi networks found."
            color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
        }

        Repeater {
            model: Network.networks
            Column {
                id: wRow
                required property var modelData
                width: parent.width
                spacing: 4
                visible: !modelData.active

                Rectangle {
                    width: parent.width; height: 42
                    color: wM.containsMouse ? Theme.surfaceHover : Theme.surfaceDeep
                    border.color: modelData.saved ? Theme.cyan : Theme.gridLine
                    border.width: 1

                    Row {
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                        CcSignalBars { anchors.verticalCenter: parent.verticalCenter; signalPct: wRow.modelData.signal }
                        Column {
                            width: Math.max(60, parent.width - 110)
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            Text {
                                width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                                text: wRow.modelData.ssid
                                color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: wRow.modelData.saved
                            }
                            Text {
                                width: parent.width; elide: Text.ElideRight
                                text: (wRow.modelData.saved ? "Saved · " : "") + (wRow.modelData.security || "Open") + " · " + wRow.modelData.signal + "%"
                                color: wRow.modelData.saved ? Theme.cyan : Theme.uiTextSub
                                font.family: Theme.uiMonoFamily; font.pixelSize: 9
                            }
                        }
                        CcActionBtn {
                            width: 68; height: 24; fontSize: 9
                            anchors.verticalCenter: parent.verticalCenter
                            busy: Network.connectingSsid === wRow.modelData.ssid
                            label: Network.connectingSsid === wRow.modelData.ssid ? "..." : (wRow.modelData.saved ? "JOIN" : "CONNECT")
                            onClicked: {
                                const open = !wRow.modelData.security || wRow.modelData.security === "--"
                                if (wRow.modelData.saved || open) Network.connectWifi(wRow.modelData.ssid, "")
                                else {
                                    pg.pwTarget = (pg.pwTarget === wRow.modelData.ssid ? "" : wRow.modelData.ssid)
                                    pg.hiddenOpen = false
                                    pg.showPw = false
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: wM; anchors.fill: parent; z: -1; hoverEnabled: true
                        onClicked: {
                            const open = !wRow.modelData.security || wRow.modelData.security === "--"
                            if (wRow.modelData.saved || open) Network.connectWifi(wRow.modelData.ssid, "")
                            else { pg.pwTarget = wRow.modelData.ssid; pg.hiddenOpen = false }
                        }
                    }
                }

                // Inline Password Prompt
                Row {
                    visible: pg.pwTarget === wRow.modelData.ssid
                    width: parent.width; spacing: 6
                    Rectangle {
                        width: Math.max(80, parent.width - 122); height: 28
                        color: Theme.ink; border.color: pwIn.activeFocus ? Theme.gold : Theme.gridLine; border.width: 1.5
                        TextInput {
                            id: pwIn
                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                            verticalAlignment: Text.AlignVCenter
                            echoMode: pg.showPw ? TextInput.Normal : TextInput.Password
                            color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                            onVisibleChanged: if (visible) forceActiveFocus()
                            onActiveFocusChanged: if (pg.host) pg.host.hasActiveTextInput = activeFocus
                            onAccepted: {
                                Network.connectWifi(wRow.modelData.ssid, text)
                                text = ""; pg.pwTarget = ""
                            }
                            Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Password..."; color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 10 }
                        }
                    }
                    CcActionBtn { width: 46; height: 28; fontSize: 9; label: pg.showPw ? "HIDE" : "SHOW"; onClicked: pg.showPw = !pg.showPw }
                    CcActionBtn {
                        width: 64; height: 28; fontSize: 9; active: true; label: "JOIN"
                        onClicked: {
                            Network.connectWifi(wRow.modelData.ssid, pwIn.text)
                            pwIn.text = ""; pg.pwTarget = ""
                        }
                    }
                }
            }
        }
    }
}
