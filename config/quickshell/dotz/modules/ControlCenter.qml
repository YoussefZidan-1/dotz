import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

// Authentic Sonic Mania Control Center drawer (matches NotificationCenter.qml!).
// Replaces nm-applet (~47 MB RSS) inside the unified Drawers GPU surface.
// Smooth spring slide-in AND slide-out with lagging offset shadow, Slant quick
// toggles, 16-bit PixelIcon sprites, Mania sliders, and ManiaScrollBar lists.
Item {
    id: win
    anchors.fill: parent
    readonly property ShellScreen screen: ShellState.screen ?? Quickshell.screens[0]
    visible: win.shown || win.keepOpen

    readonly property bool shown: ShellState.panel === "controlCenter"
    property bool entered: false
    property bool keepOpen: false
    property int pageToken: 0
    property string tab: "wifi"      // "wifi" | "bluetooth"
    property string pwTarget: ""

    readonly property real screenW: win.width > 0 ? win.width : (win.screen ? win.screen.width : 1280)
    readonly property real screenH: win.height > 0 ? win.height : (win.screen ? win.screen.height : 720)
    readonly property real sideMargin: Math.round(Math.max(10, Math.min(22, screenW * 0.016)))
    readonly property real bottomMargin: Math.round(Math.max(10, Math.min(24, screenH * 0.024)))
    readonly property real topMargin: Math.round(Math.max(76, Math.min(82, screenH * 0.072)))
    readonly property real drawerW: Math.round(Math.min(Math.max(440, Math.min(500, screenW * 0.26)), Math.max(260, screenW - sideMargin * 2)))
    readonly property real uiScale: Math.max(0.72, Math.min(1.04, Math.min(drawerW / 440, Math.max(300, screenH - topMargin - bottomMargin) / 580)))

    function triggerOpen() {
        closeTimer.stop()
        win.keepOpen = true
        Network.activePanel = true
        Network.refreshAll()
        win.pageToken++
        win.entered = false
        enterTimer.restart()
        overlay.forceActiveFocus()
    }

    Component.onCompleted: {
        if (ShellState.panel === "controlCenter") win.triggerOpen()
    }
    Component.onDestruction: Network.activePanel = false

    Connections {
        target: ShellState
        function onPanelChanged() {
            if (ShellState.panel === "controlCenter") {
                win.triggerOpen()
            } else if (win.keepOpen) {
                enterTimer.stop()
                Network.activePanel = false
                win.entered = false
                closeTimer.restart()
            }
        }
    }

    Timer { id: enterTimer; interval: 20; onTriggered: win.entered = true }
    Timer { id: closeTimer; interval: 380; onTriggered: { if (!win.shown) win.keepOpen = false } }

    Item {
        id: overlay
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: ShellState.closePanel()

        Rectangle {
            anchors.fill: parent
            color: Theme.dim
            opacity: win.entered ? 0.42 : 0
            Behavior on opacity { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
        }
        MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }

        // Right-side drawer (moves faster than its black Mania shadow on open & close!)
        Item {
            id: panel
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.topMargin: win.topMargin
            anchors.bottomMargin: win.bottomMargin
            anchors.rightMargin: win.sideMargin
            width: win.drawerW

            transform: Translate {
                x: win.entered ? 0 : (win.drawerW + win.sideMargin + 64)
                Behavior on x {
                    enabled: !Config.reducedMotion
                    SpringAnimation { spring: 5.8; damping: 0.36; mass: 0.65 }
                }
            }

            MouseArea { anchors.fill: parent }

            PanelFrame {
                id: frame
                anchors.fill: parent
                padding: Math.round(Math.max(12, Math.min(20, 18 * win.uiScale)))
                borderWidth: win.uiScale < 0.8 ? 3 : 4
                shadowSize: Math.max(5, Math.round(8 * win.uiScale))
                animActive: win.shown
                shadowSlideX: win.entered ? 0 : 28
                shadowSlideY: win.entered ? 0 : 18
                shadowScale: win.entered ? 1.0 : 0.96
                Behavior on shadowSlideX { SpringAnimation { spring: 3.0; damping: 0.40; mass: 1.10 } }
                Behavior on shadowSlideY { SpringAnimation { spring: 3.0; damping: 0.40; mass: 1.10 } }
                Behavior on shadowScale { SpringAnimation { spring: 3.1; damping: 0.40; mass: 1.05 } }

                // Header (matches NotificationCenter ALERTS header!)
                Item {
                    id: header
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    height: Math.round(62 * win.uiScale)

                    BackBadge {
                        id: backBtn
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        badgeSize: Math.round(30 * win.uiScale)
                        labelSize: Math.round(14 * win.uiScale)
                        showLabel: header.width >= 300
                        keyText: "B"
                        label: "BACK"
                        onClicked: ShellState.closePanel()
                    }

                    ManiaHeader {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(backBtn.x + backBtn.width + 10, Math.min((header.width - width) / 2, header.width - width))
                        text: "CENTER"
                        minRibbonWidth: 0
                        maxRibbonWidth: Math.max(100, header.width - backBtn.width - 20)
                        fontSize: Math.round(26 * win.uiScale)
                        ribbonHeight: Math.round(32 * win.uiScale)
                        pointSize: Math.round(18 * win.uiScale)
                        trimThickness: Math.max(4, Math.round(5 * win.uiScale))
                        sidePadding: Math.round(20 * win.uiScale)
                        toothCount: 4
                    }
                }

                // Live status ribbon
                Slant {
                    id: statusStrip
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: header.bottom
                    anchors.topMargin: 2
                    height: 26
                    slant: 7
                    fill: Theme.ink
                    borderColor: Network.online ? Theme.cyan : Theme.red
                    borderWidth: 1.5
                    shadowVisible: false
                    padLeft: 10; padRight: 10

                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                        Rectangle {
                            width: 8; height: 8; radius: 4; anchors.verticalCenter: parent.verticalCenter
                            color: Network.online ? Theme.green : Theme.red
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Network.ethernetConnected ? "WIRED ETHERNET"
                                : (Network.connectedSsid.length > 0 ? Network.connectedSsid.toUpperCase() : (Network.wifiEnabled ? "DISCONNECTED" : "WI-FI OFF"))
                            color: Network.online ? Theme.gold : Theme.textSub
                            font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                        }
                    }
                    Text {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: Network.ipAddress || "NO IP"
                        color: Network.online ? Theme.cyan : Theme.textDim
                        font.family: Theme.uiMonoFamily; font.pixelSize: 10
                    }
                }

                // Staggered 3x2 Slanted Quick-Toggle Tiles with authentic PixelIcons
                ManiaSlideItem {
                    id: tilesBlock
                    visible: true
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: statusStrip.bottom
                    anchors.topMargin: 12
                    height: 112
                    token: win.pageToken
                    active: win.entered
                    delay: 40

                    Grid {
                        anchors.fill: parent
                        columns: 3
                        columnSpacing: 10
                        rowSpacing: 10

                        Repeater {
                            model: [
                                { id: "wifi",  icon: "wifi",      label: "WI-FI",   on: Network.wifiEnabled,  sub: Network.connectedSsid || (Network.wifiEnabled ? "READY" : "OFF") },
                                { id: "bt",    icon: "bluetooth", label: "BT",      on: Network.btEnabled,    sub: Network.btConnectedCount > 0 ? (Network.btConnectedCount + " LINKED") : (Network.btEnabled ? "READY" : "OFF") },
                                { id: "air",   icon: "power",     label: "FLIGHT",  on: Network.airplaneMode, sub: Network.airplaneMode ? "ON" : "OFF" },
                                { id: "night", icon: "moon",      label: "NIGHT",   on: Network.nightLightOn, sub: Network.nightLightOn ? "4200K" : "OFF" },
                                { id: "sync",  icon: "gear",      label: "OS SYNC", on: ThemeEngine.enabled,  sub: ThemeEngine.enabled ? "AUTO" : "OFF" },
                                { id: "dnd",   icon: "bell",      label: "QUIET",   on: Notifs.dnd,           sub: Notifs.dnd ? "DND" : "ALL" }
                            ]
                            Slant {
                                id: qTile
                                required property var modelData
                                width: (parent.width - 20) / 3
                                height: 50
                                slant: 8
                                fill: modelData.on ? Theme.blue : Theme.surfaceDeep
                                borderColor: modelData.on ? Theme.gold : (qm.containsMouse ? Theme.cyan : Theme.ink)
                                borderWidth: modelData.on ? 2 : 1.5
                                shadowVisible: modelData.on || qm.containsMouse
                                shadowColor: modelData.on ? Theme.crimson : Theme.ink
                                shadowX: 3; shadowY: 3
                                lift: qm.pressed ? -1 : (qm.containsMouse ? 2 : 0)
                                padLeft: 8; padRight: 6
                                Behavior on fill { ColorAnimation { duration: 130 } }

                                Row {
                                    anchors.fill: parent; spacing: 6
                                    PixelIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        kind: qTile.modelData.icon
                                        size: 20
                                        opacity: qTile.modelData.on ? 1.0 : 0.62
                                    }
                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.max(36, parent.width - 26)
                                        Text {
                                            width: parent.width; elide: Text.ElideRight
                                            text: qTile.modelData.label
                                            color: qTile.modelData.on ? Theme.gold : Theme.white
                                            font.family: Theme.displayFamily; font.pixelSize: 11
                                        }
                                        Text {
                                            width: parent.width; elide: Text.ElideRight
                                            text: qTile.modelData.sub
                                            color: qTile.modelData.on ? Theme.white : Theme.textSub
                                            font.family: Theme.uiMonoFamily; font.pixelSize: 9
                                        }
                                    }
                                }
                                MouseArea {
                                    id: qm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const k = qTile.modelData.id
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
                }

                // Authentic Sound Test Menu ManiaSlider controls (Volume & Brightness)
                ManiaSlideItem {
                    id: slidersBlock
                    visible: true
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: tilesBlock.bottom
                    anchors.topMargin: 14
                    height: Brightness.available ? 124 : 58
                    token: win.pageToken
                    active: win.entered
                    delay: 85

                    Column {
                        anchors.fill: parent
                        spacing: 12

                        ManiaSlider {
                            width: parent.width
                            text: Audio.volume > 1.0 ? "VOL+" : "VOLUME"
                            iconKind: Audio.muted ? "muted" : "speaker"
                            iconLevel: Math.min(1.0, Audio.volume)
                            value: Audio.volume / Audio.maxVolume
                            accent: Audio.muted || Audio.volume > 1.0 ? Theme.red : Theme.gold
                            accentDeep: Audio.muted || Audio.volume > 1.0 ? Theme.crimson : Theme.goldDeep
                            onMoved: (v) => Audio.setVolume(v * Audio.maxVolume)
                        }

                        ManiaSlider {
                            visible: Brightness.available
                            width: parent.width
                            text: "BRIGHT"
                            iconKind: "sun"
                            value: Brightness.percent
                            accent: Theme.cyan
                            accentDeep: Theme.cyanDeep
                            onMoved: (v) => Brightness.setPercent(Math.max(0.05, v))
                        }
                    }
                }

                // Equal-width segmented tab strip (zero crowding, crisp alignment!)
                Row {
                    id: tabRow
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: slidersBlock.bottom
                    anchors.topMargin: 14
                    height: 30
                    spacing: 8
                    readonly property real tabW: Math.max(60, (width - spacing * 3) / 4)

                    ManiaButton {
                        width: tabRow.tabW; height: 28
                        text: "WI-FI"
                        popOut: false; accent: win.tab === "wifi"; quiet: win.tab !== "wifi"
                        fontSize: 10; barHeight: 26; minWidth: 0; slant: 6; shadowSize: win.tab === "wifi" ? 2 : 1
                        onClicked: { win.tab = "wifi"; Network.scanWifi(false) }
                    }
                    ManiaButton {
                        width: tabRow.tabW; height: 28
                        text: "BT"
                        popOut: false; accent: win.tab === "bluetooth"; quiet: win.tab !== "bluetooth"
                        fontSize: 10; barHeight: 26; minWidth: 0; slant: 6; shadowSize: win.tab === "bluetooth" ? 2 : 1
                        onClicked: { win.tab = "bluetooth"; Network.refreshBt() }
                    }
                    ManiaButton {
                        width: tabRow.tabW; height: 28
                        text: "AUDIO"
                        popOut: false; accent: win.tab === "audio"; quiet: win.tab !== "audio"
                        fontSize: 10; barHeight: 26; minWidth: 0; slant: 6; shadowSize: win.tab === "audio" ? 2 : 1
                        onClicked: win.tab = "audio"
                    }
                    ManiaButton {
                        width: tabRow.tabW; height: 28
                        text: Screenshot.recording ? "● REC" : "CAPTURE"
                        popOut: false; accent: win.tab === "capture"; danger: Screenshot.recording; quiet: win.tab !== "capture" && !Screenshot.recording
                        fontSize: 10; barHeight: 26; minWidth: 0; slant: 6; shadowSize: win.tab === "capture" ? 2 : 1
                        onClicked: win.tab = "capture"
                    }
                }

                // Clean section bar with contextual SCAN button for WI-FI & BT tabs
                Item {
                    id: listHdr
                    visible: win.tab === "wifi" || win.tab === "bluetooth"
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.top: tabRow.bottom; anchors.topMargin: 10
                    height: 26

                    Text {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        text: win.tab === "wifi" ? ("NETWORKS (" + Network.networks.length + ")") : ("DEVICES (" + Network.btDevices.length + ")")
                        color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                    }
                    ManiaButton {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: (win.tab === "wifi" ? (Network.wifiScanning ? "SCAN..." : "RESCAN") : (Network.btScanning ? "SCAN..." : "RESCAN"))
                        popOut: false; quiet: true; fontSize: 9; barHeight: 22; minWidth: 74; slant: 5; shadowSize: 1
                        onClicked: { if (win.tab === "wifi") Network.scanWifi(true); else Network.scanBt() }
                    }
                }

                // Error line
                Text {
                    id: errTxt
                    visible: win.tab === "wifi" && Network.wifiError.length > 0
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: listHdr.bottom; anchors.topMargin: 6
                    wrapMode: Text.Wrap; text: Network.wifiError
                    color: Theme.red; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                }

                // Scrollable WI-FI list (Mania slanted cards + ManiaScrollBar!)
                ListView {
                    id: wifiList
                    visible: win.tab === "wifi"
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.top: errTxt.visible ? errTxt.bottom : listHdr.bottom
                    anchors.topMargin: 8; anchors.bottom: parent.bottom
                    clip: true; spacing: 8
                    model: Network.networks
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Slant {
                        id: wCard
                        required property var modelData
                        readonly property bool askingPw: win.pwTarget === modelData.ssid
                        width: ListView.view.width - 8
                        height: askingPw ? 82 : 44
                        slant: 7
                        fill: modelData.active ? Theme.blue : Theme.surfaceDeep
                        borderColor: modelData.active ? Theme.gold : (wm.containsMouse ? Theme.cyan : Theme.ink)
                        borderWidth: modelData.active ? 2 : 1.5
                        shadowVisible: modelData.active
                        shadowColor: Theme.crimson
                        shadowX: 3; shadowY: 3
                        padLeft: 10; padRight: 8

                        MouseArea { id: wm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }

                        Column {
                            anchors.fill: parent; anchors.topMargin: 6; anchors.bottomMargin: 6; spacing: 6
                            Item {
                                width: parent.width; height: 28
                                Row {
                                    anchors.left: parent.left; anchors.right: wBtns.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                    // Crisp stepped signal bars (matches 16-bit Mania aesthetic!)
                                    Row {
                                        anchors.verticalCenter: parent.verticalCenter; spacing: 2
                                        Repeater {
                                            model: 4
                                            Rectangle {
                                                required property int index
                                                readonly property bool lit: wCard.modelData.signal >= (index * 24 + 10)
                                                anchors.bottom: parent.bottom
                                                width: 3; height: 5 + index * 3
                                                color: lit ? (wCard.modelData.active ? Theme.gold : Theme.cyan) : Theme.tagFill
                                            }
                                        }
                                    }
                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter; width: Math.max(60, parent.width - 28)
                                        Text {
                                            width: parent.width; elide: Text.ElideRight
                                            text: wCard.modelData.ssid
                                            color: wCard.modelData.active ? Theme.gold : Theme.white
                                            font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true
                                        }
                                        Text {
                                            text: (wCard.modelData.active ? "CONNECTED" : (wCard.modelData.saved ? "SAVED" : "AVAILABLE"))
                                                + (wCard.modelData.security && wCard.modelData.security !== "--" ? " • " + wCard.modelData.security : "")
                                            color: wCard.modelData.active ? Theme.white : Theme.textSub
                                            font.family: Theme.uiMonoFamily; font.pixelSize: 8
                                        }
                                    }
                                }
                                Row {
                                    id: wBtns; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 5
                                    ManiaButton {
                                        visible: wCard.modelData.active
                                        text: "DROP"
                                        popOut: false; danger: true; fontSize: 9; barHeight: 22; minWidth: 50; slant: 4; shadowSize: 1
                                        onClicked: Network.disconnectWifi()
                                    }
                                    ManiaButton {
                                        visible: !wCard.modelData.active
                                        text: Network.connectingSsid === wCard.modelData.ssid ? "..." : "JOIN"
                                        popOut: false; accent: wCard.modelData.saved; quiet: !wCard.modelData.saved
                                        fontSize: 9; barHeight: 22; minWidth: 50; slant: 4; shadowSize: 1
                                        onClicked: {
                                            if (wCard.modelData.saved || !wCard.modelData.security || wCard.modelData.security === "--") {
                                                Network.connectWifi(wCard.modelData.ssid, "")
                                            } else {
                                                win.pwTarget = wCard.askingPw ? "" : wCard.modelData.ssid
                                            }
                                        }
                                    }
                                    ManiaButton {
                                        visible: wCard.modelData.saved && !wCard.modelData.active
                                        text: "✕"
                                        popOut: false; quiet: true; fontSize: 9; barHeight: 22; minWidth: 28; slant: 4; shadowSize: 1
                                        onClicked: Network.forgetWifi(wCard.modelData.ssid)
                                    }
                                }
                            }

                            Row {
                                visible: wCard.askingPw
                                width: parent.width; spacing: 6
                                Rectangle {
                                    width: parent.width - 66; height: 28; color: Theme.ink
                                    border.color: pwIn.activeFocus ? Theme.gold : Theme.cyan; border.width: 1.5
                                    TextInput {
                                        id: pwIn
                                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                        verticalAlignment: Text.AlignVCenter; echoMode: TextInput.Password
                                        color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                        onAccepted: { Network.connectWifi(wCard.modelData.ssid, text); win.pwTarget = "" }
                                        Text {
                                            visible: pwIn.text.length === 0; anchors.verticalCenter: parent.verticalCenter
                                            text: "Password..."; color: Theme.textPlaceholder
                                            font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                        }
                                    }
                                }
                                ManiaButton {
                                    text: "OK"
                                    popOut: false; accent: true; fontSize: 9; barHeight: 26; minWidth: 54; slant: 4; shadowSize: 1
                                    onClicked: { Network.connectWifi(wCard.modelData.ssid, pwIn.text); win.pwTarget = "" }
                                }
                            }
                        }
                    }
                }

                // Scrollable BLUETOOTH list (Mania slanted cards!)
                ListView {
                    id: btList
                    visible: win.tab === "bluetooth"
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.top: listHdr.bottom; anchors.topMargin: 8; anchors.bottom: parent.bottom
                    clip: true; spacing: 8
                    model: Network.btDevices
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Slant {
                        id: bCard
                        required property var modelData
                        width: ListView.view.width - 8
                        height: 46
                        slant: 7
                        fill: modelData.connected ? Theme.blue : Theme.surfaceDeep
                        borderColor: modelData.connected ? Theme.gold : (bm.containsMouse ? Theme.cyan : Theme.ink)
                        borderWidth: modelData.connected ? 2 : 1.5
                        shadowVisible: modelData.connected
                        shadowColor: Theme.crimson
                        shadowX: 3; shadowY: 3
                        padLeft: 10; padRight: 8

                        MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }

                        Item {
                            anchors.fill: parent
                            Row {
                                anchors.left: parent.left; anchors.right: bBtn.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                PixelIcon { kind: "bluetooth"; size: 18; anchors.verticalCenter: parent.verticalCenter; opacity: bCard.modelData.connected ? 1.0 : 0.7 }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter; width: Math.max(60, parent.width - 26)
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        text: bCard.modelData.name
                                        color: bCard.modelData.connected ? Theme.gold : Theme.white
                                        font.family: Theme.uiMonoFamily; font.pixelSize: 11; font.bold: true
                                    }
                                    Text {
                                        text: bCard.modelData.connected ? "CONNECTED" : (bCard.modelData.paired ? "PAIRED" : bCard.modelData.mac)
                                        color: bCard.modelData.connected ? Theme.white : Theme.textSub
                                        font.family: Theme.uiMonoFamily; font.pixelSize: 8
                                    }
                                }
                            }
                            ManiaButton {
                                id: bBtn; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                text: Network.btBusyMac === bCard.modelData.mac ? "..." : (bCard.modelData.connected ? "DROP" : "LINK")
                                popOut: false; accent: !bCard.modelData.connected; danger: bCard.modelData.connected
                                fontSize: 9; barHeight: 24; minWidth: 58; slant: 4; shadowSize: 1
                                onClicked: Network.toggleBtDevice(bCard.modelData.mac, bCard.modelData.connected)
                            }
                        }
                    }
                }

                // Full Universal AUDIO MIXER tab — grouped into clean cards!
                Flickable {
                    id: audioFlick
                    visible: win.tab === "audio"
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.top: tabRow.bottom; anchors.topMargin: 12; anchors.bottom: parent.bottom
                    contentHeight: audCol.implicitHeight + 16
                    clip: true

                    Column {
                        id: audCol
                        width: parent.width - 8
                        spacing: 12

                        // Output controls card
                        Slant {
                            width: parent.width; height: outCardCol.implicitHeight + 24; slant: 8
                            fill: Theme.surfaceDeep; borderColor: Theme.gold; borderWidth: 1.5; shadowVisible: false
                            padLeft: 12; padRight: 12; padTop: 12; padBottom: 12
                            Column {
                                id: outCardCol; width: parent.width; spacing: 10
                                Text { text: "OUTPUT OPTIONS"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                Row {
                                    width: parent.width; spacing: 8
                                    ManiaButton {
                                        width: (parent.width - 8) / 2
                                        text: Audio.boostEnabled ? "150% BOOST: ON" : "150% BOOST"
                                        popOut: false; danger: Audio.boostEnabled; quiet: !Audio.boostEnabled
                                        fontSize: 10; barHeight: 26; minWidth: 0; slant: 5; shadowSize: 1
                                        onClicked: Audio.setBoostEnabled(!Audio.boostEnabled)
                                    }
                                    ManiaButton {
                                        width: (parent.width - 8) / 2
                                        text: Audio.muted ? "UNMUTE OUT" : "MUTE OUTPUT"
                                        popOut: false; accent: Audio.muted; quiet: !Audio.muted
                                        fontSize: 10; barHeight: 26; minWidth: 0; slant: 5; shadowSize: 1
                                        onClicked: Audio.toggleMute()
                                    }
                                }
                                Repeater {
                                    model: Audio.sinks
                                    Slant {
                                        required property var modelData
                                        readonly property bool isCur: Audio.sink === modelData
                                        width: parent.width; height: 30; slant: 6
                                        fill: isCur ? Theme.blue : Theme.ink
                                        borderColor: isCur ? Theme.gold : Theme.gridLine; borderWidth: 1.5; shadowVisible: false
                                        padLeft: 10; padRight: 10
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter; width: parent.width; elide: Text.ElideRight
                                            text: (isCur ? "● " : "○ ") + Audio.nodeLabel(modelData)
                                            color: isCur ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: isCur
                                        }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Audio.setDefaultSink(modelData) }
                                    }
                                }
                            }
                        }

                        // Microphone card
                        Slant {
                            visible: Audio.micAvailable
                            width: parent.width; height: micCardCol.implicitHeight + 24; slant: 8
                            fill: Theme.surfaceDeep; borderColor: Theme.green; borderWidth: 1.5; shadowVisible: false
                            padLeft: 12; padRight: 12; padTop: 12; padBottom: 12
                            Column {
                                id: micCardCol; width: parent.width; spacing: 10
                                Item {
                                    width: parent.width; height: 22
                                    Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "MICROPHONE"; color: Theme.green; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                    ManiaButton {
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        text: Audio.micMuted ? "UNMUTE" : "MUTE MIC"
                                        popOut: false; danger: Audio.micMuted; quiet: !Audio.micMuted
                                        fontSize: 9; barHeight: 22; minWidth: 84; slant: 5; shadowSize: 1
                                        onClicked: Audio.toggleMicMute()
                                    }
                                }
                                ManiaSlider {
                                    width: parent.width
                                    text: Audio.micMuted ? "OFF" : "INPUT"
                                    iconKind: Audio.micMuted ? "muted" : "speaker"
                                    value: Audio.micMuted ? 0 : Audio.micVolume
                                    accent: Audio.micMuted ? Theme.red : Theme.green
                                    accentDeep: Audio.micMuted ? Theme.crimson : Theme.greenDeep
                                    onMoved: (v) => Audio.setMicVolume(v)
                                }
                                Repeater {
                                    model: Audio.sources
                                    Slant {
                                        required property var modelData
                                        readonly property bool isCur: Audio.source === modelData
                                        width: parent.width; height: 30; slant: 6
                                        fill: isCur ? Theme.blue : Theme.ink
                                        borderColor: isCur ? Theme.green : Theme.gridLine; borderWidth: 1.5; shadowVisible: false
                                        padLeft: 10; padRight: 10
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter; width: parent.width; elide: Text.ElideRight
                                            text: (isCur ? "● " : "○ ") + Audio.nodeLabel(modelData)
                                            color: isCur ? Theme.gold : Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: isCur
                                        }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Audio.setDefaultSource(modelData) }
                                    }
                                }
                            }
                        }

                        // Per-app mixer card
                        Slant {
                            visible: Audio.appStreams.length > 0
                            width: parent.width; height: appMixCol.implicitHeight + 24; slant: 8
                            fill: Theme.surfaceDeep; borderColor: Theme.cyan; borderWidth: 1.5; shadowVisible: false
                            padLeft: 12; padRight: 12; padTop: 12; padBottom: 12
                            Column {
                                id: appMixCol; width: parent.width; spacing: 10
                                Text { text: "PER-APP MIXER"; color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                Repeater {
                                    model: Audio.appStreams
                                    Column {
                                        required property var modelData
                                        width: parent.width; spacing: 4
                                        Item {
                                            width: parent.width; height: 20
                                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: Audio.nodeLabel(parent.modelData).toUpperCase(); color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                            ManiaButton {
                                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                                text: (parent.modelData.audio && parent.modelData.audio.muted) ? "MUTED" : "MUTE"
                                                popOut: false; danger: !!(parent.modelData.audio && parent.modelData.audio.muted); quiet: !(parent.modelData.audio && parent.modelData.audio.muted)
                                                fontSize: 8; barHeight: 18; minWidth: 58; slant: 4; shadowSize: 1
                                                onClicked: Audio.toggleAppMute(parent.modelData)
                                            }
                                        }
                                        ManiaSlider {
                                            width: parent.width
                                            text: ""
                                            value: (parent.modelData.audio && !parent.modelData.audio.muted) ? (parent.modelData.audio.volume / Audio.maxVolume) : 0
                                            accent: (parent.modelData.audio && parent.modelData.audio.muted) ? Theme.red : Theme.cyan
                                            accentDeep: Theme.blue
                                            onMoved: (v) => Audio.setAppVolume(parent.modelData, v * Audio.maxVolume)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Full Universal CAPTURE tab — clean 2x2 action grid!
                Column {
                    visible: win.tab === "capture"
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.top: tabRow.bottom; anchors.topMargin: 12
                    spacing: 12

                    Text { text: "SCREENSHOTS & RECORDING"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }

                    Grid {
                        width: parent.width; columns: 2; columnSpacing: 10; rowSpacing: 10
                        ManiaButton {
                            width: (parent.width - 10) / 2
                            text: "REGION SHOT"; popOut: false; accent: true; fontSize: 11; barHeight: 44; minWidth: 0; slant: 7; shadowSize: 2
                            onClicked: { ShellState.closePanel(); Screenshot.captureRegion() }
                        }
                        ManiaButton {
                            width: (parent.width - 10) / 2
                            text: "FULL SCREEN"; popOut: false; quiet: true; fontSize: 11; barHeight: 44; minWidth: 0; slant: 7; shadowSize: 2
                            onClicked: { ShellState.closePanel(); Screenshot.captureScreen() }
                        }
                        ManiaButton {
                            width: (parent.width - 10) / 2
                            text: "ACTIVE WINDOW"; popOut: false; quiet: true; fontSize: 11; barHeight: 44; minWidth: 0; slant: 7; shadowSize: 2
                            onClicked: { ShellState.closePanel(); Screenshot.captureWindow() }
                        }
                        ManiaButton {
                            width: (parent.width - 10) / 2
                            text: Screenshot.recording ? "■ STOP REC" : "● RECORD 60FPS"
                            popOut: false; danger: Screenshot.recording; accent: !Screenshot.recording
                            fontSize: 10; barHeight: 44; minWidth: 0; slant: 7; shadowSize: 2
                            onClicked: { ShellState.closePanel(); Screenshot.toggleRecording() }
                        }
                    }

                    Slant {
                        visible: Screenshot.lastShotPath.length > 0
                        width: parent.width; height: 34; slant: 6
                        fill: Theme.surfaceDeep; borderColor: Theme.gridLine; borderWidth: 1.5; shadowVisible: false
                        padLeft: 10; padRight: 10
                        Text {
                            anchors.verticalCenter: parent.verticalCenter; width: parent.width; elide: Text.ElideMiddle
                            text: "SAVED: " + Screenshot.lastShotPath
                            color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 9
                        }
                    }
                }

                ManiaScrollBar { flick: win.tab === "wifi" ? wifiList : (win.tab === "bluetooth" ? btList : audioFlick) }
            }
        }
    }
}
