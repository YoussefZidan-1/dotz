import QtQuick
import qs.theme
import qs.components

// Calm slanted section card container used across Control Center Home & Subpages.
Slant {
    id: card

    property string title: ""
    property color titleColor: Theme.gold
    property int pad: 12
    default property alias inner: contentCol.data

    width: parent ? parent.width : 400
    height: outerCol.implicitHeight + card.pad * 2
    slant: Theme.chromeIsSlanted ? 6 : 0
    fill: Theme.surfaceDark
    borderColor: Theme.ink
    borderWidth: Theme.chromeIsSlanted ? 2 : 1.5
    shadowVisible: Theme.chromeHasHardShadow
    shadowColor: Theme.ink
    shadowX: 2
    shadowY: 2
    padLeft: card.pad
    padRight: card.pad
    padTop: card.pad
    padBottom: card.pad

    Column {
        id: outerCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 8

        Text {
            visible: card.title.length > 0
            width: parent.width
            text: card.title
            color: card.titleColor
            font.family: Theme.uiMonoFamily
            font.pixelSize: 10
            font.bold: true
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        Column {
            id: contentCol
            width: parent.width
            spacing: 8
        }
    }
}
