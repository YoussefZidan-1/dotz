import QtQuick
import qs.theme

// Scrolling checkerboard band, pure GPU batched Rectangles (0 CPU repaints).
Item {
    id: root

    property real square: 6
    property int rows: 2
    property color colorA: Theme.checkerA
    property color colorB: Theme.checkerB
    property real speed: 14
    property real shift: 0

    readonly property int cols: Math.max(1, Math.ceil(width / Math.max(1, square)) + 3)
    readonly property int rowCount: Math.max(1, rows)

    clip: true
    implicitHeight: square * rows

    Rectangle {
        anchors.fill: parent
        color: root.colorB
    }

    Item {
        id: strip
        width: root.cols * root.square
        height: root.height
        transform: Translate { x: -root.shift }

        Repeater {
            model: root.cols * root.rowCount
            Rectangle {
                required property int index
                readonly property int c: Math.floor(index / root.rowCount) - 1
                readonly property int r: index % root.rowCount
                visible: ((c + r) % 2 + 2) % 2 === 0
                x: c * root.square
                y: r * root.square
                width: root.square + 0.5
                height: root.square + 0.5
                color: root.colorA
            }
        }
    }

    NumberAnimation on shift {
        from: 0
        to: root.square * 2
        duration: root.speed > 0 ? (root.square * 2 / root.speed) * 1000 : 1000
        loops: Animation.Infinite
        running: root.speed > 0 && root.visible && !Config.reducedMotion
    }
}
