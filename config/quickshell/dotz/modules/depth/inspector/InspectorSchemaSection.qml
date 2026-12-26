import QtQuick
import qs.theme
import qs.components

// Generic schema-driven inspector section for drop-in widget plugins.
// Any widget manifest declaring `schema: [{ key, type, label, default, ... }]`
// automatically gets live toggle / slider / choice / text controls here!
Slant {
    id: root
    required property var insp
    required property var schema
    property string title: "PLUGIN OPTIONS"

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

    function valFor(field) {
        if (root.insp && root.insp.w && root.insp.w[field.key] !== undefined) return root.insp.w[field.key]
        return field.default
    }

    function setField(key, val) {
        if (!root.insp) return
        const p = ({})
        p[key] = val
        root.insp.patch(p)
    }

    Column {
        id: secCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 12

        CutoutText {
            text: root.title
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

        Repeater {
            model: root.schema || []
            Loader {
                id: fieldLoader
                required property var modelData
                width: secCol.width
                sourceComponent: {
                    const t = String((modelData && modelData.type) || "text")
                    if (t === "toggle") return toggleComp
                    if (t === "slider") return sliderComp
                    if (t === "choice") return choiceComp
                    return textComp
                }
                property var field: modelData
            }
        }
    }

    Component {
        id: toggleComp
        Row {
            property var f: parent.field
            width: parent.width
            spacing: 10
            ManiaButton {
                text: String(f.label || f.key).toUpperCase()
                accent: !!root.valFor(f)
                quiet: !root.valFor(f)
                fontSize: 10; barHeight: 24; popRoom: 6; minWidth: 96; slant: 6; shadowSize: 2
                onClicked: root.setField(f.key, !root.valFor(f))
            }
        }
    }

    Component {
        id: sliderComp
        ManiaSlider {
            property var f: parent.field
            readonly property real minV: f.min !== undefined ? Number(f.min) : 0
            readonly property real maxV: f.max !== undefined ? Number(f.max) : 100
            readonly property real stepV: f.step !== undefined ? Number(f.step) : 1
            readonly property real curV: Number(root.valFor(f) !== undefined ? root.valFor(f) : minV)
            width: parent.width; wheelEnabled: false
            text: String(f.label || f.key).toUpperCase()
            accent: Theme.gold; accentDeep: Theme.goldDeep
            value: maxV > minV ? Math.max(0, Math.min(1, (curV - minV) / (maxV - minV))) : 0
            valueText: (Number.isInteger(stepV) ? Math.round(curV) : curV.toFixed(2)) + (f.suffix || "")
            onMoved: (v) => {
                const raw = minV + v * (maxV - minV)
                const snapped = Math.round(raw / stepV) * stepV
                root.setField(f.key, Math.round(snapped * 1000) / 1000)
            }
        }
    }

    Component {
        id: choiceComp
        Flow {
            property var f: parent.field
            width: parent.width
            spacing: 6
            Repeater {
                model: Array.isArray(f.choices) ? f.choices : []
                ManiaButton {
                    required property var modelData
                    readonly property string cid: typeof modelData === "object" ? String(modelData.id) : String(modelData)
                    readonly property string clbl: typeof modelData === "object" ? String(modelData.label || modelData.id) : String(modelData)
                    text: clbl.toUpperCase()
                    accent: String(root.valFor(f)) === cid
                    quiet: String(root.valFor(f)) !== cid
                    fontSize: 10; barHeight: 22; popRoom: 5; minWidth: 68; slant: 5; shadowSize: 1
                    onClicked: root.setField(f.key, cid)
                }
            }
        }
    }

    Component {
        id: textComp
        Column {
            property var f: parent.field
            width: parent.width
            spacing: 4
            Text {
                text: String(f.label || f.key).toUpperCase()
                color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
            }
            Rectangle {
                width: parent.width; height: 28
                color: Theme.surfaceDeep
                border.color: tIn.activeFocus ? Theme.gold : Theme.blue
                border.width: 1.5
                TextInput {
                    id: tIn
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: Text.AlignVCenter; clip: true
                    color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 11
                    text: String(root.valFor(f) || "")
                    onAccepted: root.setField(f.key, text)
                    onEditingFinished: root.setField(f.key, text)
                }
            }
        }
    }
}
