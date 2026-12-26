import QtQuick
import qs.theme
import qs.components

// Clickable quick-mode shortcut chips shown under the collapsed Spotlight bar.
Row {
    id: chips
    spacing: 8

    signal modeSelected(string prefix)
    signal browseAllRequested()

    readonly property var items: [
        { lbl: ": EMOJI",   go: ":" },
        { lbl: "KAO",       go: "kao " },
        { lbl: "CLIPBOARD", go: "clip " },
        { lbl: "★ FAVS",    go: "fav " },
        { lbl: "= CALC",    go: "=" },
        { lbl: "> CMDS",    go: ">" },
        { lbl: "APPS",      go: "" }
    ]

    Repeater {
        model: chips.items
        Slant {
            required property var modelData
            width: chipTxt.implicitWidth + 18
            height: 20
            slant: 6
            fill: cm.containsMouse ? Theme.blue : Theme.ink
            borderColor: cm.containsMouse ? Theme.gold : Theme.ink
            borderWidth: 1.5
            shadowVisible: false

            Text {
                id: chipTxt
                anchors.centerIn: parent
                text: modelData.lbl
                color: cm.containsMouse ? Theme.gold : Theme.white
                font.family: Theme.monoFamily
                font.pixelSize: 10
            }
            MouseArea {
                id: cm
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (modelData.go.length > 0) chips.modeSelected(modelData.go)
                    else chips.browseAllRequested()
                }
            }
        }
    }
}
