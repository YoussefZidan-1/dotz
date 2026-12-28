import QtQuick
import qs.theme

// Neutral core Kit Header.
Column {
    id: root

    property string text: ""
    property string subtitle: ""
    property int fontSize: 18

    width: parent ? parent.width : 320
    spacing: 2

    Text {
        width: parent.width
        text: root.text
        color: Theme.uiText
        font.family: Theme.uiMonoFamily
        font.pixelSize: root.fontSize
        font.weight: Font.Bold
        elide: Text.ElideRight
        textFormat: Text.PlainText
    }

    Text {
        visible: root.subtitle.length > 0
        width: parent.width
        text: root.subtitle
        color: Theme.uiTextSub
        font.family: Theme.uiMonoFamily
        font.pixelSize: 11
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
    }
}
