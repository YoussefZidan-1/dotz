import QtQuick
import qs.theme
import qs.components

// Reusable Settings card container (usable by built-in tabs and plugin pages).
Slant {
    default property alias inner: cardCol.data
    width: parent ? parent.width : 400
    height: cardCol.implicitHeight + 28
    slant: Theme.isPixelSkin ? 0 : 6
    fill: Theme.isPixelSkin ? "#B4B4B4" : Theme.surfaceDark
    borderColor: Theme.ink
    borderWidth: 2
    shadowVisible: !Theme.isPixelSkin
    shadowColor: Theme.ink
    shadowX: 4
    shadowY: 4
    padLeft: 18
    padRight: 18
    padTop: 14
    padBottom: 14

    Column {
        id: cardCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 11
    }
}
