import QtQuick
import qs.theme
import qs.components

// Reusable ON/OFF slanted toggle pill for Settings pages.
Slant {
    id: tp
    property bool checked: false
    signal toggled()
    width: 72
    height: 26
    slant: 7
    fill: tp.checked ? Theme.green : Theme.tagFill
    borderColor: tp.checked ? Theme.gold : Theme.ringSlate
    borderWidth: 1.5
    shadowVisible: false

    Behavior on fill { ColorAnimation { duration: 140 } }

    Rectangle {
        width: 24
        height: 18
        y: 4
        x: tp.checked ? (tp.width - width - 8) : 8
        color: Theme.white
        border.color: Theme.ink
        border.width: 1.5
        Behavior on x { SpringAnimation { spring: 6.5; damping: 0.36 } }
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        x: tp.checked ? 14 : (tp.width - implicitWidth - 14)
        text: tp.checked ? "ON" : "OFF"
        color: Theme.white
        font.family: Theme.monoFamily
        font.pixelSize: 10
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: tp.toggled()
    }
}
