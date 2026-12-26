import QtQuick

// Authentic Minecraft Bedrock Settings Toggle Switch (from ref/IMG_4007.PNG.webp):
//   - Dark #4A4A4A inset rectangular track with 2px #1E1E1E outline
//   - Chunky raised #D0D0D0 beveled sliding thumb
//   - Tiny "|" (ON) and "O" (OFF) pixel indicators inside the track!
Item {
    id: root
    property bool checked: false
    signal toggled()

    implicitWidth: 44
    implicitHeight: 24

    Rectangle {
        anchors.fill: parent
        color: root.checked ? "#3C8527" : "#4A4A4A"
        border.color: "#1E1E1E"
        border.width: 2

        Text {
            anchors.verticalCenter: parent.verticalCenter
            x: 7
            text: "|"
            color: "#FFFFFF"
            font.pixelSize: 10
            font.bold: true
            opacity: root.checked ? 1.0 : 0.4
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            x: parent.width - implicitWidth - 6
            text: "○"
            color: "#B8B8B8"
            font.pixelSize: 10
            opacity: root.checked ? 0.3 : 1.0
        }

        // Raised stone thumb
        Rectangle {
            width: 18
            height: parent.height - 2
            y: 1
            x: root.checked ? (parent.width - width - 1) : 1
            color: "#D0D0D0"
            border.color: "#1E1E1E"
            border.width: 2
            Behavior on x { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

            Rectangle { x: 2; y: 2; width: parent.width - 4; height: 2; color: "#FFFFFF" }
            Rectangle { x: 2; y: 2; width: 2; height: parent.height - 4; color: "#FFFFFF" }
            Rectangle { x: 2; y: parent.height - 4; width: parent.width - 4; height: 2; color: "#555555" }
            Rectangle { x: parent.width - 4; y: 2; width: 2; height: parent.height - 4; color: "#555555" }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
