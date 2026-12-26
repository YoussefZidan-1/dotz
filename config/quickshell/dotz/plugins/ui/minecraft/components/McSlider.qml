import QtQuick

// Authentic Minecraft Classic Slider (from ref/IMG_4007.PNG.webp & mqdefault.jpg):
//   - Dark #404040 inset track with 2px #1E1E1E border
//   - Chunky raised #C6C6C6 beveled vertical knob sliding smoothly across!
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
        color: "#404040"
        border.color: "#1E1E1E"
        border.width: 2

        // Raised stone handle
        Rectangle {
            width: 16
            height: root.height
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(parent.width - width, root.clamped * (parent.width - width)))
            color: ma.containsMouse || ma.pressed ? "#6B74B8" : "#C6C6C6"
            border.color: "#1E1E1E"
            border.width: 2

            Rectangle { x: 2; y: 2; width: parent.width - 4; height: 2; color: "#FFFFFF" }
            Rectangle { x: 2; y: 2; width: 2; height: parent.height - 4; color: "#FFFFFF" }
            Rectangle { x: 2; y: parent.height - 4; width: parent.width - 4; height: 2; color: "#555555" }
            Rectangle { x: parent.width - 4; y: 2; width: 2; height: parent.height - 4; color: "#555555" }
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
