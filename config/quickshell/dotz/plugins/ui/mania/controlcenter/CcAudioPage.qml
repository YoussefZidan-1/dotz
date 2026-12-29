import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services
import qs.core.kit

// Drill-in Audio Studio:
//   - Master output slider + Mute + 150% Boost toggle + Sink radio list
//   - Microphone slider + Mute + Source radio list
//   - Per-App Stream Mixer with real app icons (Workspaces.lookupIconForClass)
Column {
    id: pg

    property var host: null
    width: parent ? parent.width : 420
    spacing: 10

    // Output section
    CcSectionCard {
        title: "OUTPUT & BOOST"
        titleColor: Theme.gold

        ManiaSlider {
            width: parent.width
            text: Audio.muted ? "MUTED" : (Audio.boostEnabled && Audio.volume > 1.0 ? "BOOST ACTIVE!" : "MASTER VOLUME")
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

        Row {
            width: parent.width; spacing: 6
            CcActionBtn {
                width: Math.floor((parent.width - 6) / 2); height: 26; fontSize: 9
                danger: Audio.muted
                label: Audio.muted ? "UNMUTE OUTPUT" : "MUTE OUTPUT"
                onClicked: Audio.toggleMute()
            }
            CcActionBtn {
                width: Math.floor((parent.width - 6) / 2); height: 26; fontSize: 9
                active: Audio.boostEnabled
                danger: Audio.boostEnabled && Audio.volume > 1.0
                label: Audio.boostEnabled ? "150% BOOST: ON" : "150% BOOST: OFF"
                onClicked: Audio.setBoostEnabled(!Audio.boostEnabled)
            }
        }

        Row {
            visible: Audio.boostEnabled && Audio.volume > 1.0
            width: parent.width
            spacing: 6
            DotzIcon { anchors.verticalCenter: parent.verticalCenter; kind: "warning"; size: 12; color: Theme.warning }
            Text {
                width: Math.max(80, parent.width - 18)
                wrapMode: Text.Wrap
                text: "Volume above 100% may clip or distort speakers."
                color: Theme.warning; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true
            }
        }

        Column {
            visible: Audio.sinks.length > 0
            width: parent.width; spacing: 4
            Text { text: "OUTPUT DEVICES"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
            Repeater {
                model: Audio.sinks
                Rectangle {
                    id: skRow
                    required property var modelData
                    readonly property bool isDef: Audio.sink && skRow.modelData && skRow.modelData.id === Audio.sink.id
                    width: parent.width; height: 32
                    color: skRow.isDef ? Qt.alpha(Theme.blue, 0.32) : (skM.containsMouse ? Theme.surfaceHover : Theme.surfaceDeep)
                    border.color: skRow.isDef ? Theme.gold : Theme.gridLine
                    border.width: skRow.isDef ? 1.5 : 1

                    Row {
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                        Rectangle { width: 8; height: 8; radius: 4; anchors.verticalCenter: parent.verticalCenter; color: skRow.isDef ? Theme.green : Theme.track }
                        Text {
                            width: Math.max(60, parent.width - 18)
                            anchors.verticalCenter: parent.verticalCenter
                            text: Audio.nodeLabel(skRow.modelData)
                            color: skRow.isDef ? Theme.gold : Theme.uiText
                            font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: skRow.isDef
                            elide: Text.ElideRight; textFormat: Text.PlainText
                        }
                    }
                    MouseArea { id: skM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Audio.setDefaultSink(skRow.modelData) }
                }
            }
        }
    }

    // Input (Microphone) section
    CcSectionCard {
        visible: Audio.micAvailable
        title: "INPUT (MICROPHONE)"
        titleColor: Theme.green

        ManiaSlider {
            width: parent.width
            text: Audio.micMuted ? "MIC MUTED" : "INPUT LEVEL"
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

        CcActionBtn {
            width: parent.width; height: 26; fontSize: 9
            danger: Audio.micMuted
            label: Audio.micMuted ? "UNMUTE MICROPHONE" : "MUTE MICROPHONE"
            onClicked: Audio.toggleMicMute()
        }

        Column {
            visible: Audio.sources.length > 0
            width: parent.width; spacing: 4
            Text { text: "INPUT DEVICES"; color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 9; font.bold: true }
            Repeater {
                model: Audio.sources
                Rectangle {
                    id: srRow
                    required property var modelData
                    readonly property bool isDef: Audio.source && srRow.modelData && srRow.modelData.id === Audio.source.id
                    width: parent.width; height: 32
                    color: srRow.isDef ? Qt.alpha(Theme.green, 0.24) : (srM.containsMouse ? Theme.surfaceHover : Theme.surfaceDeep)
                    border.color: srRow.isDef ? Theme.green : Theme.gridLine
                    border.width: srRow.isDef ? 1.5 : 1

                    Row {
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                        Rectangle { width: 8; height: 8; radius: 4; anchors.verticalCenter: parent.verticalCenter; color: srRow.isDef ? Theme.green : Theme.track }
                        Text {
                            width: Math.max(60, parent.width - 18)
                            anchors.verticalCenter: parent.verticalCenter
                            text: Audio.nodeLabel(srRow.modelData)
                            color: srRow.isDef ? Theme.uiText : Theme.uiTextSub
                            font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: srRow.isDef
                            elide: Text.ElideRight; textFormat: Text.PlainText
                        }
                    }
                    MouseArea { id: srM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Audio.setDefaultSource(srRow.modelData) }
                }
            }
        }
    }

    // Per-App Stream Mixer
    CcSectionCard {
        title: "APP MIXER (" + Audio.appStreams.length + ")"
        titleColor: Theme.cyan

        Text {
            visible: Audio.appStreams.length === 0
            text: "No apps playing audio right now."
            color: Theme.uiTextSub; font.family: Theme.uiMonoFamily; font.pixelSize: 10
        }

        Repeater {
            model: Audio.appStreams
            Column {
                id: appRow
                required property var modelData
                readonly property string appName: Audio.nodeLabel(appRow.modelData)
                readonly property string appIconUrl: {
                    const ic = Workspaces.lookupIconForClass(appRow.appName)
                    return ic ? Quickshell.iconPath(ic, "") : ""
                }
                readonly property bool isMuted: appRow.modelData && appRow.modelData.audio ? !!appRow.modelData.audio.muted : false
                readonly property real appVol: appRow.modelData && appRow.modelData.audio ? Number(appRow.modelData.audio.volume) : 0
                width: parent.width; spacing: 4

                Item {
                    width: parent.width; height: 22
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                        IconImage {
                            visible: appRow.appIconUrl.length > 0
                            source: appRow.appIconUrl
                            implicitSize: 16
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            width: Math.min(240, appRow.width - 110)
                            text: appRow.appName
                            color: Theme.uiText; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                            elide: Text.ElideRight; textFormat: Text.PlainText
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    CcActionBtn {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        width: 58; height: 20; fontSize: 9
                        danger: appRow.isMuted
                        label: appRow.isMuted ? "MUTED" : (Math.round(appRow.appVol * 100) + "%")
                        onClicked: Audio.toggleAppMute(appRow.modelData)
                    }
                }

                ManiaSlider {
                    width: parent.width
                    height: 30
                    text: ""
                    valueText: ""
                    value: appRow.isMuted ? 0 : Math.min(1, appRow.appVol)
                    accent: appRow.isMuted ? Theme.red : Theme.cyan
                    accentDeep: appRow.isMuted ? Theme.crimson : Theme.blue
                    wheelEnabled: false
                    onMoved: (v) => Audio.setAppVolume(appRow.modelData, v)
                }
            }
        }
    }
}
