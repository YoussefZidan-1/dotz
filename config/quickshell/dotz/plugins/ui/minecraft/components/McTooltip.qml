import QtQuick
import qs.theme

// Authentic Minecraft Enchanted Tooltip — stepped corners + vertical gradient inner frame!
// 100% reactive to ANY Color Theme (zero hardcoded hexes!).
Item {
    id: root
    property string text: ""
    property string subText: ""
    property color bgColor: Qt.alpha(Theme.bgAlt, 0.94)
    property color borderColor: Theme.accent
    width: Math.max(tCol.implicitWidth + 20, 56)
    height: tCol.implicitHeight + 14

    // Outer stepped tooltip shell (classic 1px missing corners)
    Rectangle { x: 2; y: 0; width: Math.max(0, parent.width - 4); height: parent.height; color: root.bgColor }
    Rectangle { x: 0; y: 2; width: parent.width; height: Math.max(0, parent.height - 4); color: root.bgColor }

    // Gradient enchanted border frame (brighter top, deeper bottom!)
    Rectangle {
        x: 2; y: 2
        width: Math.max(0, parent.width - 4)
        height: Math.max(0, parent.height - 4)
        color: "transparent"
        border.width: 2
        border.color: root.borderColor
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            height: 2; color: Qt.lighter(root.borderColor, 1.35)
        }
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: 2; color: Qt.darker(root.borderColor, 1.45)
        }
    }

    Column {
        id: tCol
        anchors.centerIn: parent
        spacing: 2
        Text {
            text: root.text
            color: Theme.white
            font.family: Theme.uiMonoFamily
            font.pixelSize: 11
            font.bold: true
            style: Text.Outline
            styleColor: Theme.borderStrong
            textFormat: Text.PlainText
        }
        Text {
            visible: root.subText.length > 0
            text: root.subText
            color: Qt.alpha(Theme.white, 0.78)
            font.family: Theme.uiMonoFamily
            font.pixelSize: 9
            textFormat: Text.PlainText
        }
    }
}
