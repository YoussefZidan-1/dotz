import QtQuick
import qs.theme

// Tiny animated equalizer for "now playing". Hard square bars, no curves.
Item {
    id: root

    property bool playing: false
    property bool animActive: true
    property color color: Theme.cyan
    property color idleColor: Theme.muted
    property int bars: 4
    property real barWidth: 3
    property real gap: 2

    implicitWidth: bars * barWidth + Math.max(0, bars - 1) * gap
    implicitHeight: 18

    Row {
        anchors.bottom: parent.bottom
        spacing: root.gap

        Repeater {
            model: root.bars
            Rectangle {
                id: bar
                required property int index
                property real level: 0.26
                width: root.barWidth
                height: Math.max(3, root.height * level)
                color: root.playing ? root.color : root.idleColor
                opacity: root.playing ? 1 : 0.55

                SequentialAnimation {
                    running: root.playing && root.visible && root.animActive && !Config.reducedMotion
                    loops: Animation.Infinite
                    NumberAnimation {
                        target: bar
                        property: "level"
                        from: 0.22
                        to: 1.0
                        duration: 240 + bar.index * 70
                        easing.type: Easing.InOutSine
                    }
                    NumberAnimation {
                        target: bar
                        property: "level"
                        to: 0.22
                        duration: 200 + bar.index * 55
                        easing.type: Easing.InOutSine
                    }
                }
            }
        }
    }
}
