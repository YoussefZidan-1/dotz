import QtQuick
import qs.theme
import qs.components

// Calm, chrome-adaptive Settings card container with optional collapsible header
// and jump-to-section highlight pulse (used by built-in tabs and plugin pages).
Slant {
    id: card

    property string title: ""
    property string subtitle: ""
    property color titleColor: Theme.gold
    property bool collapsible: false
    property bool expanded: true
    property string rowId: ""
    property bool highlighted: false
    property int pad: 16
    default property alias inner: cardCol.data

    readonly property bool hasHeader: card.title.length > 0
    readonly property bool bodyVisible: !card.collapsible || card.expanded

    width: parent ? parent.width : 400
    height: outerCol.implicitHeight + card.pad * 2
    slant: Theme.chromeIsSlanted ? 9 : 0
    fill: Theme.surfaceDark
    borderColor: card.highlighted ? Theme.gold : (Theme.chromeIsBevel ? Theme.outline : Theme.ink)
    borderWidth: card.highlighted ? 3 : (Theme.chromeIsBevel ? Theme.chromeFrameBorder : (Theme.chromeIsSlanted ? 2.5 : 1.5))
    shadowVisible: Theme.chromeHasHardShadow
    shadowColor: card.highlighted ? Theme.gold : Theme.ink
    shadowX: Theme.chromeIsSlanted ? 5 : 3
    shadowY: Theme.chromeIsSlanted ? 5 : 3
    padLeft: card.pad + (Theme.chromeIsSlanted ? 4 : 0)
    padRight: card.pad + (Theme.chromeIsSlanted ? 4 : 0)
    padTop: card.pad
    padBottom: card.pad

    Behavior on borderColor { enabled: !Config.reducedMotion; ColorAnimation { duration: 180 } }

    Column {
        id: outerCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: card.bodyVisible ? 12 : 0

        Item {
            visible: card.hasHeader
            width: parent.width
            height: visible ? Math.max(22, hdrTextCol.implicitHeight) : 0

            Column {
                id: hdrTextCol
                anchors.left: parent.left
                anchors.right: card.collapsible ? chevTxt.left : parent.right
                anchors.rightMargin: card.collapsible ? 8 : 0
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                CutoutText {
                    visible: Theme.chromeUseCutoutText
                    width: parent.width
                    text: card.title
                    uppercase: true
                    color: card.titleColor
                    outlineColor: Theme.ink
                    shadowColor: Theme.ink
                    outlineWidth: 1.5
                    shadowX: 1.5
                    shadowY: 1.5
                    shadowSteps: 1
                    elide: Text.ElideRight
                    font.family: Theme.logoFamily
                    font.pixelSize: 15
                }

                Text {
                    visible: !Theme.chromeUseCutoutText
                    width: parent.width
                    text: card.title
                    color: card.titleColor
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 12
                    font.bold: true
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
                Text {
                    visible: card.subtitle.length > 0
                    width: parent.width
                    text: card.subtitle
                    color: Theme.uiTextSub
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 11
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                }
            }

            Text {
                id: chevTxt
                visible: card.collapsible
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: card.expanded ? "▲" : "▼"
                color: card.expanded ? Theme.gold : Theme.uiTextSub
                font.family: Theme.uiMonoFamily
                font.pixelSize: 11
            }

            MouseArea {
                enabled: card.collapsible
                anchors.fill: parent
                cursorShape: card.collapsible ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: card.expanded = !card.expanded
            }
        }

        Column {
            id: cardCol
            visible: card.bodyVisible
            width: parent.width
            spacing: 11
        }
    }
}
