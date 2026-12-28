import QtQuick
import qs.theme

// Beveled Toggle Switch — 100% reactive to ANY Color Theme!
Item {
    id: root
    property bool checked: false
    signal toggled()

    implicitWidth: 46
    implicitHeight: 24

    Rectangle {
        anchors.fill: parent
        color: root.checked ? Theme.success : Theme.track
        border.color: Theme.borderStrong
        border.width: 2

        Text {
            anchors.verticalCenter: parent.verticalCenter
            x: 7
            text: "|"
            color: Theme.onSuccess
            font.pixelSize: 10
            font.bold: true
            opacity: root.checked ? 1.0 : 0.4
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            x: parent.width - implicitWidth - 6
            text: "○"
            color: Theme.uiTextSub
            font.pixelSize: 10
            opacity: root.checked ? 0.3 : 1.0
        }

        Rectangle {
            width: 18
            height: parent.height - 2
            y: 1
            x: root.checked ? (parent.width - width - 1) : 1
            color: Theme.surface
            border.color: Theme.borderStrong
            border.width: 2
            Behavior on x { enabled: !Config.reducedMotion; NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

            Rectangle { x: 2; y: 2; width: parent.width - 4; height: 2; color: Theme.bevelLight }
            Rectangle { x: 2; y: 2; width: 2; height: parent.height - 4; color: Theme.bevelLight }
            Rectangle { x: 2; y: parent.height - 4; width: parent.width - 4; height: 2; color: Theme.bevelDark }
            Rectangle { x: parent.width - 4; y: 2; width: 2; height: parent.height - 4; color: Theme.bevelDark }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
