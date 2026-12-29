import QtQuick
import qs.theme
import qs.components
import qs.services

// Control Center Home Bento:
//   - 2x3 split-action Quick Tiles (toggle left / › drill-in right)
//   - Timed popovers for DND & Keep Awake (right-click or ›)
//   - Compact secondary pills row (Airplane, OS Sync, Mic Mute, Edit Desktop)
//   - Unified Sound & Display card (wheelEnabled: false on every slider!)
//   - Smart Now Playing mini-card (collapses when idle)
//   - 4-button Quick Capture strip (+ live REC timer & studio ›)
Column {
    id: home

    required property var host
    width: parent ? parent.width : 420
    spacing: 10

    property string miniPop: ""   // "" | "dnd" | "caffeine"

    // 1) 2x3 Split-Action Quick Tiles Grid
    Grid {
        width: parent.width
        columns: 2
        columnSpacing: 8
        rowSpacing: 8
        readonly property real tileW: Math.floor((width - columnSpacing) / 2)

        CcSplitTile {
            width: parent.tileW
            title: "Wi-Fi"
            subtitle: !Network.nmAvailable ? "Unavailable"
                : (!Network.wifiEnabled ? "Off"
                : (Network.connectedSsid.length > 0 ? Network.connectedSsid
                : (Network.wifiScanning ? "Scanning..." : "Not linked")))
            active: Network.wifiEnabled && Network.connectedSsid.length > 0
            showSignal: true
            signalPct: Network.wifiEnabled ? Network.signal : 0
            onToggled: Network.toggleWifi()
            onOpened: home.host.navigate("wifi")
        }

        CcSplitTile {
            width: parent.tileW
            title: "Bluetooth"
            subtitle: !Network.btAvailable ? "Unavailable"
                : (!Network.btEnabled ? "Off"
                : (Network.btConnectedCount > 0 ? (Network.btConnectedCount + " Linked") : "Ready"))
            active: Network.btEnabled
            iconKind: "bluetooth"
            onToggled: Network.toggleBt()
            onOpened: home.host.navigate("bluetooth")
        }

        CcSplitTile {
            width: parent.tileW
            title: "Night Light"
            subtitle: Network.nightLightOn ? (Network.nightLightTemp + "K") : "Off"
            active: Network.nightLightOn
            accentColor: Theme.secondaryDeep
            iconKind: "moon"
            onToggled: Network.toggleNightLight()
            onOpened: home.host.navigate("display")
        }

        CcSplitTile {
            width: parent.tileW
            title: "Do Not Disturb"
            subtitle: Notifs.dnd ? Notifs.dndRemainingText : "Off"
            active: Notifs.dnd
            accentColor: Theme.crimson
            iconKind: "bell"
            onToggled: Notifs.toggleDnd()
            onOpened: home.miniPop = (home.miniPop === "dnd" ? "" : "dnd")
            onContextClicked: home.miniPop = (home.miniPop === "dnd" ? "" : "dnd")
        }

        CcSplitTile {
            width: parent.tileW
            title: "Keep Awake"
            subtitle: Power.caffeineActive ? Power.caffeineRemainingText : "Off"
            active: Power.caffeineActive
            accentColor: Theme.infoDeep
            iconKind: "sun"
            onToggled: Power.toggleCaffeine()
            onOpened: home.miniPop = (home.miniPop === "caffeine" ? "" : "caffeine")
            onContextClicked: home.miniPop = (home.miniPop === "caffeine" ? "" : "caffeine")
        }

        CcSplitTile {
            width: parent.tileW
            title: "Power Mode"
            subtitle: Power.profilesAvailable ? Power.profileLabel(Power.activeProfile)
                : (Power.hasBattery ? (Power.percentage + "% " + Power.statusText) : "AC Power")
            active: Power.activeProfile === "performance"
            accentColor: Theme.crimson
            glyph: Power.activeProfile === "power-saver" ? "◇" : (Power.activeProfile === "performance" ? "◆" : "◈")
            onToggled: {
                if (Power.profilesAvailable) Power.cycleProfile()
                else home.host.navigate("power")
            }
            onOpened: home.host.navigate("power")
        }
    }

    // Inline timed popover for DND / Keep Awake
    CcSectionCard {
        visible: home.miniPop === "dnd" || home.miniPop === "caffeine"
        title: home.miniPop === "dnd" ? "DO NOT DISTURB TIMER" : "KEEP AWAKE (CAFFEINE) TIMER"
        titleColor: Theme.cyan
        pad: 10

        Row {
            width: parent.width
            spacing: 6
            readonly property var dndOpts: [
                { l: "Off", m: 0 }, { l: "30m", m: 30 }, { l: "1h", m: 60 }, { l: "2h", m: 120 }, { l: "Always", m: -1 }
            ]
            readonly property var cafOpts: [
                { l: "Off", m: 0 }, { l: "15m", m: 15 }, { l: "30m", m: 30 }, { l: "1h", m: 60 }, { l: "Always", m: -1 }
            ]
            readonly property var opts: home.miniPop === "dnd" ? dndOpts : cafOpts
            readonly property real bw: Math.floor((width - (opts.length - 1) * spacing) / opts.length)

            Repeater {
                model: parent.opts
                CcActionBtn {
                    required property var modelData
                    width: parent.bw
                    height: 26
                    label: modelData.l
                    active: home.miniPop === "dnd"
                        ? (modelData.m === 0 ? !Notifs.dnd : (modelData.m === -1 ? (Notifs.dnd && !Notifs._dndTimed) : false))
                        : (Power.caffeineMode === modelData.m)
                    onClicked: {
                        if (home.miniPop === "dnd") Notifs.setDndForMinutes(modelData.m)
                        else Power.setCaffeineMinutes(modelData.m)
                        home.miniPop = ""
                    }
                }
            }
        }
    }

    // 2) Compact Secondary Pills Row
    Row {
        width: parent.width
        spacing: 6
        readonly property real pw: Math.floor((width - 18) / 4)

        CcActionBtn {
            width: parent.pw; height: 26; fontSize: 9
            label: "AIRPLANE"
            active: Network.airplaneMode
            danger: Network.airplaneMode
            onClicked: Network.toggleAirplane()
        }
        CcActionBtn {
            width: parent.pw; height: 26; fontSize: 9
            label: "OS SYNC"
            active: ThemeEngine.enabled
            onClicked: {
                ThemeEngine.setProp("enabled", !ThemeEngine.enabled, false)
                if (ThemeEngine.enabled) ThemeEngine.applyNow(true)
            }
        }
        CcActionBtn {
            width: parent.pw; height: 26; fontSize: 9
            label: Audio.micMuted ? "MIC OFF" : "MIC ON"
            danger: Audio.micAvailable && Audio.micMuted
            active: Audio.micAvailable && !Audio.micMuted
            enabledBtn: Audio.micAvailable
            onClicked: Audio.toggleMicMute()
        }
        CcActionBtn {
            width: parent.pw; height: 26; fontSize: 9
            label: "EDIT DESK"
            onClicked: {
                if (!Depth.enabled) Depth.toggle()
                ShellState.closePanel()
                Depth.enterEditMode()
            }
        }
    }

    // 3) Unified Sound & Display Card (wheelEnabled: false on every slider!)
    CcSectionCard {
        title: "SOUND & DISPLAY"
        titleColor: Theme.gold

        // Master Volume + Audio Studio shortcut
        Item {
            width: parent.width
            height: 54

            ManiaSlider {
                anchors.left: parent.left
                anchors.right: mixBtn.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: Audio.muted ? "MUTED" : (Audio.boostEnabled && Audio.volume > 1.0 ? "BOOST!" : "VOLUME")
                iconKind: Audio.muted ? "muted" : "speaker"
                iconLevel: Audio.shown
                value: Audio.shown / Audio.maxVolume
                valueText: Audio.muted ? "MUTE" : (Math.round(Audio.shown * 100) + "%")
                accent: Audio.muted ? Theme.red : (Audio.volume > 1.0 ? Theme.warning : Theme.cyan)
                accentDeep: Audio.muted ? Theme.crimson : Theme.blue
                wheelEnabled: false
                onMoved: (v) => {
                    if (Audio.muted && v > 0.01) Audio.setMuted(false)
                    Audio.setVolume(v * Audio.maxVolume)
                }
            }

            CcActionBtn {
                id: mixBtn
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                width: 52
                height: 26
                label: "MIX ›"
                fontSize: 9
                onClicked: home.host.navigate("audio")
            }
        }

        // Microphone Slider
        ManiaSlider {
            visible: Audio.micAvailable
            width: parent.width
            text: Audio.micMuted ? "MIC MUTED" : "MICROPHONE"
            glyph: Audio.micMuted ? "⊘" : "◉"
            value: Audio.micMuted ? 0 : Audio.micVolume
            valueText: Audio.micMuted ? "MUTE" : (Math.round(Audio.micVolume * 100) + "%")
            accent: Audio.micMuted ? Theme.red : Theme.green
            accentDeep: Audio.micMuted ? Theme.crimson : Theme.greenDeep
            wheelEnabled: false
            onMoved: (v) => {
                if (Audio.micMuted && v > 0.01) Audio.setMicMuted(false)
                Audio.setMicVolume(v)
            }
        }

        // Brightness Slider
        Item {
            visible: Brightness.available
            width: parent.width
            height: 54

            ManiaSlider {
                anchors.left: parent.left
                anchors.right: dispBtn.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: "BRIGHTNESS"
                iconKind: "sun"
                value: Brightness.percent
                accent: Theme.gold
                accentDeep: Theme.goldDeep
                wheelEnabled: false
                onMoved: (v) => Brightness.setPercent(v)
            }

            CcActionBtn {
                id: dispBtn
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                width: 52
                height: 26
                label: "WARM ›"
                fontSize: 9
                onClicked: home.host.navigate("display")
            }
        }
    }

    // 4) Smart Now Playing Mini-Card (collapses completely when idle!)
    CcSectionCard {
        visible: Media.hasPlayer
        title: ""
        pad: 10

        Row {
            width: parent.width
            spacing: 10

            Rectangle {
                width: 48
                height: 48
                color: Theme.ink
                border.color: Media.playing ? Theme.gold : Theme.gridLine
                border.width: 1.5
                clip: true

                Image {
                    visible: Media.artUrl.length > 0
                    anchors.fill: parent
                    source: Media.artUrl
                    sourceSize.width: 128
                    sourceSize.height: 128
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                }
                PixelIcon {
                    visible: Media.artUrl.length === 0
                    anchors.centerIn: parent
                    kind: "note"
                    size: 24
                }
            }

            Column {
                width: Math.max(80, parent.width - 58)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                Row {
                    width: parent.width
                    spacing: 6
                    Text {
                        width: Math.max(40, parent.width - (Media.playerCount > 1 ? 68 : 0))
                        text: Media.title || "Unknown Track"
                        color: Theme.uiText
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 11
                        font.bold: true
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                    CcActionBtn {
                        visible: Media.playerCount > 1
                        width: 66
                        height: 18
                        fontSize: 9
                        iconKind: "swap"
                        iconSize: 10
                        label: (Media.source || "SRC").slice(0, 5).toUpperCase()
                        onClicked: Media.nextPlayer()
                    }
                }

                Text {
                    width: parent.width
                    text: Media.artist || Media.source || (Media.playing ? "Playing" : "Paused")
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Row {
                    spacing: 5
                    CcActionBtn { width: 32; height: 22; iconKind: "prev"; iconSize: 11; onClicked: Media.previous() }
                    CcActionBtn { width: 42; height: 22; active: Media.playing; iconKind: Media.playing ? "pause" : "play"; iconSize: 11; onClicked: Media.toggle() }
                    CcActionBtn { width: 32; height: 22; iconKind: "next"; iconSize: 11; onClicked: Media.next() }
                    CcActionBtn { visible: Media.shuffleSupported; width: 32; height: 22; active: Media.shuffle; iconKind: "shuffle"; iconSize: 11; onClicked: Media.toggleShuffle() }
                    CcActionBtn { visible: Media.loopSupported; width: 32; height: 22; active: Media.loopState !== 0; iconKind: Media.loopState === 1 ? "loop_one" : "loop"; iconSize: 11; onClicked: Media.cycleLoop() }
                }
            }
        }

        // Thin interactive seek bar (or LIVE status line)
        Rectangle {
            width: parent.width
            height: 6
            color: Theme.track
            border.color: Theme.ink
            border.width: 1

            Rectangle {
                height: parent.height - 2
                y: 1; x: 1
                width: Math.max(0, (parent.width - 2) * (Media.hasTimeline ? Media.progress : (Media.playing ? 1 : 0)))
                color: Media.playing ? Theme.cyan : Theme.gridLine
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                enabled: Media.canSeek
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: (m) => Media.seekFraction(Math.max(0, Math.min(1, m.x / Math.max(1, width))))
            }
        }
    }

    // 5) Quick Capture Strip (4 crisp buttons + Studio ›)
    Row {
        width: parent.width
        spacing: 6
        readonly property real bw: Math.floor((width - 44 - 24) / 4)

        CcActionBtn {
            width: parent.bw; height: 30; fontSize: 10
            label: "REGION"
            onClicked: { ShellState.closePanel(); Screenshot.captureDelayed("region", 380) }
        }
        CcActionBtn {
            width: parent.bw; height: 30; fontSize: 10
            label: "WINDOW"
            onClicked: { ShellState.closePanel(); Screenshot.captureDelayed("window", 380) }
        }
        CcActionBtn {
            width: parent.bw; height: 30; fontSize: 10
            label: "SCREEN"
            onClicked: { ShellState.closePanel(); Screenshot.captureDelayed("screen", 380) }
        }
        CcActionBtn {
            width: parent.bw; height: 30; fontSize: 10
            danger: Screenshot.recording
            label: Screenshot.recording ? ("■ " + Screenshot.recordingTimeText) : "● REC"
            onClicked: {
                if (!Screenshot.recording) ShellState.closePanel()
                Screenshot.toggleRecording()
            }
        }
        CcActionBtn {
            width: 44; height: 30; fontSize: 11
            label: "⋯ ›"
            onClicked: home.host.navigate("capture")
        }
    }
}
