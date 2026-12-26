import QtQuick
import qs.theme
import qs.components

// Reusable ON/OFF slanted toggle pill for Settings pages.
// Knob and label are positioned strictly relative to Slant's inner contentItem
// (`parent.width` / `parent.height`) so they stay perfectly centered and NEVER
// overflow or drift regardless of slant width, font, or theme!
Slant {
    id: tp
    property bool checked: false
    signal toggled()
    width: 68
    height: 26
    slant: 6
    fill: tp.checked ? Theme.green : Theme.tagFill
    borderColor: tp.checked ? Theme.gold : Theme.ringSlate
    borderWidth: 1.5
    shadowVisible: false

    Behavior on fill { ColorAnimation { duration: 140 } }

    Rectangle {
        id: knob
        width: 22
        height: Math.max(14, parent.height - 6)
        anchors.verticalCenter: parent.verticalCenter
        x: tp.checked ? (parent.width - width - 3) : 3
        color: Theme.white
        border.color: Theme.ink
        border.width: 1.5
        Behavior on x { SpringAnimation { spring: 6.5; damping: 0.38 } }
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        x: tp.checked ? 6 : (parent.width - implicitWidth - 6)
        text: tp.checked ? "ON" : "OFF"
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
