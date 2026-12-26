import QtQuick
import qs.theme

// Authentic Minecraft Slider — theme-reactive for Light Classic & Dark Deepslate!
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
        color: Theme.isDark ? "#181818" : "#404040"
        border.color: Theme.outline
        border.width: 2

        // Raised stone handle
        Rectangle {
            width: 16
            height: root.height
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(parent.width - width, root.clamped * (parent.width - width)))
            color: ma.containsMouse || ma.pressed ? Theme.blue : (Theme.isDark ? "#4A4A4A" : "#C6C6C6")
            border.color: Theme.outline
            border.width: 2

            Rectangle { x: 2; y: 2; width: parent.width - 4; height: 2; color: Theme.isDark ? "#727272" : "#FFFFFF" }
            Rectangle { x: 2; y: 2; width: 2; height: parent.height - 4; color: Theme.isDark ? "#727272" : "#FFFFFF" }
            Rectangle { x: 2; y: parent.height - 4; width: parent.width - 4; height: 2; color: Theme.isDark ? "#1E1E1E" : "#555555" }
            Rectangle { x: parent.width - 4; y: 2; width: 2; height: parent.height - 4; color: Theme.isDark ? "#1E1E1E" : "#555555" }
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
