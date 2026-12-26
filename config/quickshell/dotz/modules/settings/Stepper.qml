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
    spacing: 6

    ManiaButton {
        text: "-"
        fontSize: 12
        barHeight: 24
        popRoom: 6
        minWidth: 28
        slant: 5
        shadowSize: 2
        onClicked: st.stepped(Math.max(st.minVal, Math.round((st.value - st.step) * 100) / 100))
    }
    Slant {
        width: Math.max(68, valTxt.implicitWidth + 20)
        height: 24
        slant: Theme.isPixelSkin ? 0 : 5
        fill: Theme.isPixelSkin ? (Theme.isDark ? "#181818" : "#404040") : Theme.ink
        borderColor: Theme.isPixelSkin ? Theme.outline : Theme.gold
        borderWidth: Theme.isPixelSkin ? 2 : 1.5
        shadowVisible: false
        anchors.verticalCenter: parent.verticalCenter
        Text {
            id: valTxt
            anchors.centerIn: parent
            text: (Number.isInteger(st.step) ? Math.round(st.value) : st.value.toFixed(2)) + st.suffix
            color: Theme.isPixelSkin ? "#FFFFFF" : Theme.gold
            font.family: Theme.uiMonoFamily
            font.pixelSize: 11
            font.bold: true
        }
    }
    ManiaButton {
        text: "+"
        fontSize: 12
        barHeight: 24
        popRoom: 6
        minWidth: 28
        slant: 5
        shadowSize: 2
        onClicked: st.stepped(Math.min(st.maxVal, Math.round((st.value + st.step) * 100) / 100))
    }
}
