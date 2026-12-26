import QtQuick

// Authentic Minecraft Classic indented Inventory / Hotbar Slot (#8B8B8B fill,
// 2px #373737 top+left inner shadow, 2px #FFFFFF bottom+right inner highlight).
// Optional `selected: true` wraps the iconic chunky Minecraft white selection frame!
Item {
    id: root
    property bool selected: false
    property bool hovered: false
    property color slotColor: "#8B8B8B"
    property color shadowColor: "#373737"
    property color highlightColor: "#FFFFFF"
    default property alias content: slotInner.data
    signal clicked()

    implicitWidth: 44
    implicitHeight: 44

    // Indented slot base
    Rectangle {
        anchors.fill: parent
        color: root.hovered ? "#A0A0A0" : root.slotColor

        // Top & left carved inner shadow (#373737)
        Rectangle { x: 0; y: 0; width: parent.width; height: 2; color: root.shadowColor }
        Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: root.shadowColor }
        // Bottom & right inner highlight (#FFFFFF)
        Rectangle { x: 0; y: parent.height - 2; width: parent.width; height: 2; color: root.highlightColor }
        Rectangle { x: parent.width - 2; y: 0; width: 2; height: parent.height; color: root.highlightColor }
    }

    Item {
        id: slotInner
        anchors.fill: parent
        anchors.margins: 4
    }

    // Iconic chunky white hotbar selection frame
    Rectangle {
        visible: root.selected
        z: 5
        x: -3; y: -3
        width: parent.width + 6
        height: parent.height + 6
        color: "transparent"
        border.color: "#1E1E1E"
        border.width: 2
        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: "transparent"
            border.color: "#FFFFFF"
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
