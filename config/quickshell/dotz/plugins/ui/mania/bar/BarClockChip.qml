import QtQuick
import qs.theme
import qs.components
import qs.services

// Centered Mania clock chip with seconds/AM-PM pill synced to Time.qml.
// Click toggles the expanded Mania Hub dashboard.
Item {
    id: clockBox
    readonly property real naturalW: clockRow.implicitWidth + 46
    height: 48

    Slant {
        id: clockBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        height: 32
        slant: 12
        fill: Theme.blue
        borderColor: Theme.ink
        borderWidth: 2.5
        shadowVisible: true
        shadowColor: clockMouse.containsMouse ? Theme.crimson : Theme.ink
        shadowX: 4
        shadowY: 4
        lift: clockMouse.containsMouse ? 2 : 0
    }

    Row {
        id: clockRow
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: -clockBar.lift
        y: clockMouse.containsMouse ? (clockBar.y - implicitHeight * 0.56) : (clockBar.y - implicitHeight * 0.36)
        spacing: 8
        scale: clockMouse.containsMouse ? 1.06 : 1.0
        transformOrigin: Item.Bottom

        Behavior on y { SpringAnimation { spring: 6.2; damping: 0.34 } }
        Behavior on scale { SpringAnimation { spring: 6.0; damping: 0.32 } }

        CutoutText {
            text: Time.time
            color: Time.heroTop
            bottomColor: Time.heroBot
            outlineColor: Theme.ink
            shadowColor: Theme.ink
            outlineWidth: 2.8
            shadowX: 2
            shadowY: 3.5
            shadowSteps: 2
            font.family: Theme.displayFamily
            font.pixelSize: 30
            font.weight: Theme.weightHeavy
            font.letterSpacing: 1.5
            anchors.verticalCenter: parent.verticalCenter
        }

        Slant {
            id: secBadge
            visible: Time.showSec || Time.ampm.length > 0
            width: Math.max(44, secTxt.implicitWidth + 22)
            height: 24
            slant: 6
            fill: Theme.blueDeep
            borderColor: Time.heroTop
            borderWidth: 1.5
            shadowVisible: false
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 2

            Text {
                id: secTxt
                anchors.centerIn: parent
                text: (Time.showSec && Time.ampm.length > 0) ? (Time.seconds + " " + Time.ampm) : (Time.showSec ? Time.seconds : Time.ampm)
                color: Theme.white
                font.family: Theme.logoFamily
                font.pixelSize: 13
                font.letterSpacing: 0.8
                textFormat: Text.PlainText
            }
        }
    }

    MouseArea {
        id: clockMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: ShellState.togglePanel("dashboard")
    }
}
