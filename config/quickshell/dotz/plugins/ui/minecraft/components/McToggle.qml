import QtQuick
import qs.theme

// Authentic Minecraft Bedrock Settings Toggle Switch — theme-reactive for Light & Dark!
Item {
    id: root
    property bool checked: false
    signal toggled()

    implicitWidth: 44
    implicitHeight: 24

    Rectangle {
        anchors.fill: parent
        color: root.checked ? "#3C8527" : (Theme.isDark ? "#1C1C1C" : "#4A4A4A")
        border.color: Theme.outline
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
            color: Theme.isDark ? "#4A4A4A" : "#D0D0D0"
            border.color: Theme.outline
            border.width: 2
            Behavior on x { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

            Rectangle { x: 2; y: 2; width: parent.width - 4; height: 2; color: Theme.isDark ? "#6E6E6E" : "#FFFFFF" }
            Rectangle { x: 2; y: 2; width: 2; height: parent.height - 4; color: Theme.isDark ? "#6E6E6E" : "#FFFFFF" }
            Rectangle { x: 2; y: parent.height - 4; width: parent.width - 4; height: 2; color: Theme.isDark ? "#1E1E1E" : "#555555" }
            Rectangle { x: parent.width - 4; y: 2; width: 2; height: parent.height - 4; color: Theme.isDark ? "#1E1E1E" : "#555555" }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
