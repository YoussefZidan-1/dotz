import QtQuick
import qs.theme
import qs.components

// Reusable ON/OFF toggle pill driven by Chrome Contract toggleStyle:
//   - "pill" (Mania): slanted green/slate pill with sliding white knob
//   - "switch" (bevel/classic): compact inset track + raised thumb + "|" / "○"
// Auto-sizes from actual label font metrics + slant clearance so text NEVER
// collides with the knob or clips against slanted edges on any theme font.
Slant {
    id: tp

    property bool checked: false
    signal toggled()

    readonly property bool isSwitch: Theme.chromeToggleStyle === "switch"
    readonly property real slantPx: Theme.chromeIsSlanted ? 5 : 0
    readonly property real slantPad: tp.isSwitch ? 2 : (tp.slantPx + 3)
    readonly property real knobW: tp.isSwitch ? 18 : 22
    readonly property real knobPad: tp.isSwitch ? 2 : 3
    readonly property real minLabelW: Math.max(offProbe.implicitWidth, onProbe.implicitWidth)

    implicitWidth: Math.max(tp.isSwitch ? 52 : 76, tp.knobW + tp.minLabelW + tp.knobPad + tp.slantPad * 2 + 12)
    implicitHeight: tp.isSwitch ? 24 : 26
    width: implicitWidth
    height: implicitHeight
    slant: tp.slantPx
    fill: tp.checked ? Theme.chromeToggleOn : Theme.chromeToggleOff
    borderColor: tp.isSwitch ? Theme.outline : (tp.checked ? Theme.gold : Theme.ringSlate)
    borderWidth: tp.isSwitch ? Theme.chromeFrameBorder : 1.5
    shadowVisible: false

    Behavior on fill { enabled: !Config.reducedMotion; ColorAnimation { duration: 130 } }

    // Hidden metric probes keep pill width completely stable across ON/OFF toggles
    Text {
        id: onProbe
        visible: false
        text: tp.isSwitch ? "|" : "ON"
        font.family: Theme.uiMonoFamily
        font.pixelSize: 10
        font.bold: true
    }
    Text {
        id: offProbe
        visible: false
        text: tp.isSwitch ? "○" : "OFF"
        font.family: Theme.uiMonoFamily
        font.pixelSize: 10
        font.bold: true
    }

    Rectangle {
        id: knob
        width: tp.knobW
        height: Math.max(14, parent.height - (tp.isSwitch ? 4 : 6))
        anchors.verticalCenter: parent.verticalCenter
        x: tp.checked
            ? (parent.width - width - (tp.isSwitch ? tp.knobPad : tp.slantPad))
            : (tp.isSwitch ? tp.knobPad : tp.slantPad)
        color: Theme.chromeToggleThumb
        border.color: tp.isSwitch ? Theme.outline : Theme.ink
        border.width: tp.isSwitch ? Theme.chromeFrameBorder : 1.5
        Behavior on x { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.5; damping: 0.38 } }
    }

    Item {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        x: tp.checked ? (tp.isSwitch ? 3 : tp.slantPad) : (knob.x + knob.width + 2)
        width: Math.max(0, tp.checked
            ? (knob.x - x - 2)
            : (parent.width - (tp.isSwitch ? 3 : tp.slantPad) - x))

        Text {
            anchors.centerIn: parent
            text: tp.isSwitch ? (tp.checked ? "|" : "○") : (tp.checked ? "ON" : "OFF")
            color: Theme.white
            font.family: Theme.uiMonoFamily
            font.pixelSize: 10
            font.bold: true
            textFormat: Text.PlainText
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: tp.toggled()
    }
}
