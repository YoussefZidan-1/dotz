import QtQuick
import qs.theme

// Neutral core Kit Badge supporting tone: "neutral" | "accent" | "success" | "warning" | "danger".
Rectangle {
    id: root

    property string text: ""
    property string tone: "neutral"

    readonly property color toneCol: root.tone === "accent" ? Theme.accent
        : (root.tone === "success" ? Theme.success
        : (root.tone === "warning" ? Theme.warning
        : (root.tone === "danger" ? Theme.danger : Theme.border)))

    implicitWidth: lbl.implicitWidth + 14
    implicitHeight: 20
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radius > 0 ? height / 2 : 0
    color: root.tone === "neutral" ? Theme.surfaceHover : Qt.alpha(root.toneCol, 0.18)
    border.color: root.toneCol
    border.width: 1

    Text {
        id: lbl
        anchors.centerIn: parent
        text: root.text
        color: Theme.uiText
        font.family: Theme.uiMonoFamily
        font.pixelSize: 10
        font.bold: true
        textFormat: Text.PlainText
    }
}
