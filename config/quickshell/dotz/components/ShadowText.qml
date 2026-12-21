import QtQuick
import qs.theme

// Mania-style crisp outlined drop-shadow text.
// Supports both clean crisp outlines and hard offset shadows.
Item {
    id: root

    property string text: ""
    property alias font: txt.font
    property color color: Theme.white
    property color shadowColor: Theme.ink
    property color outlineColor: Theme.ink
    property real outlineWidth: 0
    property real offset: 2
    property int elide: Text.ElideNone
    property int horizontalAlignment: Text.AlignLeft
    property int verticalAlignment: Text.AlignVCenter
    property bool shadowVisible: true

    readonly property bool elided: elide !== Text.ElideNone
    readonly property real pad: Math.ceil(outlineWidth)
    readonly property real shadowSize: shadowVisible ? offset : 0
    implicitWidth: txt.implicitWidth + shadowSize + pad * 2
    implicitHeight: txt.implicitHeight + shadowSize + pad * 2

    Text {
        id: shadow
        visible: root.shadowVisible
        x: root.pad + root.offset
        y: root.pad + root.offset
        width: root.elided ? Math.max(0, root.width - root.offset - root.pad * 2) : implicitWidth
        height: implicitHeight
        text: root.text
        font: txt.font
        color: root.shadowColor
        elide: root.elide
        horizontalAlignment: root.horizontalAlignment
        verticalAlignment: root.verticalAlignment
        textFormat: Text.PlainText
    }

    Repeater {
        model: root.outlineWidth > 0 ? 8 : 0
        Text {
            required property int index
            readonly property real angle: index * Math.PI / 4
            x: root.pad + Math.cos(angle) * root.outlineWidth
            y: root.pad + Math.sin(angle) * root.outlineWidth
            width: root.elided ? Math.max(0, root.width - root.shadowSize - root.pad * 2) : implicitWidth
            height: implicitHeight
            text: root.text
            font: txt.font
            color: root.outlineColor
            elide: root.elide
            horizontalAlignment: root.horizontalAlignment
            verticalAlignment: root.verticalAlignment
            textFormat: Text.PlainText
        }
    }

    Text {
        id: txt
        x: root.pad
        y: root.pad
        width: root.elided ? Math.max(0, root.width - root.shadowSize - root.pad * 2) : implicitWidth
        height: implicitHeight
        text: root.text
        color: root.color
        elide: root.elide
        horizontalAlignment: root.horizontalAlignment
        verticalAlignment: root.verticalAlignment
        textFormat: Text.PlainText
    }
}
