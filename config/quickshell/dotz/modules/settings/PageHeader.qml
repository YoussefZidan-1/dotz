import QtQuick
import qs.theme
import qs.components

// Standard uncluttered page header shared by all Settings sections.
Item {
    id: hdr

    property string title: ""
    property string subtitle: ""
    property string statusText: ""
    property color statusColor: Theme.green
    default property alias actions: actRow.data

    width: parent ? parent.width : 600
    height: Math.max(44, textCol.implicitHeight + 6, actRow.implicitHeight + 4)

    Column {
        id: textCol
        anchors.left: parent.left
        anchors.right: actRow.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Row {
            spacing: 10
            width: parent.width

            Text {
                text: hdr.title
                color: Theme.textOnCanvas
                font.family: Theme.displayFamily
                font.pixelSize: 22
                font.weight: Font.Bold
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Rectangle {
                visible: hdr.statusText.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: stLbl.implicitWidth + 14
                height: 20
                radius: Theme.chromeIsSlanted ? 0 : 10
                color: Theme.surfaceDark
                border.color: hdr.statusColor
                border.width: 1.5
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

    Row {
        id: actRow
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }
}
