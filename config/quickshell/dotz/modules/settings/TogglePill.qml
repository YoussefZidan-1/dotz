import QtQuick
import qs.theme
import qs.components

// Reusable ON/OFF toggle pill driven by Chrome Contract toggleStyle:
//   - "pill" (Mania): slanted green/slate pill with sliding white knob
//   - "switch" (bevel/classic): compact inset track + raised thumb + "|" / "○"
Slant {
    id: tp
    property bool checked: false
    signal toggled()
    readonly property bool isSwitch: Theme.chromeToggleStyle === "switch"
    width: isSwitch ? 46 : 68
    height: isSwitch ? 24 : 26
    slant: Theme.chromeIsSlanted ? 6 : 0
    fill: tp.checked ? Theme.chromeToggleOn : Theme.chromeToggleOff
    borderColor: isSwitch ? Theme.outline : (tp.checked ? Theme.gold : Theme.ringSlate)
    borderWidth: isSwitch ? Theme.chromeFrameBorder : 1.5
    shadowVisible: false

    Behavior on fill { ColorAnimation { duration: 130 } }

    Rectangle {
        id: knob
        width: tp.isSwitch ? 18 : 22
        height: Math.max(14, parent.height - (tp.isSwitch ? 2 : 6))
        anchors.verticalCenter: parent.verticalCenter
        x: tp.checked ? (parent.width - width - (tp.isSwitch ? 1 : 3)) : (tp.isSwitch ? 1 : 3)
        color: Theme.chromeToggleThumb
        border.color: tp.isSwitch ? Theme.outline : Theme.ink
        border.width: tp.isSwitch ? Theme.chromeFrameBorder : 1.5
        Behavior on x { SpringAnimation { spring: 6.5; damping: 0.38 } }
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        x: tp.checked ? (tp.isSwitch ? 5 : 6) : (parent.width - implicitWidth - (tp.isSwitch ? 4 : 6))
        text: tp.isSwitch ? (tp.checked ? "|" : "○") : (tp.checked ? "ON" : "OFF")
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
