import QtQuick
import qs.theme
import qs.services
import qs.core.kit

// Skin-neutral Media player surface powered by core/kit.
Item {
    id: root

    implicitWidth: 460
    implicitHeight: mainCol.implicitHeight

    Column {
        id: mainCol
        width: parent.width
        spacing: 12

        DotzCard {
            width: parent.width
            padding: 14

            Row {
                width: parent.width
                spacing: 14

                Rectangle {
                    width: 88
                    height: 88
                    radius: Theme.radius > 0 ? 8 : 0
                    color: Theme.surface
                    border.color: Theme.border
                    border.width: 1
                    clip: true

                    Image {
                        anchors.fill: parent
                        source: Media.artUrl
                        sourceSize.width: 176
                        sourceSize.height: 176
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    DotzIcon {
                        visible: !Media.artUrl
                        anchors.centerIn: parent
                        kind: "volume"
                        size: 28
                        color: Theme.uiTextDim
                    }
                }

                Column {
                    width: Math.max(100, parent.width - 102)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: Media.hasPlayer ? (Media.title || "Untitled Track") : "Nothing Playing"
                        color: Theme.uiText
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 14
                        font.bold: true
                        textFormat: Text.PlainText
                    }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: Media.hasPlayer ? (Media.artist || Media.source || "Unknown Artist") : "Start any MPRIS player"
                        color: Theme.uiTextSub
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 11
                        textFormat: Text.PlainText
                    }
                    Text {
                        visible: Media.album.length > 0
                        width: parent.width
                        elide: Text.ElideRight
                        text: Media.album
                        color: Theme.uiTextDim
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 10
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        DotzCard {
            width: parent.width
            padding: 12
            Column {
                width: parent.width
                spacing: 10

                DotzSlider {
                    width: parent.width
                    visible: Media.hasTimeline
                    value: Media.length > 0 ? Math.max(0, Math.min(1, Media.position / Media.length)) : 0
                    text: Media.clockText(Media.position)
                    valueText: Media.clockText(Media.length)
                    active: Media.canSeek
                    onMoved: (v) => Media.seekFraction(v)
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    DotzButton {
                        text: "Shuffle"
                        compact: true
                        active: Media.shuffle
                        enabled: Media.shuffleSupported
                        onClicked: Media.toggleShuffle()
                    }
                    DotzButton {
                        text: "Prev"
                        compact: true
                        enabled: Media.canPrevious
                        onClicked: Media.previous()
                    }
                    DotzButton {
                        text: Media.playing ? "Pause" : "Play"
                        variant: "primary"
                        enabled: Media.hasPlayer
                        onClicked: Media.toggle()
                    }
                    DotzButton {
                        text: "Next"
                        compact: true
                        enabled: Media.canNext
                        onClicked: Media.next()
                    }
                    DotzButton {
                        text: "Loop: " + Media.loopLabel
                        compact: true
                        enabled: Media.loopSupported
                        onClicked: Media.cycleLoop()
                    }
                }
            }
        }
    }
}
