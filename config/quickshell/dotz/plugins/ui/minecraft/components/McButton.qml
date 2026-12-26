import QtQuick
import qs.theme

// Authentic Minecraft Java & Bedrock Classic Button:
//   - Raised #C6C6C6 stone (or #707070 Java style when darkMode: true)
//   - Hover flips to iconic Minecraft periwinkle blue #6B74B8 with #FFFFFF text & 1px shadow!
//   - Pressed sinks bevel cleanly
Item {
    id: root
    property string text: ""
    property bool active: false
    property bool darkMode: false
    property int fontSize: 12
    property real minWidth: 72
    property real barHeight: 30
    signal clicked()

    implicitWidth: Math.max(root.minWidth, lbl.implicitWidth + 24)
    implicitHeight: root.barHeight

    readonly property bool hov: ma.containsMouse
    readonly property bool prs: ma.pressed
    readonly property bool blueState: hov && !active
    readonly property color bgCol: blueState ? "#6B74B8"
        : (active ? "#9E9E9E" : (root.darkMode ? "#707070" : "#C6C6C6"))
    readonly property color topCol: prs ? "#555555" : (blueState ? "#9BA3E0" : (root.darkMode ? "#AAAAAA" : "#FFFFFF"))
    readonly property color botCol: prs ? "#FFFFFF" : (blueState ? "#454C8A" : (root.darkMode ? "#444444" : "#555555"))
    readonly property color txtCol: (blueState || root.darkMode) ? "#FFFFFF" : "#3F3F3F"

    Rectangle {
        anchors.fill: parent
        color: root.bgCol
        border.color: "#1E1E1E"
        border.width: 2

        Rectangle { x: 2; y: 2; width: Math.max(0, parent.width - 4); height: 2; color: root.topCol }
        Rectangle { x: 2; y: 2; width: 2; height: Math.max(0, parent.height - 4); color: root.topCol }
        Rectangle { x: 2; y: parent.height - 4; width: Math.max(0, parent.width - 4); height: 2; color: root.botCol }
        Rectangle { x: parent.width - 4; y: 2; width: 2; height: Math.max(0, parent.height - 4); color: root.botCol }

        // Crisp 1px Minecraft drop shadow on white text
        Text {
            visible: root.blueState || root.darkMode
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 1
            anchors.verticalCenterOffset: 1 + (root.prs ? 1 : 0)
            text: root.text
            color: "#3F3F3F"
            font.family: Theme.uiMonoFamily
            font.pixelSize: root.fontSize
            font.bold: true
        }
        Text {
            id: lbl
            anchors.centerIn: parent
            anchors.verticalCenterOffset: root.prs ? 1 : 0
            text: root.text
            color: root.txtCol
            font.family: Theme.uiMonoFamily
            font.pixelSize: root.fontSize
            font.bold: true
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
