import QtQuick
import qs.theme

// Mania-style checkerboard wipe: tiles pop in along the diagonal, hold, and fade.
// Call play() to run it once.
Item {
    id: root

    property int columns: 12
    property int rows: 7
    property int stagger: Theme.stagger
    property int hold: Theme.wipeHold
    property bool running: false

    readonly property int totalDuration: Math.round((columns + rows) * stagger + hold + 190)
    signal finished()

    function play() {
        if (running) return
        if (Config.reducedMotion) {
            finished()
            return
        }
        running = true
        life.restart()
    }

    Timer {
        id: life
        interval: root.totalDuration
        onTriggered: {
            root.running = false
            root.finished()
        }
    }

    Loader {
        anchors.fill: parent
        active: root.running
        sourceComponent: Item {
            anchors.fill: parent
            Repeater {
                model: root.columns * root.rows
                Rectangle {
                    id: tile
                    required property int index
                    readonly property int col: index % root.columns
                    readonly property int row: Math.floor(index / root.columns)
                    x: col * (root.width / root.columns)
                    y: row * (root.height / root.rows)
                    width: root.width / root.columns + 1
                    height: root.height / root.rows + 1
                    color: (col + row) % 2 === 0 ? Theme.checkerA : Theme.checkerB
                    property bool lit: false
                    opacity: lit ? 1 : 0
                    scale: lit ? 1 : 0.45
                    Behavior on opacity { NumberAnimation { duration: 90 } }
                    Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutBack } }
                    SequentialAnimation {
                        running: root.running
                        PauseAnimation { duration: (tile.col + tile.row) * root.stagger }
                        ScriptAction { script: tile.lit = true }
                        PauseAnimation { duration: root.hold }
                        ScriptAction { script: tile.lit = false }
                    }
                }
            }
        }
    }
}
