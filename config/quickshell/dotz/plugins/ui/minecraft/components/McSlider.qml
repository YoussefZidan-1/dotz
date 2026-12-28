import QtQuick
import qs.theme

// Beveled Slider — 100% reactive to ANY Color Theme!
Item {
    id: root
    property real value: 0.5
    signal moved(real newValue)

    implicitWidth: 220
    implicitHeight: 24

    readonly property real clamped: Math.max(0, Math.min(1, root.value))

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 2
        anchors.bottomMargin: 2
        color: Theme.track
        border.color: Theme.borderStrong
        border.width: 2

        Rectangle {
            width: 16
            height: root.height
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(parent.width - width, root.clamped * (parent.width - width)))
            color: (ma.containsMouse || ma.pressed) ? Theme.accent : Theme.surface
            border.color: Theme.borderStrong
            border.width: 2

            Rectangle { x: 2; y: 2; width: parent.width - 4; height: 2; color: Theme.bevelLight }
            Rectangle { x: 2; y: 2; width: 2; height: parent.height - 4; color: Theme.bevelLight }
            Rectangle { x: 2; y: parent.height - 4; width: parent.width - 4; height: 2; color: Theme.bevelDark }
            Rectangle { x: parent.width - 4; y: 2; width: 2; height: parent.height - 4; color: Theme.bevelDark }
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        function emitAt(mx) {
            root.moved(Math.max(0, Math.min(1, mx / Math.max(1, width))))
        }
        onPressed: (m) => emitAt(m.x)
        onPositionChanged: (m) => { if (pressed) emitAt(m.x) }
    }
}
