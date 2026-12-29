import QtQuick
import qs.theme

// Neutral core Kit Tooltip.
Rectangle {
    id: root

    property string text: ""
    property string subText: ""

    implicitWidth: Math.min(280, col.implicitWidth + 18)
    implicitHeight: col.implicitHeight + 12
    radius: Theme.radius > 0 ? 6 : 0
    color: Theme.surfaceDeep
    border.color: Theme.border
    border.width: 1

    Column {
        id: col
        anchors.centerIn: parent
        spacing: 2

        Text {
            text: root.text
            color: Theme.uiText
            font.family: Theme.uiMonoFamily
            font.pixelSize: 11
            font.bold: true
            textFormat: Text.PlainText
        }

        Text {
            visible: root.subText.length > 0
            text: root.subText
            color: Theme.uiTextSub
            font.family: Theme.uiMonoFamily
            font.pixelSize: 10
            textFormat: Text.PlainText
        }
    }
}
