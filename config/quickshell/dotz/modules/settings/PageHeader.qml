import QtQuick
import qs.theme
import qs.components

// Standard responsive page header shared by all Settings sections.
// Wraps status pill & stacks action buttons cleanly underneath on narrow viewports.
Item {
    id: hdr

    property string title: ""
    property string subtitle: ""
    property string statusText: ""
    property color statusColor: Theme.green
    default property alias actions: actFlow.data

    readonly property real naturalActionsW: {
        let w = 0
        const kids = actFlow.visibleChildren
        let count = 0
        for (let i = 0; i < kids.length; i++) {
            const kw = kids[i].implicitWidth > 0 ? kids[i].implicitWidth : kids[i].width
            if (count > 0) w += actFlow.spacing
            w += kw
            count++
        }
        return w
    }
    readonly property bool hasActions: actFlow.visibleChildren.length > 0
    readonly property bool stackActions: hdr.hasActions && (hdr.width < 660 || hdr.naturalActionsW > hdr.width * 0.48)

    width: parent ? parent.width : 600
    height: hdr.stackActions
        ? (textCol.implicitHeight + (hdr.hasActions ? actFlow.implicitHeight + 10 : 0) + 6)
        : Math.max(44, textCol.implicitHeight + 6, actFlow.implicitHeight + 4)

    Column {
        id: textCol
        anchors.left: parent.left
        anchors.right: hdr.stackActions ? parent.right : (hdr.hasActions ? actFlow.left : parent.right)
        anchors.rightMargin: hdr.stackActions ? 0 : (hdr.hasActions ? 14 : 0)
        y: hdr.stackActions ? 2 : Math.round((parent.height - implicitHeight) / 2)
        spacing: 3

        Flow {
            width: parent.width
            spacing: 10

            CutoutText {
                visible: Theme.chromeUseCutoutText
                text: hdr.title
                uppercase: true
                color: Theme.gold
                bottomColor: Theme.goldDeep
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2.2
                shadowX: 2
                shadowY: 2.5
                shadowSteps: 2
                font.family: Theme.logoFamily
                font.pixelSize: 28
            }

            Text {
                visible: !Theme.chromeUseCutoutText
                text: hdr.title
                color: Theme.textOnCanvas
                font.family: Theme.displayFamily
                font.pixelSize: 22
                font.weight: Font.Bold
                textFormat: Text.PlainText
            }

            Slant {
                visible: hdr.statusText.length > 0 && Theme.chromeIsSlanted
                y: Theme.chromeUseCutoutText ? 8 : 3
                width: stSlantLbl.implicitWidth + 24
                height: 22
                slant: 7
                fill: Theme.surfaceDark
                borderColor: hdr.statusColor
                borderWidth: 2
                shadowVisible: Theme.chromeHasHardShadow
                shadowColor: Theme.ink
                shadowX: 2
                shadowY: 2
                Text {
                    id: stSlantLbl
                    anchors.centerIn: parent
                    text: hdr.statusText
                    color: hdr.statusColor
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 10
                    font.bold: true
                    textFormat: Text.PlainText
                }
            }

            Rectangle {
                visible: hdr.statusText.length > 0 && !Theme.chromeIsSlanted
                y: 3
                width: stLbl.implicitWidth + 14
                height: 20
                radius: Theme.chromeIsBevel ? 0 : 10
                color: Theme.surfaceDark
                border.color: hdr.statusColor
                border.width: Theme.chromeIsBevel ? Theme.chromeFrameBorder : 1.5
                Text {
                    id: stLbl
                    anchors.centerIn: parent
                    text: hdr.statusText
                    color: hdr.statusColor
                    font.family: Theme.uiMonoFamily
                    font.pixelSize: 10
                    font.bold: true
                    textFormat: Text.PlainText
                }
            }
        }

        Text {
            visible: hdr.subtitle.length > 0
            width: parent.width
            text: hdr.subtitle
            color: Theme.textOnCanvas
            opacity: 0.78
            font.family: Theme.uiMonoFamily
            font.pixelSize: 11
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }

    Flow {
        id: actFlow
        anchors.left: hdr.stackActions ? parent.left : undefined
        anchors.right: parent.right
        y: hdr.stackActions ? (textCol.y + textCol.implicitHeight + 10) : Math.round((parent.height - implicitHeight) / 2)
        width: hdr.stackActions ? parent.width : Math.min(hdr.width * 0.52, hdr.naturalActionsW)
        layoutDirection: hdr.stackActions ? Qt.LeftToRight : Qt.RightToLeft
        spacing: 8
    }
}
