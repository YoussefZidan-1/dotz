import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services

// Sleek macOS/iOS-inspired frosted glass Control Center for Dotz OS.
// Showcases upgraded Audio (output/boost/mic/devices/per-app mixer),
// MPRIS (multi-player/shuffle/loop), Network, and Screenshot/Recorder!
PanelWindow {
    id: win
    screen: ShellState.overlayScreen()
    anchors { top: true; right: true; bottom: true; left: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dotz-os-cc"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    Component.onCompleted: {
        Network.activePanel = true
        Network.refreshAll()
    }
    Component.onDestruction: Network.activePanel = false

    MouseArea {
        anchors.fill: parent
        onClicked: ShellState.closePanel()
    }

    component PillToggle: Rectangle {
        id: pt
        property string label: ""
        property string sub: ""
        property bool active: false
        signal clicked()
        height: 48
        radius: 12
        color: pt.active ? Theme.blue : Qt.alpha(Theme.tagFill, 0.85)
        border.color: pt.active ? Qt.alpha(Theme.white, 0.25) : Qt.alpha(Theme.outline, 0.5)
        border.width: 1
        Behavior on color { ColorAnimation { duration: 140 } }

        Column {
            anchors.left: parent.left; anchors.leftMargin: 12
            anchors.right: parent.right; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            Text { text: pt.label; color: pt.active ? Theme.white : Theme.uiText; font.family: Theme.bodyFamily; font.pixelSize: 12; font.weight: Font.DemiBold; elide: Text.ElideRight; width: parent.width }
            Text { visible: pt.sub.length > 0; text: pt.sub; color: pt.active ? Qt.alpha(Theme.white, 0.82) : Theme.uiTextSub; font.family: Theme.bodyFamily; font.pixelSize: 10; elide: Text.ElideRight; width: parent.width }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pt.clicked() }
    }

    component CapsuleSlider: Item {
        id: cs
        property string label: ""
        property real value: 0
        property real maxValue: 1.0
        property string valueText: Math.round(value * 100) + "%"
        property color fillColor: Theme.blue
        signal moved(real v)
        height: 40
        width: parent ? parent.width : 280

        Column {
            anchors.fill: parent; spacing: 5
            Item {
                width: parent.width; height: 14
                Text { anchors.left: parent.left; text: cs.label; color: Theme.uiTextSub; font.family: Theme.bodyFamily; font.pixelSize: 11; font.weight: Font.Medium }
                Text { anchors.right: parent.right; text: cs.valueText; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
            }
            Rectangle {
                id: track
                width: parent.width; height: 18; radius: 9
                color: Qt.alpha(Theme.track, 0.92)
                border.color: Qt.alpha(Theme.outline, 0.45); border.width: 1
                clip: true
                Rectangle {
                    height: parent.height; radius: 9
                    width: Math.max(0, Math.min(parent.width, parent.width * (cs.maxValue > 0 ? cs.value / cs.maxValue : 0)))
                    color: cs.fillColor
                    Behavior on width { NumberAnimation { duration: 70 } }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    function emitVal(mx) {
                        const f = Math.max(0, Math.min(1, mx / Math.max(1, track.width)))
                        cs.moved(f * cs.maxValue)
                    }
                    onPressed: (m) => emitVal(m.x)
                    onPositionChanged: (m) => { if (pressed) emitVal(m.x) }
                }
            }
        }
    }

    Rectangle {
        id: card
        anchors.top: parent.top; anchors.topMargin: 52
        anchors.right: parent.right; anchors.rightMargin: 12
        width: 348
        height: Math.min(win.height - 72, flickCol.implicitHeight + 32)
        radius: 18
        color: Qt.alpha(Theme.panel, 0.92)
        border.color: Qt.alpha(Theme.outline, 0.72)
        border.width: 1
        clip: true

        Flickable {
            anchors.fill: parent; anchors.margins: 16
            contentHeight: flickCol.implicitHeight
            clip: true

            Column {
                id: flickCol
                width: parent.width
                spacing: 12

                // Quick connectivity pills
                Grid {
                    width: parent.width; columns: 2; spacing: 8
                    PillToggle {
                        width: (parent.width - 8) / 2
                        label: "Wi-Fi"
                        sub: Network.wifiEnabled ? (Network.connectedSsid || "On") : "Off"
                        active: Network.wifiEnabled
                        onClicked: Network.toggleWifi()
                    }
                    PillToggle {
                        width: (parent.width - 8) / 2
                        label: "Bluetooth"
                        sub: Network.btEnabled ? (Network.btConnectedCount > 0 ? Network.btConnectedCount + " connected" : "On") : "Off"
                        active: Network.btEnabled
                        onClicked: Network.toggleBt()
                    }
                    PillToggle {
                        width: (parent.width - 8) / 2
                        label: "Focus / DND"
                        sub: Notifs.dnd ? "Muted" : "Allow alerts"
                        active: Notifs.dnd
                        onClicked: Notifs.toggleDnd()
                    }
                    PillToggle {
                        width: (parent.width - 8) / 2
                        label: "Night Shift"
                        sub: Network.nightLightOn ? "Warm 4200K" : "Off"
                        active: Network.nightLightOn
                        onClicked: Network.toggleNightLight()
                    }
                }

                // Display brightness
                Rectangle {
                    width: parent.width; height: brCol.implicitHeight + 20; radius: 14
                    color: Qt.alpha(Theme.tagFill, 0.55)
                    border.color: Qt.alpha(Theme.outline, 0.35); border.width: 1
                    Column {
                        id: brCol; anchors.fill: parent; anchors.margins: 10
                        CapsuleSlider {
                            label: "Display"
                            value: Brightness.percent
                            maxValue: 1.0
                            fillColor: Theme.gold
                            onMoved: (v) => Brightness.setPercent(v)
                        }
                    }
                }

                // Audio Output + 150% Boost + Microphone + Sink Switcher + Per-App Mixer
                Rectangle {
                    width: parent.width; height: audCol.implicitHeight + 20; radius: 14
                    color: Qt.alpha(Theme.tagFill, 0.55)
                    border.color: Qt.alpha(Theme.outline, 0.35); border.width: 1
                    Column {
                        id: audCol; width: parent.width - 20; x: 10; y: 10; spacing: 10

                        CapsuleSlider {
                            label: Audio.muted ? "Sound (Muted)" : ("Sound • " + (Audio.sinkName || "Output"))
                            value: Audio.shown
                            maxValue: Audio.maxVolume
                            valueText: Math.round(Audio.shown * 100) + "%"
                            fillColor: Audio.volume > 1.0 ? Theme.red : Theme.blue
                            onMoved: (v) => Audio.setVolume(v)
                        }

                        Row {
                            spacing: 6
                            Rectangle {
                                width: muteLbl.implicitWidth + 18; height: 24; radius: 12
                                color: Audio.muted ? Theme.red : Qt.alpha(Theme.panel, 0.7)
                                border.color: Qt.alpha(Theme.outline, 0.5); border.width: 1
                                Text { id: muteLbl; anchors.centerIn: parent; text: Audio.muted ? "Unmute" : "Mute"; color: Audio.muted ? Theme.white : Theme.uiText; font.family: Theme.bodyFamily; font.pixelSize: 10; font.weight: Font.Medium }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Audio.toggleMute() }
                            }
                            Rectangle {
                                width: boostLbl.implicitWidth + 18; height: 24; radius: 12
                                color: Audio.boostEnabled ? Theme.red : Qt.alpha(Theme.panel, 0.7)
                                border.color: Qt.alpha(Theme.outline, 0.5); border.width: 1
                                Text { id: boostLbl; anchors.centerIn: parent; text: Audio.boostEnabled ? "150% Boost ON" : "150% Boost"; color: Audio.boostEnabled ? Theme.white : Theme.uiText; font.family: Theme.bodyFamily; font.pixelSize: 10; font.weight: Font.Medium }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Audio.setBoostEnabled(!Audio.boostEnabled) }
                            }
                        }

                        CapsuleSlider {
                            visible: Audio.micAvailable
                            label: Audio.micMuted ? "Microphone (Muted)" : "Microphone"
                            value: Audio.micMuted ? 0 : Audio.micVolume
                            maxValue: 1.0
                            fillColor: Audio.micMuted ? Theme.muted : Theme.green
                            onMoved: (v) => Audio.setMicVolume(v)
                        }

                        // Output device switcher when >1 sink exists
                        Column {
                            visible: Audio.sinks.length > 1
                            width: parent.width; spacing: 4
                            Text { text: "Outputs"; color: Theme.uiTextSub; font.family: Theme.bodyFamily; font.pixelSize: 10; font.weight: Font.DemiBold }
                            Repeater {
                                model: Audio.sinks
                                Rectangle {
                                    required property var modelData
                                    readonly property bool isCur: Audio.sink === modelData
                                    width: parent.width; height: 26; radius: 8
                                    color: isCur ? Qt.alpha(Theme.blue, 0.25) : "transparent"
                                    border.color: isCur ? Theme.blue : "transparent"; border.width: 1
                                    Text {
                                        anchors.left: parent.left; anchors.leftMargin: 8; anchors.right: parent.right; anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight
                                        text: (isCur ? "● " : "○ ") + Audio.nodeLabel(modelData)
                                        color: isCur ? Theme.blue : Theme.uiText; font.family: Theme.bodyFamily; font.pixelSize: 11
                                    }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Audio.setDefaultSink(modelData) }
                                }
                            }
                        }

                        // Input device switcher when >1 source exists
                        Column {
                            visible: Audio.sources.length > 1
                            width: parent.width; spacing: 4
                            Text { text: "Inputs (Mic)"; color: Theme.uiTextSub; font.family: Theme.bodyFamily; font.pixelSize: 10; font.weight: Font.DemiBold }
                            Repeater {
                                model: Audio.sources
                                Rectangle {
                                    required property var modelData
                                    readonly property bool isCur: Audio.source === modelData
                                    width: parent.width; height: 26; radius: 8
                                    color: isCur ? Qt.alpha(Theme.green, 0.22) : "transparent"
                                    border.color: isCur ? Theme.green : "transparent"; border.width: 1
                                    Text {
                                        anchors.left: parent.left; anchors.leftMargin: 8; anchors.right: parent.right; anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight
                                        text: (isCur ? "● " : "○ ") + Audio.nodeLabel(modelData)
                                        color: isCur ? Theme.green : Theme.uiText; font.family: Theme.bodyFamily; font.pixelSize: 11
                                    }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Audio.setDefaultSource(modelData) }
                                }
                            }
                        }

                        // Live per-app mixer streams (with per-app Mute toggle!)
                        Column {
                            visible: Audio.appStreams.length > 0
                            width: parent.width; spacing: 6
                            Text { text: "App Mixer"; color: Theme.uiTextSub; font.family: Theme.bodyFamily; font.pixelSize: 10; font.weight: Font.DemiBold }
                            Repeater {
                                model: Audio.appStreams
                                Row {
                                    id: dzAppRow
                                    required property var modelData
                                    readonly property bool appMuted: !!(dzAppRow.modelData && dzAppRow.modelData.audio && dzAppRow.modelData.audio.muted)
                                    width: parent.width; spacing: 6
                                    CapsuleSlider {
                                        width: parent.width - 34
                                        label: Audio.nodeLabel(dzAppRow.modelData)
                                        value: (dzAppRow.modelData && dzAppRow.modelData.audio && !dzAppRow.appMuted) ? dzAppRow.modelData.audio.volume : 0
                                        maxValue: Audio.maxVolume
                                        fillColor: dzAppRow.appMuted ? Theme.red : Theme.cyan
                                        onMoved: (v) => Audio.setAppVolume(dzAppRow.modelData, v)
                                    }
                                    Rectangle {
                                        width: 28; height: 24; radius: 8; anchors.bottom: parent.bottom
                                        color: dzAppRow.appMuted ? Theme.red : Qt.alpha(Theme.panel, 0.7)
                                        Text { anchors.centerIn: parent; text: dzAppRow.appMuted ? "✕" : "♪"; color: dzAppRow.appMuted ? Theme.white : Theme.uiText; font.pixelSize: 10 }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Audio.toggleAppMute(dzAppRow.modelData) }
                                    }
                                }
                            }
                        }
                    }
                }

                // Media card with multi-player switcher + shuffle + loop
                Rectangle {
                    visible: Media.hasPlayer
                    width: parent.width; height: medCol.implicitHeight + 20; radius: 14
                    color: Qt.alpha(Theme.tagFill, 0.55)
                    border.color: Qt.alpha(Theme.outline, 0.35); border.width: 1
                    Column {
                        id: medCol; width: parent.width - 20; x: 10; y: 10; spacing: 8
                        Row {
                            width: parent.width; spacing: 10
                            Rectangle {
                                width: 42; height: 42; radius: 8; color: Theme.surfaceDeep; clip: true
                                Image { anchors.fill: parent; source: Media.artUrl; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                            }
                            Column {
                                width: parent.width - 52; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                                Text { text: Media.title || "Now Playing"; color: Theme.uiText; font.family: Theme.bodyFamily; font.pixelSize: 12; font.weight: Font.DemiBold; elide: Text.ElideRight; width: parent.width }
                                Text { text: Media.artist || Media.source; color: Theme.uiTextSub; font.family: Theme.bodyFamily; font.pixelSize: 10; elide: Text.ElideRight; width: parent.width }
                            }
                        }
                        Row {
                            spacing: 6
                            Rectangle {
                                width: 34; height: 26; radius: 8; color: Qt.alpha(Theme.panel, 0.7)
                                Text { anchors.centerIn: parent; text: "⏮"; color: Theme.uiText; font.pixelSize: 12 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.previous() }
                            }
                            Rectangle {
                                width: 42; height: 26; radius: 8; color: Theme.blue
                                Text { anchors.centerIn: parent; text: Media.playing ? "⏸" : "▶"; color: Theme.white; font.pixelSize: 12 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.toggle() }
                            }
                            Rectangle {
                                width: 34; height: 26; radius: 8; color: Qt.alpha(Theme.panel, 0.7)
                                Text { anchors.centerIn: parent; text: "⏭"; color: Theme.uiText; font.pixelSize: 12 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.next() }
                            }
                            Rectangle {
                                visible: Media.shuffleSupported
                                width: shLbl.implicitWidth + 14; height: 26; radius: 8
                                color: Media.shuffle ? Theme.blue : Qt.alpha(Theme.panel, 0.7)
                                Text { id: shLbl; anchors.centerIn: parent; text: "SHF"; color: Media.shuffle ? Theme.white : Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.toggleShuffle() }
                            }
                            Rectangle {
                                visible: Media.loopSupported
                                width: lpLbl.implicitWidth + 14; height: 26; radius: 8
                                color: Media.loopState !== 0 ? Theme.blue : Qt.alpha(Theme.panel, 0.7)
                                Text { id: lpLbl; anchors.centerIn: parent; text: Media.loopLabel; color: Media.loopState !== 0 ? Theme.white : Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.cycleLoop() }
                            }
                            Rectangle {
                                visible: Media.playerCount > 1
                                width: plLbl.implicitWidth + 14; height: 26; radius: 8
                                color: Qt.alpha(Theme.panel, 0.7)
                                border.color: Qt.alpha(Theme.outline, 0.5); border.width: 1
                                Text { id: plLbl; anchors.centerIn: parent; text: "⇄ " + Media.playerCount; color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.nextPlayer() }
                            }
                        }
                    }
                }

                // Screenshot & Screen Recorder quick bar
                Row {
                    width: parent.width; spacing: 6
                    Repeater {
                        model: [
                            { lbl: "Region", act: "region" },
                            { lbl: "Screen", act: "screen" },
                            { lbl: "Window", act: "window" },
                            { lbl: Screenshot.recording ? "Stop Rec" : "Record", act: "rec" }
                        ]
                        Rectangle {
                            required property var modelData
                            width: (parent.width - 18) / 4; height: 30; radius: 10
                            color: (modelData.act === "rec" && Screenshot.recording) ? Theme.red : Qt.alpha(Theme.tagFill, 0.85)
                            border.color: Qt.alpha(Theme.outline, 0.45); border.width: 1
                            Text {
                                anchors.centerIn: parent; text: modelData.lbl
                                color: (modelData.act === "rec" && Screenshot.recording) ? Theme.white : Theme.uiText
                                font.family: Theme.bodyFamily; font.pixelSize: 10; font.weight: Font.Medium
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    ShellState.closePanel()
                                    if (modelData.act === "rec") Screenshot.toggleRecording()
                                    else Screenshot.capture(modelData.act)
                                }
                            }
                        }
                    }
                }

                // Footer actions
                Row {
                    width: parent.width; spacing: 8
                    Rectangle {
                        width: (parent.width - 8) / 2; height: 32; radius: 10
                        color: Qt.alpha(Theme.tagFill, 0.85)
                        border.color: Qt.alpha(Theme.outline, 0.45); border.width: 1
                        Text { anchors.centerIn: parent; text: "Settings"; color: Theme.uiText; font.family: Theme.bodyFamily; font.pixelSize: 11; font.weight: Font.Medium }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { ShellState.closePanel(); ShellState.openSettings() } }
                    }
                    Rectangle {
                        width: (parent.width - 8) / 2; height: 32; radius: 10
                        color: Qt.alpha(Theme.red, 0.18)
                        border.color: Qt.alpha(Theme.red, 0.55); border.width: 1
                        Text { anchors.centerIn: parent; text: "Lock / Power"; color: Theme.red; font.family: Theme.bodyFamily; font.pixelSize: 11; font.weight: Font.Medium }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ShellState.lockScreen() }
                    }
                }
            }
        }
    }
}
