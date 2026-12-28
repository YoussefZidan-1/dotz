import QtQuick
import qs.theme
import qs.components

// Reusable numeric -/+ stepper control for Settings pages.
Row {
    id: st
    property real value: 0
    property real step: 1
    property real minVal: 0
    property real maxVal: 100
    property string suffix: ""
    signal stepped(real newVal)
    spacing: 5

    ManiaButton {
        text: "-"
        popOut: false
        fontSize: 12
        barHeight: 24
        hPadding: 6
        minWidth: 28
        slant: 4
        shadowSize: 1
        anchors.verticalCenter: parent.verticalCenter
        onClicked: st.stepped(Math.max(st.minVal, Math.round((st.value - st.step) * 100) / 100))
    }
    Slant {
        width: Math.max(58, valTxt.implicitWidth + 18)
        height: 26
        slant: Theme.chromeIsSlanted ? 4 : 0
        fill: Theme.chromeStepperFill
        borderColor: Theme.chromeIsBevel ? Theme.outline : Theme.gold
        borderWidth: Theme.chromeIsBevel ? Theme.chromeFrameBorder : 1.5
        shadowVisible: false
        anchors.verticalCenter: parent.verticalCenter
        Text {
            id: valTxt
            anchors.centerIn: parent
            text: (Number.isInteger(st.step) ? Math.round(st.value) : st.value.toFixed(2)) + st.suffix
            color: Theme.chromeIsBevel ? Theme.white : Theme.gold
            font.family: Theme.uiMonoFamily
            font.pixelSize: 11
            font.bold: true
            textFormat: Text.PlainText
        }
    }
    ManiaButton {
        text: "+"
        popOut: false
        fontSize: 12
        barHeight: 24
        hPadding: 6
        minWidth: 28
        slant: 4
        shadowSize: 1
        anchors.verticalCenter: parent.verticalCenter
        onClicked: st.stepped(Math.min(st.maxVal, Math.round((st.value + st.step) * 100) / 100))
    }
}
