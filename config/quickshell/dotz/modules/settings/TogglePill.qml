import QtQuick
import qs.theme
import qs.components

// Reusable ON/OFF toggle pill:
//   - Sonic Mania skin: slanted green/slate pill with sliding white knob
//   - Minecraft Classic (pixel) skin: authentic Bedrock switch (#4A4A4A / #3C8527
//     inset track + raised #D0D0D0 bevel thumb + "|" / "○" indicators!)
Slant {
    id: tp
    property bool checked: false
    signal toggled()
    width: Theme.isPixelSkin ? 46 : 68
    height: Theme.isPixelSkin ? 24 : 26
    slant: Theme.isPixelSkin ? 0 : 6
    fill: Theme.isPixelSkin
        ? (tp.checked ? "#3C8527" : (Theme.isDark ? "#1C1C1C" : "#4A4A4A"))
        : (tp.checked ? Theme.green : Theme.tagFill)
    borderColor: Theme.isPixelSkin ? Theme.outline : (tp.checked ? Theme.gold : Theme.ringSlate)
    borderWidth: Theme.isPixelSkin ? 2 : 1.5
    shadowVisible: false

    Behavior on fill { ColorAnimation { duration: 130 } }

    Rectangle {
        id: knob
        width: Theme.isPixelSkin ? 18 : 22
        height: Math.max(14, parent.height - (Theme.isPixelSkin ? 2 : 6))
        anchors.verticalCenter: parent.verticalCenter
        x: tp.checked ? (parent.width - width - (Theme.isPixelSkin ? 1 : 3)) : (Theme.isPixelSkin ? 1 : 3)
        color: Theme.isPixelSkin ? (Theme.isDark ? "#4A4A4A" : "#D0D0D0") : Theme.white
        border.color: Theme.isPixelSkin ? Theme.outline : Theme.ink
        border.width: Theme.isPixelSkin ? 2 : 1.5
        Behavior on x { SpringAnimation { spring: 6.5; damping: 0.38 } }
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        x: tp.checked ? (Theme.isPixelSkin ? 5 : 6) : (parent.width - implicitWidth - (Theme.isPixelSkin ? 4 : 6))
        text: Theme.isPixelSkin ? (tp.checked ? "|" : "○") : (tp.checked ? "ON" : "OFF")
        color: Theme.white
        font.family: Theme.uiMonoFamily
        font.pixelSize: 10
        font.bold: true
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: tp.toggled()
    }
}
