import QtQuick
import qs.theme

// Framed Tooltip — 100% reactive to ANY Color Theme!
Rectangle {
    id: root
    property string text: ""
    property string subText: ""
    property color bgColor: Qt.alpha(Theme.surfaceDeep, 0.94)
    property color borderColor: Theme.accent
    color: root.bgColor
    border.color: Theme.borderStrong
    border.width: 2
    width: Math.max(tCol.implicitWidth + 16, 48)
    height: tCol.implicitHeight + 12

    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        color: "transparent"
        border.width: 2
        border.color: root.borderColor
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: 2; color: Theme.accentDeep
        }
    }

    Column {
        id: tCol
        anchors.centerIn: parent
        spacing: 2
        Text {
            text: root.text
            color: Theme.uiText
            font.family: Theme.uiMonoFamily
            font.pixelSize: 11
            font.bold: true
            style: Text.Raised
            styleColor: Theme.textShadow
            textFormat: Text.PlainText
        }
        Text {
            visible: root.subText.length > 0
            text: root.subText
            color: Theme.uiTextSub
            font.family: Theme.uiMonoFamily
            font.pixelSize: 9
            textFormat: Text.PlainText
        }
    }
}
