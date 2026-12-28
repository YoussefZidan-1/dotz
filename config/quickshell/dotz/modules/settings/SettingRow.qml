import QtQuick
import qs.theme

// Reusable title + description + right-aligned control row for Settings pages.
Item {
    id: sr
    property string title: ""
    property string desc: ""
    default property alias control: ctrlSlot.data
    width: parent ? parent.width : 400
    height: Math.max(38, textCol.implicitHeight + 8, ctrlSlot.implicitHeight + 4)

    Column {
        id: textCol
        anchors.left: parent.left
        anchors.right: ctrlSlot.left
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3
        Text {
            width: parent.width
            text: sr.title
            elide: Text.ElideRight
            color: Theme.uiText
            font.family: Theme.uiMonoFamily
            font.pixelSize: 13
            font.bold: true
        }
        Text {
            visible: sr.desc.length > 0
            width: parent.width
            text: sr.desc
            wrapMode: Text.Wrap
            color: Theme.uiTextSub
            font.family: Theme.uiMonoFamily
            font.pixelSize: 11
        }
    }

    Row {
        id: ctrlSlot
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }
}
