import QtQuick
import qs.theme

// Neutral core Kit equalizer bars (pure GPU Rectangles, zero Canvas, reducedMotion-safe).
Item {
    id: root

    property bool playing: false
    property int bars: 4
    property real barWidth: 4
    property real gap: 2
    property color color: Theme.success
    property color idleColor: Theme.track

    implicitWidth: root.bars * root.barWidth + Math.max(0, root.bars - 1) * root.gap
    implicitHeight: 20

    Row {
        anchors.fill: parent
        spacing: root.gap

        Repeater {
            model: root.bars
            Rectangle {
                required property int index
                width: root.barWidth
                height: root.playing ? Math.max(4, root.height * (0.35 + 0.6 * animVal)) : Math.max(3, root.height * 0.2)
                anchors.bottom: parent.bottom
                radius: 1
                color: root.playing ? root.color : root.idleColor

                property real animVal: 0.4
                SequentialAnimation on animVal {
                    running: root.playing && root.visible && !Config.reducedMotion
                    loops: Animation.Infinite
                    NumberAnimation { to: 1.0; duration: 220 + (index * 70); easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0.15; duration: 240 + ((index % 3) * 80); easing.type: Easing.InOutSine }
                }
            }
        }
    }
}
