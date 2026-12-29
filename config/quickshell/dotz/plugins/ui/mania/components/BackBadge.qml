import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.core.kit

// Iconic Sonic Mania "(B) BACK" badge:
// Red circle (#D81800) with black border, outer slate ring (#88A0B8), bold
// dark B glyph, attached to a dark slanted tag with white outlined label.
Item {
    id: root

    property string keyText: "B"
    property string label: "BACK"
    property real badgeSize: 38
    property int labelSize: 20
    property bool showLabel: true
    property bool interactive: true

    signal clicked()

    readonly property bool hovered: mouse.containsMouse && interactive
    readonly property bool held: mouse.pressed && interactive

    implicitWidth: root.showLabel ? Math.ceil(tagBox.x + tagBox.width) : root.badgeSize
    implicitHeight: badgeSize + 6
    scale: held ? 0.94 : (hovered ? 1.06 : 1.0)
    Behavior on scale { SpringAnimation { spring: 5; damping: 0.3 } }

    // Slanted dark tag extending right behind the badge
    Item {
        id: tagBox
        visible: root.showLabel
        x: root.badgeSize * 0.65
        anchors.verticalCenter: parent.verticalCenter
        width: labelTxt.implicitWidth + Math.round(root.labelSize * 1.45)
        height: Math.max(18, Math.round(root.labelSize * 1.2))

        Shape {
            anchors.fill: parent
            ShapePath {
                fillColor: root.hovered ? Theme.blue : Theme.tagFill
                strokeWidth: 0
                startX: 0
                startY: 0
                PathLine { x: Math.max(0, tagBox.width - Math.round(tagBox.height * 0.66)); y: 0 }
                PathLine { x: tagBox.width; y: tagBox.height }
                PathLine { x: 0; y: tagBox.height }
                PathLine { x: 0; y: 0 }
            }
        }

        // Crisp white outlined text popping out above the dark tag, lifting higher on hover
        CutoutText {
            id: labelTxt
            x: Math.round(root.labelSize * 0.6)
            y: root.hovered ? -Math.round(root.labelSize * 0.65) : -Math.round(root.labelSize * 0.35)
            text: root.label
            uppercase: true
            color: root.hovered ? Theme.gold : Theme.white
            outlineColor: Theme.ink
            shadowColor: Theme.ink
            outlineWidth: Math.max(1.8, Math.min(2.6, root.labelSize * 0.125))
            shadowX: 1.5
            shadowY: 2.5
            shadowSteps: 2
            font.family: Theme.displayFamily
            font.pixelSize: root.labelSize
            font.weight: Theme.weightHeavy
            font.letterSpacing: Math.max(0.5, root.labelSize * 0.06)

            Behavior on y {
                SpringAnimation { spring: 6.0; damping: 0.34 }
            }
        }
    }

    // Outer slate-blue ring (#88A0B8)
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: root.badgeSize
        height: root.badgeSize
        radius: width / 2
        color: Theme.ringSlate
        border.color: Theme.ink
        border.width: 2

        // Inner signal-red button circle (#D81800)
        Rectangle {
            anchors.centerIn: parent
            width: parent.width - 8
            height: parent.height - 8
            radius: width / 2
            color: root.hovered ? Theme.gold : Theme.red
            border.color: Theme.ink
            border.width: 2.5

            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 0.5
                text: root.keyText
                color: Theme.badgeInk
                font.family: Theme.displayFamily
                font.pixelSize: Math.round(root.badgeSize * 0.52)
                font.weight: Theme.weightHeavy
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
