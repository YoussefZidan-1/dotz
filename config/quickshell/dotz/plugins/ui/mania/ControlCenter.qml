import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services
import qs.core.kit
import "controlcenter"

// Redesigned Sonic Mania Control Center — Home Bento + Slide-In Drill-In Subpages.
// Zero idle polling (`activePanel` flips false on close & destroy), zero Canvas FBOs,
// lazy Loader subpages (created ONLY when navigated to), full keyboard nav.
Item {
    id: win
    anchors.fill: parent
    readonly property ShellScreen screen: ShellState.screen ?? Quickshell.screens[0]
    visible: win.shown || win.keepOpen

    readonly property bool shown: ShellState.panel === "controlCenter"
    property bool entered: false
    property bool keepOpen: false
    property string page: "home"      // "home" | "wifi" | "bluetooth" | "audio" | "capture" | "display" | "power"
    property int slideDir: 1          // 1 = drill-in from right, -1 = pop back from left
    property bool ipCopiedFlash: false
    property bool hasActiveTextInput: false

    readonly property real screenW: win.width > 0 ? win.width : (win.screen ? win.screen.width : 1280)
    readonly property real screenH: win.height > 0 ? win.height : (win.screen ? win.screen.height : 720)
    readonly property real sideMargin: Math.round(Math.max(10, Math.min(22, screenW * 0.016)))
    readonly property real bottomMargin: Math.round(Math.max(10, Math.min(24, screenH * 0.024)))
    readonly property real topMargin: Math.round(Math.max(76, Math.min(82, screenH * 0.072)))
    readonly property real drawerW: Math.round(Math.min(Math.max(460, Math.min(500, screenW * 0.36)), Math.max(300, screenW - sideMargin * 2)))

    readonly property var pageTitles: ({
        home: "CONTROL",
        wifi: "WI-FI",
        bluetooth: "BLUETOOTH",
        audio: "AUDIO STUDIO",
        capture: "CAPTURE",
        display: "DISPLAY & NIGHT",
        power: "POWER"
    })

    function navigate(target) {
        const next = String(target || "home")
        if (next === win.page) return
        win.slideDir = (next === "home") ? -1 : 1
        win.page = next
        win.hasActiveTextInput = false
        mainFlick.contentY = 0
        if (next === "wifi") {
            Network.scanWifi(false)
            Network.refreshWifiInfo()
        } else if (next === "bluetooth") {
            Network.refreshBt()
        } else if (next === "power") {
            Power.refresh()
        }
        if (!Config.reducedMotion) slideAnim.restart()
    }

    function goBackOrClose() {
        if (win.page === "wifi" && wifiLoader.item && wifiLoader.item.handleEscape && wifiLoader.item.handleEscape()) return
        if (win.page !== "home") win.navigate("home")
        else ShellState.closePanel()
    }

    function openPanel() {
        closeTimer.stop()
        win.keepOpen = true
        win.page = "home"
        win.hasActiveTextInput = false
        mainFlick.contentY = 0
        Network.activePanel = true
        Network.refreshStatus()
        Power.activePanel = true
        Power.refresh()
        Compositor.queryKeyboardState()
        win.entered = false
        Qt.callLater(() => { if (win.shown) win.entered = true })
        keyFocus.forceActiveFocus()
    }

    function closePanel() {
        win.entered = false
        Network.activePanel = false
        Power.activePanel = false
        closeTimer.restart()
    }

    Timer { id: closeTimer; interval: 220; onTriggered: { if (!win.shown) { win.keepOpen = false; win.page = "home" } } }
    Timer { id: ipFlashTimer; interval: 1400; onTriggered: win.ipCopiedFlash = false }

    onShownChanged: {
        if (shown) win.openPanel()
        else win.closePanel()
    }
    Component.onCompleted: {
        if (win.shown) win.openPanel()
    }
    Component.onDestruction: {
        Network.activePanel = false
        Power.activePanel = false
    }

    // Dim backdrop click-to-close
    Rectangle {
        anchors.fill: parent
        color: Theme.dim
        opacity: win.entered ? 0.34 : 0.0
        Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 190 } }
        MouseArea { anchors.fill: parent; onClicked: ShellState.closePanel() }
    }

    // Keyboard navigation scope
    Item {
        id: keyFocus
        anchors.fill: parent
        focus: win.shown

        Keys.onPressed: (ev) => {
            if (ev.key === Qt.Key_Escape) {
                win.goBackOrClose()
                ev.accepted = true
                return
            }
            if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_R) {
                if (win.page === "wifi") Network.scanWifi(true)
                else if (win.page === "bluetooth") Network.scanBt()
                else Network.refreshAll()
                ev.accepted = true
                return
            }
            if (!win.hasActiveTextInput && win.page === "home") {
                const map = { 49: "wifi", 50: "bluetooth", 51: "audio", 52: "capture", 53: "display", 54: "power" }
                if (map[ev.key]) {
                    win.navigate(map[ev.key])
                    ev.accepted = true
                }
            }
        }

        // Main floating Control Center drawer with signature lagging crimson shadow
        Item {
            id: drawerWrap
            x: win.screenW - win.drawerW - win.sideMargin + (win.entered ? 0 : 48)
            y: win.topMargin
            width: win.drawerW
            height: Math.min(win.screenH - win.topMargin - win.bottomMargin, Math.max(380, win.screenH * 0.86))
            opacity: win.entered ? 1.0 : 0.0

            Behavior on x { enabled: !Config.reducedMotion; SpringAnimation { spring: 5.5; damping: 0.38 } }
            Behavior on opacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

            // Lagging crimson backing
            Rectangle {
                x: 8; y: 8
                width: parent.width; height: parent.height
                color: Theme.crimson
                border.color: Theme.ink
                border.width: Theme.chromeIsSlanted ? 3 : 0
                visible: Theme.chromeHasHardShadow
                Behavior on x { enabled: !Config.reducedMotion; SpringAnimation { spring: 3.2; damping: 0.42 } }
            }

            // Main drawer frame
            PanelFrame {
                anchors.fill: parent
                showRings: !Config.reducedMotion && win.entered
                animActive: win.entered
                padding: 12
                borderWidth: Theme.chromeIsSlanted ? 3 : 1.5
                showShadow: false

                // ---- FIXED HEADER (~48px) ----
                Item {
                    id: headerBar
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 44

                    CcActionBtn {
                        id: backBtn
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34
                        height: 30
                        label: win.page === "home" ? "×" : "‹"
                        fontSize: 15
                        onClicked: win.goBackOrClose()
                    }

                    Text {
                        anchors.left: backBtn.right
                        anchors.leftMargin: 10
                        anchors.right: batPill.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: win.pageTitles[win.page] || "CONTROL"
                        color: Theme.gold
                        font.family: Theme.displayFamily
                        font.pixelSize: 19
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        id: batPill
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: batTxt.implicitWidth + 16
                        height: 24
                        color: Theme.surfaceDeep
                        border.color: Power.hasBattery && Power.charging ? Theme.green : (Network.online ? Theme.cyan : Theme.gridLine)
                        border.width: 1.5

                        Row {
                            id: batTxt
                            anchors.centerIn: parent
                            spacing: 4
                            DotzIcon {
                                visible: Power.hasBattery && Power.charging
                                anchors.verticalCenter: parent.verticalCenter
                                kind: "bolt"
                                size: 11
                                color: Theme.green
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Power.hasBattery
                                    ? (Power.percentage + "%")
                                    : (Network.online ? "● ONLINE" : "○ OFFLINE")
                                color: Power.hasBattery && Power.charging ? Theme.green : (Network.online ? Theme.cyan : Theme.uiTextSub)
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                    }
                }

                // ---- SLIM STATUS STRIP (Home only, ~26px) ----
                Item {
                    id: statusStrip
                    visible: win.page === "home"
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: headerBar.bottom
                    anchors.topMargin: 4
                    height: visible ? 24 : 0

                    Rectangle {
                        anchors.fill: parent
                        color: Theme.surfaceDeep
                        border.color: Theme.gridLine
                        border.width: 1
                    }

                    Row {
                        id: statusLeftRow
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Rectangle {
                            width: 7; height: 7; radius: 3.5
                            anchors.verticalCenter: parent.verticalCenter
                            color: Network.online ? Theme.green : Theme.red
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.ipCopiedFlash
                                ? "IP COPIED!"
                                : (Network.ethernetConnected ? ("ETHERNET" + (Network.ipAddress ? (" · " + Network.ipAddress) : ""))
                                : (Network.connectedSsid ? (Network.connectedSsid + (Network.ipAddress ? (" · " + Network.ipAddress) : ""))
                                : "OFFLINE"))
                            color: win.ipCopiedFlash ? Theme.gold : Theme.uiTextSub
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 10
                            font.bold: true
                            elide: Text.ElideRight
                            width: Math.min(270, implicitWidth)
                            textFormat: Text.PlainText
                        }
                    }

                    MouseArea {
                        x: statusLeftRow.x
                        y: statusLeftRow.y
                        width: statusLeftRow.width
                        height: statusLeftRow.height
                        enabled: Network.ipAddress.length > 0
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            Clipboard.copyText(Network.ipAddress, "IPv4", false)
                            win.ipCopiedFlash = true
                            ipFlashTimer.restart()
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Rectangle {
                            visible: Compositor.capsLockOn
                            width: 16; height: 16
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.gold
                            Text { anchors.centerIn: parent; text: "A"; color: Theme.ink; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Compositor.kbLayout || "KB"
                            color: Theme.cyan
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 10
                            font.bold: true
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Compositor.switchLayout()
                            }
                        }
                    }
                }

                // ---- SCROLLABLE MAIN STAGE ----
                Flickable {
                    id: mainFlick
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.top: statusStrip.visible ? statusStrip.bottom : headerBar.bottom
                    anchors.topMargin: 8
                    anchors.bottom: footerBar.top
                    anchors.bottomMargin: 8
                    contentWidth: width
                    contentHeight: stageCol.height + 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Item {
                        id: stageCol
                        width: mainFlick.width
                        height: activePageHeight

                        readonly property real activePageHeight: {
                            if (win.page === "home") return homePage.implicitHeight
                            if (wifiLoader.item) return wifiLoader.item.implicitHeight
                            if (btLoader.item) return btLoader.item.implicitHeight
                            if (audioLoader.item) return audioLoader.item.implicitHeight
                            if (capLoader.item) return capLoader.item.implicitHeight
                            if (dispLoader.item) return dispLoader.item.implicitHeight
                            if (powLoader.item) return powLoader.item.implicitHeight
                            return 200
                        }

                        property real slideX: 0
                        transform: Translate { x: stageCol.slideX }

                        NumberAnimation {
                            id: slideAnim
                            target: stageCol
                            property: "slideX"
                            from: win.slideDir * 28
                            to: 0
                            duration: 170
                            easing.type: Easing.OutCubic
                        }

                        CcHomePage {
                            id: homePage
                            visible: win.page === "home"
                            width: stageCol.width
                            host: win
                        }

                        Loader {
                            id: wifiLoader
                            width: stageCol.width
                            active: win.page === "wifi"
                            source: active ? "controlcenter/CcWifiPage.qml" : ""
                            onLoaded: if (item && item.hasOwnProperty("host")) item.host = win
                        }
                        Loader {
                            id: btLoader
                            width: stageCol.width
                            active: win.page === "bluetooth"
                            source: active ? "controlcenter/CcBluetoothPage.qml" : ""
                            onLoaded: if (item && item.hasOwnProperty("host")) item.host = win
                        }
                        Loader {
                            id: audioLoader
                            width: stageCol.width
                            active: win.page === "audio"
                            source: active ? "controlcenter/CcAudioPage.qml" : ""
                            onLoaded: if (item && item.hasOwnProperty("host")) item.host = win
                        }
                        Loader {
                            id: capLoader
                            width: stageCol.width
                            active: win.page === "capture"
                            source: active ? "controlcenter/CcCapturePage.qml" : ""
                            onLoaded: if (item && item.hasOwnProperty("host")) item.host = win
                        }
                        Loader {
                            id: dispLoader
                            width: stageCol.width
                            active: win.page === "display"
                            source: active ? "controlcenter/CcDisplayPage.qml" : ""
                            onLoaded: if (item && item.hasOwnProperty("host")) item.host = win
                        }
                        Loader {
                            id: powLoader
                            width: stageCol.width
                            active: win.page === "power"
                            source: active ? "controlcenter/CcPowerPage.qml" : ""
                            onLoaded: if (item && item.hasOwnProperty("host")) item.host = win
                        }
                    }
                }

                ManiaScrollBar { flick: mainFlick }

                // ---- FIXED FOOTER BAR (~38px) ----
                Item {
                    id: footerBar
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 36

                    Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Theme.gridLine }

                    Row {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        spacing: 6
                        readonly property real fw: Math.floor((width - 18) / 4)

                        CcActionBtn {
                            visible: !Screenshot.recording
                            width: parent.fw; height: 28; fontSize: 9
                            label: "SETTINGS"
                            onClicked: { ShellState.closePanel(); ShellState.openSettings("home") }
                        }
                        CcActionBtn {
                            visible: Screenshot.recording
                            width: parent.fw; height: 28; fontSize: 9
                            danger: true
                            label: "■ " + Screenshot.recordingTimeText
                            onClicked: Screenshot.toggleRecording()
                        }
                        CcActionBtn {
                            width: parent.fw; height: 28; fontSize: 9
                            label: "TASKS"
                            onClicked: { ShellState.closePanel(); TaskMgr.openWindow() }
                        }
                        CcActionBtn {
                            width: parent.fw; height: 28; fontSize: 9
                            label: "LOCK"
                            onClicked: { ShellState.closePanel(); ShellState.lockScreen() }
                        }
                        CcActionBtn {
                            width: parent.fw; height: 28; fontSize: 9
                            danger: false
                            label: "POWER"
                            onClicked: ShellState.openPanel("power")
                        }
                    }
                }
            }
        }
    }
}
