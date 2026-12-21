import QtQuick
import qs.theme

// Scrolling checkerboard band, a classic Mania motif.
Item {
    id: root

    property real square: 6
    property int rows: 2
    property color colorA: Theme.checkerA
    property color colorB: Theme.checkerB
    property real speed: 14        // pixels per second, 0 = still
    property real shift: 0

    clip: true
    implicitHeight: square * rows

    onShiftChanged: canvas.requestPaint()
    onColorAChanged: canvas.requestPaint()
    onColorBChanged: canvas.requestPaint()
    onSquareChanged: canvas.requestPaint()
    onRowsChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d")
            const sq = root.square
            ctx.reset()
            if (width <= 0 || height <= 0) return
            const cols = Math.ceil(width / sq) + 2
            for (let r = 0; r < root.rows; r++) {
                for (let c = -1; c < cols; c++) {
                    ctx.fillStyle = (((c + r) % 2 + 2) % 2 === 0) ? root.colorA : root.colorB
                    ctx.fillRect(c * sq - root.shift, r * sq, sq + 0.5, sq + 0.5)
                }
            }
        }
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
    }

    NumberAnimation on shift {
        from: 0
        to: root.square * 2
        duration: root.speed > 0 ? (root.square * 2 / root.speed) * 1000 : 1000
        loops: Animation.Infinite
        running: root.speed > 0 && root.visible
    }
}
