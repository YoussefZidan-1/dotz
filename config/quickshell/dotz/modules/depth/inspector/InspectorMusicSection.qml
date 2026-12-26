import QtQuick
import qs.theme
import qs.components

// Lazy-loaded Music player widget settings section for DepthWidgetInspector.
Slant {
    id: root
    required property var insp

    width: parent ? parent.width : 300
    height: secCol.implicitHeight + 32
    slant: 6
    fill: Theme.ink
    borderColor: Theme.ink
    borderWidth: 2
    shadowVisible: true
    shadowColor: Theme.crimson
    shadowX: 4
    shadowY: 4
    padLeft: 16
    padRight: 16
    padTop: 14
    padBottom: 14

    component MiniToggle: ManiaButton {
        property bool checked: false
        accent: checked
        quiet: !checked
        fontSize: 10
        barHeight: 24
        popRoom: 6
        minWidth: 74
        slant: 6
        shadowSize: 2
    }

    Column {
        id: secCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 12

        CutoutText {
            text: "MUSIC PLAYER"
            color: Theme.gold
            outlineColor: Theme.ink
            shadowColor: Theme.ink
            outlineWidth: 1.8
            shadowX: 1.5
            shadowY: 2
            shadowSteps: 1
            font.family: Theme.displayFamily
            font.pixelSize: 13
        }

        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: [
                    { id: "square", l: "SQUARE" },
                    { id: "circle", l: "CIRCLE" },
                    { id: "vinyl",  l: "VINYL" }
                ]
                ManiaButton {
                    required property var modelData
                    text: modelData.l
                    accent: !!(root.insp.w && root.insp.w.artShape === modelData.id)
                    quiet: !(root.insp.w && root.insp.w.artShape === modelData.id)
                    fontSize: 10; barHeight: 22; popRoom: 5; minWidth: 74; slant: 5; shadowSize: 1
                    onClicked: root.insp.patch({ artShape: modelData.id })
                }
            }
        }

        Flow {
            width: parent.width
            spacing: 8
            MiniToggle { text: "ART"; checked: !!(root.insp.w && root.insp.w.showArt !== false); onClicked: root.insp.patch({ showArt: !(root.insp.w && root.insp.w.showArt !== false) }) }
            MiniToggle { text: "SPIN"; checked: !!(root.insp.w && root.insp.w.spinArt !== false); onClicked: root.insp.patch({ spinArt: !(root.insp.w && root.insp.w.spinArt !== false) }) }
            MiniToggle { text: "TITLE"; checked: !!(root.insp.w && root.insp.w.showTitle !== false); onClicked: root.insp.patch({ showTitle: !(root.insp.w && root.insp.w.showTitle !== false) }) }
            MiniToggle { text: "ARTIST"; checked: !!(root.insp.w && root.insp.w.showArtist !== false); onClicked: root.insp.patch({ showArtist: !(root.insp.w && root.insp.w.showArtist !== false) }) }
            MiniToggle { text: "BAR"; checked: !!(root.insp.w && root.insp.w.showProgress !== false); onClicked: root.insp.patch({ showProgress: !(root.insp.w && root.insp.w.showProgress !== false) }) }
            MiniToggle { text: "CTRLS"; checked: !!(root.insp.w && root.insp.w.showControls !== false); onClicked: root.insp.patch({ showControls: !(root.insp.w && root.insp.w.showControls !== false) }) }
            MiniToggle { text: "MINI EQ"; checked: !!(root.insp.w && root.insp.w.showMiniEq !== false); onClicked: root.insp.patch({ showMiniEq: !(root.insp.w && root.insp.w.showMiniEq !== false) }) }
            MiniToggle { text: "AUTO HIDE"; checked: !!(root.insp.w && root.insp.w.hideWhenStopped); onClicked: root.insp.patch({ hideWhenStopped: !(root.insp.w && root.insp.w.hideWhenStopped) }) }
        }

        ManiaSlider {
            visible: !!(root.insp.w && root.insp.w.showArt !== false)
            width: parent.width; wheelEnabled: false
            text: "ART SIZE"; accent: Theme.gold; accentDeep: Theme.goldDeep
            value: root.insp.w ? ((Number(root.insp.w.artSize || 78) - 40) / 120) : 0.32
            valueText: Math.round(root.insp.w ? (Number(root.insp.w.artSize) || 78) : 78) + "px"
            onMoved: (v) => root.insp.patch({ artSize: Math.round(40 + v * 120) })
        }
    }
}
