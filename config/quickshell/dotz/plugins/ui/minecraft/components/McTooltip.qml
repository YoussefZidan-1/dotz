import QtQuick
import qs.theme

// Authentic Minecraft Java Tooltip (#100010 dark purple-black box with
// #5000FF -> #28007F inner border and crisp 1px drop-shadow text!).
Rectangle {
    id: root
    property string text: ""
    property string subText: ""
    property color bgColor: "#F0100010"
    property color borderColor: "#5000FF"
    color: root.bgColor
    border.color: "#100010"
    border.width: 2
    width: Math.max(tCol.implicitWidth + 16, 48)
    height: tCol.implicitHeight + 12

    // Classic purple gradient inner frame
    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        color: "transparent"
        border.width: 2
        border.color: root.borderColor
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: 2; color: "#28007F"
        }
    }

    Column {
        id: tCol
        anchors.centerIn: parent
        spacing: 2
        Text {
            text: root.text
            color: "#FFFFFF"
            font.family: Theme.uiMonoFamily
            font.pixelSize: 11
            font.bold: true
            style: Text.Raised
            styleColor: "#3F3F3F"
        }
        Text {
            visible: root.subText.length > 0
            text: root.subText
            color: "#AAAAAA"
            font.family: Theme.uiMonoFamily
            font.pixelSize: 9
        }
    }
}
