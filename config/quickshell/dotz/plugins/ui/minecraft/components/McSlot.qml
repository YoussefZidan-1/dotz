import QtQuick
import qs.theme

// Indented Inventory / Hotbar Slot — 100% reactive to ANY Color Theme!
Item {
    id: root
    property bool selected: false
    property bool hovered: false
    property color slotColor: Theme.surfaceDeep
    property color hoverColor: Theme.surfaceHover
    property color shadowColor: Theme.insetLight
    property color highlightColor: Theme.insetDark
    default property alias content: slotInner.data
    signal clicked()

    implicitWidth: 44
    implicitHeight: 44

    Rectangle {
        anchors.fill: parent
        color: root.hovered ? root.hoverColor : root.slotColor

        Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: root.shadowColor }
        Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: root.shadowColor }
        Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: root.highlightColor }
        Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: root.highlightColor }
    }

    Item {
        id: slotInner
        anchors.fill: parent
        anchors.margins: 4
    }

    Rectangle {
        visible: root.selected
        z: 5
        x: -3; y: -3
        width: parent.width + 6
        height: parent.height + 6
        color: "transparent"
        border.color: Theme.borderStrong
        border.width: 2
        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: "transparent"
            border.color: Theme.white
            border.width: 3
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: root.hovered = true
        onExited: root.hovered = false
        onClicked: root.clicked()
    }
}
