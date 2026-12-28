import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

// Sonic Mania Control Center — Absolute-Limit UI/UX Redesign:
//   - Pinned minimal Header + live Status bar (~92px total)
//   - ONE single smooth full-drawer Flickable (`mainFlick`) + sleek right ManiaScrollBar
//     (zero trapped 180px scroll slits, zero nested Flickable wheel fights!)
//   - Self-contained `ActionBtn` primitive (100% exact hitbox, crisp centered text,
//     ZERO ManiaButton `popRoom` clipping or empty-button bugs!)
//   - Full universal tabs: WI-FI | BT | AUDIO | CAPTURE
Item {
    id: win
    anchors.fill: parent
    readonly property ShellScreen screen: ShellState.screen ?? Quickshell.screens[0]
    visible: win.shown || win.keepOpen

    readonly property bool shown: ShellState.panel === "controlCenter"
    property bool entered: false
    property bool keepOpen: false
    property int pageToken: 0
    property string tab: "wifi"      // "wifi" | "bluetooth" | "audio" | "capture"
    property string pwTarget: ""

    readonly property real screenW: win.width > 0 ? win.width : (win.screen ? win.screen.width : 1280)
    readonly property real screenH: win.height > 0 ? win.height : (win.screen ? win.screen.height : 720)
    readonly property real sideMargin: Math.round(Math.max(10, Math.min(22, screenW * 0.016)))
    readonly property real bottomMargin: Math.round(Math.max(10, Math.min(24, screenH * 0.024)))
    readonly property real topMargin: Math.round(Math.max(76, Math.min(82, screenH * 0.072)))
    readonly property real drawerW: Math.round(Math.min(Math.max(450, Math.min(510, screenW * 0.28)), Math.max(280, screenW - sideMargin * 2)))
    readonly property real uiScale: Math.max(0.76, Math.min(1.04, Math.min(drawerW / 450, Math.max(320, screenH - topMargin - bottomMargin) / 600)))

    // Crisp, guaranteed-hitbox slanted button (never collapses, never offsets text!)
    component ActionBtn: Slant {
        id: ab
        property string label: ""
        property bool active: false
        property bool danger: false
        property int fontSize: 10
        property color labelColor: ab.danger ? Theme.white : (ab.active ? Theme.ink : Theme.white)
        signal clicked()

        height: 28
        slant: 6
        fill: ab.danger ? Theme.red : (ab.active ? Theme.gold : (abM.containsMouse ? Theme.surfaceHover : Theme.surfaceDeep))
        borderColor: ab.danger ? Theme.crimson : (ab.active ? Theme.ink : (abM.containsMouse ? Theme.cyan : Theme.gridLine))
        borderWidth: ab.active || ab.danger ? 2 : 1.5
        shadowVisible: ab.active || ab.danger || abM.containsMouse
        shadowColor: ab.danger ? Theme.ink : (ab.active ? Theme.crimson : Theme.ink)
        shadowX: 2; shadowY: 2
        lift: abM.pressed ? -1 : (abM.containsMouse ? 1.5 : 0)
        padLeft: 4; padRight: 4
        Behavior on fill { ColorAnimation { duration: 110 } }

        Text {
            anchors.centerIn: parent
            width: Math.max(0, parent.width)
            horizontalAlignment: Text.AlignHCenter
            text: ab.label
            color: ab.labelColor
            font.family: Theme.uiMonoFamily
            font.pixelSize: ab.fontSize
            font.bold: true
            elide: Text.ElideRight
            maximumLineCount: 1
        }
        MouseArea {
            id: abM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ab.clicked()
        }
    }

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

                // ==================== PINNED HEADER ====================
                Item {
                    id: header
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    height: Math.round(56 * win.uiScale)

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
                        fontSize: Math.round(25 * win.uiScale)
                        ribbonHeight: Math.round(31 * win.uiScale)
                        pointSize: Math.round(17 * win.uiScale)
                        trimThickness: Math.max(4, Math.round(5 * win.uiScale))
                        sidePadding: Math.round(18 * win.uiScale)
                        toothCount: 4
                    }
                }

                // ==================== PINNED LIVE STATUS BAR ====================
                Slant {
                    id: statusStrip
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: header.bottom
                    anchors.topMargin: 2
                    height: 28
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
                        text: Network.online ? ((Network.signal > 0 ? Network.signal + "% • " : "") + (Network.ipAddress || "")) : "NO IP"
                        color: Network.online ? Theme.cyan : Theme.textDim
                        font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                    }
                }

                // ==================== ONE SMOOTH FULL-DRAWER SCROLL AREA ====================
                Flickable {
                    id: mainFlick
                    anchors.left: parent.left; anchors.right: parent.right; anchors.rightMargin: 10
                    anchors.top: statusStrip.bottom; anchors.topMargin: 10
                    anchors.bottom: parent.bottom
                    contentWidth: width
                    contentHeight: bodyCol.implicitHeight + 24
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    flickDeceleration: 1800
                    maximumFlickVelocity: 2600

                    Column {
                        id: bodyCol
                        width: mainFlick.width
                        spacing: 14

                        // 1) Crisp 3x2 Quick-Toggle Tiles
                        Grid {
                            width: parent.width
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
                                    width: Math.floor((parent.width - 20) / 3)
                                    height: 54
                                    slant: 8
                                    fill: modelData.on ? Theme.blue : Theme.surfaceDeep
                                    borderColor: modelData.on ? Theme.gold : (qm.containsMouse ? Theme.cyan : Theme.gridLine)
                                    borderWidth: modelData.on ? 2 : 1.5
                                    shadowVisible: modelData.on || qm.containsMouse
                                    shadowColor: modelData.on ? Theme.crimson : Theme.ink
                                    shadowX: 3; shadowY: 3
                                    lift: qm.pressed ? -1 : (qm.containsMouse ? 2 : 0)
                                    padLeft: 8; padRight: 8
                                    Behavior on fill { ColorAnimation { duration: 130 } }

                                    Row {
                                        anchors.fill: parent; spacing: 7
                                        PixelIcon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            kind: qTile.modelData.icon
                                            size: 22
                                            opacity: qTile.modelData.on ? 1.0 : 0.58
                                        }
                                        Column {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: Math.max(36, parent.width - 30)
                                            spacing: 1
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
                                                font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: qTile.modelData.on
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

                        // 2) Compact Sound Test Sliders Card
                        Slant {
                            width: parent.width
                            height: slCol.implicitHeight + 22
                            slant: 8
                            fill: Qt.alpha(Theme.ink, 0.45)
                            borderColor: Theme.gridLine
                            borderWidth: 1.5
                            shadowVisible: false
                            padLeft: 12; padRight: 12; padTop: 11; padBottom: 11

                            Column {
                                id: slCol; width: parent.width; spacing: 10
                                ManiaSlider {
                                    width: parent.width
                                    wheelEnabled: false
                                    text: Audio.volume > 1.0 ? "VOL+" : "VOLUME"
                                    iconKind: Audio.muted ? "muted" : "speaker"
                                    iconLevel: Audio.muted ? 0 : Math.min(1.0, Audio.volume)
                                    value: Audio.muted ? 0 : (Audio.volume / Audio.maxVolume)
                                    valueText: Audio.muted ? "MUTE" : Math.round(Audio.volume * 100) + "%"
                                    accent: Audio.muted || Audio.volume > 1.0 ? Theme.red : Theme.gold
                                    accentDeep: Audio.muted || Audio.volume > 1.0 ? Theme.crimson : Theme.goldDeep
                                    onMoved: (v) => { if (Audio.muted) Audio.setMuted(false); Audio.setVolume(v * Audio.maxVolume) }
                                }
                                ManiaSlider {
                                    visible: Brightness.available
                                    width: parent.width
                                    wheelEnabled: false
                                    text: "BRIGHT"
                                    iconKind: "sun"
                                    value: Brightness.percent
                                    accent: Theme.cyan
                                    accentDeep: Theme.cyanDeep
                                    onMoved: (v) => Brightness.setPercent(Math.max(0.05, v))
                                }
                            }
                        }

                        // 3) Crisp Equal-Width 4-Tab Segmented Bar
                        Row {
                            id: tabRow
                            width: parent.width
                            spacing: 8
                            readonly property real tw: Math.max(60, (width - spacing * 3) / 4)

                            ActionBtn {
                                width: tabRow.tw; height: 32; label: "WI-FI"
                                active: win.tab === "wifi"
                                onClicked: { win.tab = "wifi"; Network.scanWifi(false) }
                            }
                            ActionBtn {
                                width: tabRow.tw; height: 32; label: "BT"
                                active: win.tab === "bluetooth"
                                onClicked: { win.tab = "bluetooth"; Network.refreshBt() }
                            }
                            ActionBtn {
                                width: tabRow.tw; height: 32; label: "AUDIO"
                                active: win.tab === "audio"
                                onClicked: win.tab = "audio"
                            }
                            ActionBtn {
                                width: tabRow.tw; height: 32
                                label: Screenshot.recording ? "● REC" : "CAPTURE"
                                active: win.tab === "capture" && !Screenshot.recording
                                danger: Screenshot.recording
                                onClicked: win.tab = "capture"
                            }
                        }

                        // ==================== TAB: WI-FI ====================
                        Column {
                            visible: win.tab === "wifi"
                            width: parent.width
                            spacing: 8

                            Item {
                                width: parent.width; height: 28
                                Text {
                                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                                    text: "WI-FI NETWORKS (" + Network.networks.length + ")"
                                    color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                                }
                                ActionBtn {
                                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                    width: 82; height: 26; fontSize: 9
                                    label: Network.wifiScanning ? "SCAN..." : "RESCAN"
                                    onClicked: Network.scanWifi(true)
                                }
                            }

                            Slant {
                                visible: Network.wifiError.length > 0
                                width: parent.width; height: errLbl.implicitHeight + 14; slant: 6
                                fill: Qt.alpha(Theme.red, 0.25); borderColor: Theme.red; borderWidth: 1.5; shadowVisible: false
                                padLeft: 10; padRight: 10; padTop: 7; padBottom: 7
                                Text {
                                    id: errLbl; width: parent.width; wrapMode: Text.Wrap
                                    text: Network.wifiError; color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                                }
                            }

                            Repeater {
                                model: Network.networks
                                Slant {
                                    id: wCard
                                    required property var modelData
                                    readonly property bool askingPw: win.pwTarget === modelData.ssid
                                    readonly property bool busy: Network.connectingSsid === modelData.ssid
                                    width: bodyCol.width
                                    height: askingPw ? 92 : 48
                                    slant: 7
                                    fill: modelData.active ? Theme.blue : Theme.surfaceDeep
                                    borderColor: modelData.active ? Theme.gold : Theme.gridLine
                                    borderWidth: modelData.active ? 2 : 1.5
                                    shadowVisible: modelData.active
                                    shadowColor: Theme.crimson
                                    shadowX: 3; shadowY: 3
                                    padLeft: 12; padRight: 10; padTop: 6; padBottom: 6

                                    Column {
                                        anchors.fill: parent; spacing: 8
                                        Item {
                                            width: parent.width; height: 34
                                            Row {
                                                anchors.left: parent.left; anchors.right: wBtns.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 10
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
                                                        text: wCard.busy ? "CONNECTING..."
                                                            : ((wCard.modelData.active ? "CONNECTED" : (wCard.modelData.saved ? "SAVED" : "AVAILABLE"))
                                                            + (wCard.modelData.security && wCard.modelData.security !== "--" ? " • " + wCard.modelData.security : ""))
                                                        color: wCard.busy ? Theme.gold : (wCard.modelData.active ? Theme.white : Theme.textSub)
                                                        font.family: Theme.uiMonoFamily; font.pixelSize: 8
                                                    }
                                                }
                                            }
                                            Row {
                                                id: wBtns; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                                                ActionBtn {
                                                    visible: wCard.modelData.active
                                                    width: 64; height: 26; fontSize: 9
                                                    label: "DROP"; danger: true
                                                    onClicked: Network.disconnectWifi()
                                                }
                                                ActionBtn {
                                                    visible: !wCard.modelData.active
                                                    width: 64; height: 26; fontSize: 9
                                                    label: wCard.busy ? "..." : "JOIN"
                                                    active: wCard.modelData.saved
                                                    onClicked: {
                                                        if (wCard.modelData.saved || !wCard.modelData.security || wCard.modelData.security === "--") {
                                                            Network.connectWifi(wCard.modelData.ssid, "")
                                                        } else {
                                                            win.pwTarget = wCard.askingPw ? "" : wCard.modelData.ssid
                                                        }
                                                    }
                                                }
                                                ActionBtn {
                                                    visible: wCard.modelData.saved && !wCard.modelData.active
                                                    width: 34; height: 26; slant: 4; fontSize: 10
                                                    label: "✕"
                                                    onClicked: Network.forgetWifi(wCard.modelData.ssid)
                                                }
                                            }
                                        }

                                        Row {
                                            id: pwRow
                                            visible: wCard.askingPw
                                            onVisibleChanged: {
                                                if (visible) {
                                                    pwIn.text = ""
                                                    Qt.callLater(() => pwIn.forceActiveFocus())
                                                }
                                            }
                                            width: parent.width; spacing: 6
                                            Rectangle {
                                                width: parent.width - 66; height: 30; color: Theme.ink
                                                border.color: pwIn.activeFocus ? Theme.gold : Theme.cyan; border.width: 1.5
                                                TextInput {
                                                    id: pwIn
                                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                                    verticalAlignment: Text.AlignVCenter; echoMode: TextInput.Password
                                                    color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                                    onAccepted: { Network.connectWifi(wCard.modelData.ssid, text); pwIn.text = ""; win.pwTarget = "" }
                                                    Text {
                                                        visible: pwIn.text.length === 0; anchors.verticalCenter: parent.verticalCenter
                                                        text: "Wi-Fi password..."; color: Theme.textPlaceholder
                                                        font.family: Theme.uiMonoFamily; font.pixelSize: 10
                                                    }
                                                }
                                            }
                                            ActionBtn {
                                                width: 60; height: 30; fontSize: 10
                                                label: "OK"; active: true
                                                onClicked: { Network.connectWifi(wCard.modelData.ssid, pwIn.text); pwIn.text = ""; win.pwTarget = "" }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ==================== TAB: BLUETOOTH ====================
                        Column {
                            visible: win.tab === "bluetooth"
                            width: parent.width
                            spacing: 8

                            Item {
                                width: parent.width; height: 28
                                Text {
                                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                                    text: "BLUETOOTH DEVICES (" + Network.btDevices.length + ")"
                                    color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                                }
                                ActionBtn {
                                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                    width: 82; height: 26; fontSize: 9
                                    label: Network.btScanning ? "SCAN..." : "RESCAN"
                                    onClicked: Network.scanBt()
                                }
                            }

                            Text {
                                visible: Network.btDevices.length === 0
                                text: Network.btEnabled ? "No devices found — tap RESCAN." : "Bluetooth is turned off."
                                color: Theme.textSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                            }

                            Repeater {
                                model: Network.btDevices
                                Slant {
                                    id: bCard
                                    required property var modelData
                                    width: bodyCol.width; height: 48; slant: 7
                                    fill: modelData.connected ? Theme.blue : Theme.surfaceDeep
                                    borderColor: modelData.connected ? Theme.gold : Theme.gridLine
                                    borderWidth: modelData.connected ? 2 : 1.5
                                    shadowVisible: modelData.connected
                                    shadowColor: Theme.crimson; shadowX: 3; shadowY: 3
                                    padLeft: 12; padRight: 10

                                    Item {
                                        anchors.fill: parent
                                        Row {
                                            anchors.left: parent.left; anchors.right: bBtn.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                            PixelIcon { kind: "bluetooth"; size: 18; anchors.verticalCenter: parent.verticalCenter; opacity: bCard.modelData.connected ? 1.0 : 0.65 }
                                            Column {
                                                anchors.verticalCenter: parent.verticalCenter; width: Math.max(60, parent.width - 28)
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
                                        ActionBtn {
                                            id: bBtn; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                            width: 68; height: 26; fontSize: 9
                                            label: Network.btBusyMac === bCard.modelData.mac ? "..." : (bCard.modelData.connected ? "DROP" : "LINK")
                                            active: !bCard.modelData.connected
                                            danger: bCard.modelData.connected
                                            onClicked: Network.toggleBtDevice(bCard.modelData.mac, bCard.modelData.connected)
                                        }
                                    }
                                }
                            }
                        }

                        // ==================== TAB: AUDIO ====================
                        Column {
                            visible: win.tab === "audio"
                            width: parent.width
                            spacing: 12

                            Slant {
                                width: parent.width; height: outCardCol.implicitHeight + 24; slant: 8
                                fill: Theme.surfaceDeep; borderColor: Theme.gold; borderWidth: 1.5; shadowVisible: false
                                padLeft: 12; padRight: 12; padTop: 12; padBottom: 12
                                Column {
                                    id: outCardCol; width: parent.width; spacing: 10
                                    Text { text: "OUTPUT OPTIONS"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                    Row {
                                        width: parent.width; spacing: 8
                                        ActionBtn {
                                            width: (parent.width - 8) / 2; height: 30; fontSize: 10
                                            label: Audio.boostEnabled ? "150% BOOST: ON" : "150% BOOST"
                                            danger: Audio.boostEnabled
                                            onClicked: Audio.setBoostEnabled(!Audio.boostEnabled)
                                        }
                                        ActionBtn {
                                            width: (parent.width - 8) / 2; height: 30; fontSize: 10
                                            label: Audio.muted ? "UNMUTE OUTPUT" : "MUTE OUTPUT"
                                            active: Audio.muted
                                            onClicked: Audio.toggleMute()
                                        }
                                    }
                                    Repeater {
                                        model: Audio.sinks
                                        Slant {
                                            required property var modelData
                                            readonly property bool isCur: Audio.sink === modelData
                                            width: parent.width; height: 32; slant: 6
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

                            Slant {
                                visible: Audio.micAvailable
                                width: parent.width; height: micCardCol.implicitHeight + 24; slant: 8
                                fill: Theme.surfaceDeep; borderColor: Theme.green; borderWidth: 1.5; shadowVisible: false
                                padLeft: 12; padRight: 12; padTop: 12; padBottom: 12
                                Column {
                                    id: micCardCol; width: parent.width; spacing: 10
                                    Item {
                                        width: parent.width; height: 26
                                        Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "MICROPHONE"; color: Theme.green; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                        ActionBtn {
                                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                            width: 88; height: 24; fontSize: 9
                                            label: Audio.micMuted ? "UNMUTE" : "MUTE MIC"
                                            danger: Audio.micMuted
                                            onClicked: Audio.toggleMicMute()
                                        }
                                    }
                                    ManiaSlider {
                                        width: parent.width
                                        wheelEnabled: false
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
                                            width: parent.width; height: 32; slant: 6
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
                                            id: appRow
                                            required property var modelData
                                            readonly property bool appMuted: !!(appRow.modelData && appRow.modelData.audio && appRow.modelData.audio.muted)
                                            width: parent.width; spacing: 4
                                            Item {
                                                width: parent.width; height: 22
                                                Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: Audio.nodeLabel(appRow.modelData).toUpperCase(); color: Theme.white; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                                                ActionBtn {
                                                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                                    width: 68; height: 20; fontSize: 8
                                                    label: appRow.appMuted ? "MUTED" : "MUTE"
                                                    danger: appRow.appMuted
                                                    onClicked: Audio.toggleAppMute(appRow.modelData)
                                                }
                                            }
                                            ManiaSlider {
                                                width: parent.width
                                                wheelEnabled: false
                                                text: "LEVEL"
                                                value: (appRow.modelData && appRow.modelData.audio && !appRow.appMuted) ? (appRow.modelData.audio.volume / Audio.maxVolume) : 0
                                                accent: appRow.appMuted ? Theme.red : Theme.cyan
                                                accentDeep: Theme.blue
                                                onMoved: (v) => Audio.setAppVolume(appRow.modelData, v * Audio.maxVolume)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ==================== TAB: CAPTURE (Stunning 2x2 Action Cards!) ====================
                        Column {
                            visible: win.tab === "capture"
                            width: parent.width
                            spacing: 12

                            Text {
                                text: "SCREENSHOTS & RECORDING"
                                color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                            }

                            Grid {
                                width: parent.width
                                columns: 2
                                columnSpacing: 10
                                rowSpacing: 10

                                Repeater {
                                    model: [
                                        { id: "region", title: "REGION SHOT",   sub: "Drag area • PNG",     col: Theme.gold,  danger: false },
                                        { id: "screen", title: "FULL SCREEN",   sub: "Entire display • PNG",col: Theme.cyan,  danger: false },
                                        { id: "window", title: "ACTIVE WINDOW", sub: "Focused app • PNG",   col: Theme.green, danger: false },
                                        { id: "record", title: Screenshot.recording ? "STOP REC" : "RECORD 60FPS", sub: Screenshot.recording ? "Recording MP4..." : "Save video • MP4", col: Theme.red, danger: Screenshot.recording }
                                    ]
                                    Slant {
                                        id: capCard
                                        required property var modelData
                                        readonly property color iconCol: capCard.modelData.danger ? Theme.white : capCard.modelData.col
                                        width: Math.floor((parent.width - 10) / 2)
                                        height: 76
                                        slant: 8
                                        fill: capCard.modelData.danger ? Theme.red : (capM.containsMouse ? Theme.surfaceHover : Theme.surfaceDeep)
                                        borderColor: capM.containsMouse ? capCard.modelData.col : (capCard.modelData.danger ? Theme.gold : Theme.gridLine)
                                        borderWidth: capM.containsMouse || capCard.modelData.danger ? 2 : 1.5
                                        shadowVisible: capM.containsMouse || capCard.modelData.danger
                                        shadowColor: capCard.modelData.danger ? Theme.ink : Theme.crimson
                                        shadowX: 3; shadowY: 3
                                        lift: capM.pressed ? -1 : (capM.containsMouse ? 2 : 0)
                                        padLeft: 12; padRight: 10; padTop: 10; padBottom: 10
                                        Behavior on fill { ColorAnimation { duration: 110 } }

                                        Column {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width; spacing: 5
                                            Row {
                                                spacing: 8
                                                // Pure-QML vector icon (zero missing-glyph tofu in any font!)
                                                Item {
                                                    width: 16; height: 16
                                                    anchors.verticalCenter: parent.verticalCenter

                                                    // region: corner-bracket selection box
                                                    Item {
                                                        visible: capCard.modelData.id === "region"
                                                        anchors.fill: parent
                                                        Rectangle { x: 1; y: 1; width: 5; height: 2; color: capCard.iconCol }
                                                        Rectangle { x: 1; y: 1; width: 2; height: 5; color: capCard.iconCol }
                                                        Rectangle { x: 10; y: 1; width: 5; height: 2; color: capCard.iconCol }
                                                        Rectangle { x: 13; y: 1; width: 2; height: 5; color: capCard.iconCol }
                                                        Rectangle { x: 1; y: 13; width: 5; height: 2; color: capCard.iconCol }
                                                        Rectangle { x: 1; y: 10; width: 2; height: 5; color: capCard.iconCol }
                                                        Rectangle { x: 10; y: 13; width: 5; height: 2; color: capCard.iconCol }
                                                        Rectangle { x: 13; y: 10; width: 2; height: 5; color: capCard.iconCol }
                                                        Rectangle { x: 6; y: 6; width: 4; height: 4; color: capCard.iconCol }
                                                    }
                                                    // screen: display frame + stand
                                                    Item {
                                                        visible: capCard.modelData.id === "screen"
                                                        anchors.fill: parent
                                                        Rectangle { x: 1; y: 2; width: 14; height: 10; color: "transparent"; border.color: capCard.iconCol; border.width: 2 }
                                                        Rectangle { x: 4; y: 5; width: 8; height: 4; color: capCard.iconCol }
                                                        Rectangle { x: 6; y: 12; width: 4; height: 2; color: capCard.iconCol }
                                                        Rectangle { x: 4; y: 14; width: 8; height: 2; color: capCard.iconCol }
                                                    }
                                                    // window: app window with title bar
                                                    Item {
                                                        visible: capCard.modelData.id === "window"
                                                        anchors.fill: parent
                                                        Rectangle { x: 1; y: 2; width: 14; height: 12; color: "transparent"; border.color: capCard.iconCol; border.width: 2 }
                                                        Rectangle { x: 1; y: 2; width: 14; height: 4; color: capCard.iconCol }
                                                        Rectangle { x: 4; y: 8; width: 8; height: 2; color: capCard.iconCol; opacity: 0.7 }
                                                    }
                                                    // record: pulsing circle or stop square
                                                    Rectangle {
                                                        visible: capCard.modelData.id === "record"
                                                        anchors.centerIn: parent
                                                        width: Screenshot.recording ? 10 : 12
                                                        height: Screenshot.recording ? 10 : 12
                                                        radius: Screenshot.recording ? 1 : 6
                                                        color: capCard.iconCol
                                                    }
                                                }
                                                Text {
                                                    text: capCard.modelData.title
                                                    color: capCard.modelData.danger ? Theme.white : Theme.gold
                                                    font.family: Theme.displayFamily; font.pixelSize: 11
                                                    anchors.verticalCenter: parent.verticalCenter
                                                }
                                            }
                                            Text {
                                                width: parent.width; elide: Text.ElideRight
                                                text: capCard.modelData.sub
                                                color: capCard.modelData.danger ? Theme.white : Theme.textSub
                                                font.family: Theme.uiMonoFamily; font.pixelSize: 9
                                            }
                                        }

                                        MouseArea {
                                            id: capM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                ShellState.closePanel()
                                                if (capCard.modelData.id === "record") Screenshot.toggleRecording()
                                                else Screenshot.captureDelayed(capCard.modelData.id, 420)
                                            }
                                        }
                                    }
                                }
                            }

                            Slant {
                                visible: Screenshot.lastShotPath.length > 0
                                width: parent.width; height: 42; slant: 7
                                fill: Theme.ink; borderColor: Theme.cyan; borderWidth: 1.5; shadowVisible: false
                                padLeft: 10; padRight: 8

                                Item {
                                    anchors.fill: parent
                                    Column {
                                        anchors.left: parent.left; anchors.right: cpBtn.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                        Text { text: "LAST SAVED"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 8; font.bold: true }
                                        Text {
                                            width: parent.width; elide: Text.ElideMiddle
                                            text: Screenshot.lastShotPath
                                            color: Theme.cyan; font.family: Theme.uiMonoFamily; font.pixelSize: 9
                                        }
                                    }
                                    ActionBtn {
                                        id: cpBtn; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        width: 56; height: 24; fontSize: 9; label: "COPY"
                                        onClicked: Clipboard.copyText(Screenshot.lastShotPath, "PATH")
                                    }
                                }
                            }
                        }
                    }
                }

                // Single clean right-edge scrollbar wired directly to `mainFlick`!
                ManiaScrollBar {
                    flick: mainFlick
                }
            }
        }
    }
}
