import QtQuick
import qs.theme
import qs.components
import qs.services
import "../../../utils/widgetRegistry.js" as WidgetRegistry

// Schema-Driven Inspector Section Renderer (v2) for dotz.
// Supports:
//   - toggle | slider | choice | color (swatches + #HEX) | text | divider
//   - Declarative conditional visibility (`visibleWhen`) via WidgetRegistry.evalCondition()
//   - Per-field reset-to-default button
Slant {
    id: root
    required property var insp
    required property var schema
    property string title: "PLUGIN OPTIONS"
    property color accentColor: Theme.gold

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
        if (root.insp && root.insp.w && field.key && root.insp.w[field.key] !== undefined) {
            return root.insp.w[field.key]
        }
        return field.default
    }

    function isModified(field) {
        if (!field || !field.key || field.default === undefined) return false
        return JSON.stringify(root.valFor(field)) !== JSON.stringify(field.default)
    }

    function setField(key, val) {
        if (!root.insp || !key) return
        const p = ({})
        p[key] = val
        root.insp.patch(p)
    }

    function fieldVisible(field) {
        if (!field) return false
        return WidgetRegistry.evalCondition(field.visibleWhen, root.insp ? root.insp.w : null)
    }

    Column {
        id: secCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 12

        CutoutText {
            text: root.title
            color: root.accentColor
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
                readonly property bool shown: root.fieldVisible(modelData)
                property var field: modelData
                width: secCol.width
                active: shown
                visible: shown
                sourceComponent: {
                    const t = String((modelData && modelData.type) || "text")
                    if (t === "toggle") return toggleComp
                    if (t === "slider") return sliderComp
                    if (t === "choice") return choiceComp
                    if (t === "color") return colorComp
                    if (t === "divider") return dividerComp
                    return textComp
                }
            }
        }
    }

    Component {
        id: dividerComp
        Rectangle {
            width: parent ? parent.width : 100
            height: 1
            color: Theme.gridLine
        }
    }

    Component {
        id: toggleComp
        Row {
            property var f: parent.field
            width: parent ? parent.width : 100
            spacing: 8
            ManiaButton {
                text: String(f.label || f.key).toUpperCase()
                accent: !!root.valFor(f)
                quiet: !root.valFor(f)
                fontSize: 10; barHeight: 24; popRoom: 6; minWidth: 96; slant: 6; shadowSize: 2
                onClicked: root.setField(f.key, !root.valFor(f))
            }
            Text {
                visible: root.isModified(f)
                anchors.verticalCenter: parent.verticalCenter
                text: "↺"
                color: Theme.muted; font.pixelSize: 12
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.setField(f.key, f.default) }
            }
        }
    }

    Component {
        id: sliderComp
        Item {
            property var f: parent.field
            readonly property real minV: f.min !== undefined ? Number(f.min) : 0
            readonly property real maxV: f.max !== undefined ? Number(f.max) : 100
            readonly property real stepV: f.step !== undefined ? Number(f.step) : 1
            readonly property real curV: Number(root.valFor(f) !== undefined ? root.valFor(f) : minV)
            width: parent ? parent.width : 100
            height: sl.implicitHeight
            ManiaSlider {
                id: sl
                width: parent.width - (root.isModified(parent.f) ? 20 : 0)
                wheelEnabled: false
                text: String(parent.f.label || parent.f.key).toUpperCase()
                accent: root.accentColor; accentDeep: Theme.goldDeep
                value: parent.maxV > parent.minV ? Math.max(0, Math.min(1, (parent.curV - parent.minV) / (parent.maxV - parent.minV))) : 0
                valueText: (Number.isInteger(parent.stepV) ? Math.round(parent.curV) : parent.curV.toFixed(2)) + (parent.f.suffix || "")
                onMoved: (v) => {
                    const raw = parent.minV + v * (parent.maxV - parent.minV)
                    const snapped = Math.round(raw / parent.stepV) * parent.stepV
                    root.setField(parent.f.key, Math.round(snapped * 1000) / 1000)
                }
            }
            Text {
                visible: root.isModified(parent.f)
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                text: "↺"; color: Theme.muted; font.pixelSize: 12
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.setField(parent.f.key, parent.f.default) }
            }
        }
    }

    Component {
        id: choiceComp
        Column {
            property var f: parent.field
            width: parent ? parent.width : 100
            spacing: 5
            Row {
                spacing: 8
                Text {
                    visible: !!(f.label)
                    text: String(f.label || "").toUpperCase()
                    color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                }
                Text {
                    visible: root.isModified(f)
                    text: "↺"; color: Theme.muted; font.pixelSize: 11
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.setField(f.key, f.default) }
                }
            }
            Flow {
                width: parent.width; spacing: 6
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
    }

    Component {
        id: colorComp
        Column {
            id: cc
            property var f: parent.field
            readonly property string curHex: String(root.valFor(f) || "#FFFFFF")
            readonly property var swatches: {
                const raw = (Depth.palette && Depth.palette.length > 0 ? Depth.palette.slice(0, 4) : []).concat([
                    "#FFFFFF", "#F8E000", "#28D8FF", "#00A838", "#D81800", "#4F8BFF"
                ])
                const seen = ({})
                const out = []
                for (let i = 0; i < raw.length; i++) {
                    const u = String(raw[i] || "").toUpperCase()
                    if (!u || seen[u]) continue
                    seen[u] = true
                    out.push(u)
                }
                return out
            }
            width: parent ? parent.width : 100
            spacing: 6
            Row {
                spacing: 8
                Text { text: String(f.label || f.key).toUpperCase(); color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true }
                Text {
                    visible: root.isModified(f)
                    text: "↺"; color: Theme.muted; font.pixelSize: 11
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.setField(f.key, f.default) }
                }
            }
            Flow {
                width: parent.width; spacing: 6
                Repeater {
                    model: cc.swatches
                    Rectangle {
                        required property string modelData
                        width: 24; height: 24; radius: 4
                        color: modelData
                        border.color: cc.curHex.toUpperCase() === modelData.toUpperCase() ? Theme.gold : Theme.ink
                        border.width: cc.curHex.toUpperCase() === modelData.toUpperCase() ? 2.5 : 1.5
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.setField(cc.f.key, modelData) }
                    }
                }
                Rectangle {
                    width: 82; height: 24; radius: 4
                    color: Theme.surfaceDeep
                    border.color: hxIn.activeFocus ? Theme.gold : Theme.blue; border.width: 1.5
                    TextInput {
                        id: hxIn
                        anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                        verticalAlignment: Text.AlignVCenter; clip: true
                        color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                        text: cc.curHex
                        onAccepted: {
                            const v = text.trim()
                            if (/^#[0-9a-fA-F]{3,8}$/.test(v)) root.setField(cc.f.key, v.toUpperCase())
                        }
                    }
                }
            }
        }
    }

    Component {
        id: textComp
        Column {
            property var f: parent.field
            width: parent ? parent.width : 100
            spacing: 4
            Row {
                spacing: 8
                Text {
                    text: String(f.label || f.key).toUpperCase()
                    color: Theme.muted; font.family: Theme.uiMonoFamily; font.pixelSize: 10; font.bold: true
                }
                Text {
                    visible: root.isModified(f)
                    text: "↺"; color: Theme.muted; font.pixelSize: 11
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.setField(f.key, f.default) }
                }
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
                    function commitIfChanged() {
                        if (text !== String(root.valFor(f) || "")) root.setField(f.key, text)
                    }
                    onAccepted: commitIfChanged()
                    onEditingFinished: commitIfChanged()
                }
                Text {
                    anchors.left: parent.left; anchors.leftMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    visible: tIn.text.length === 0 && !!(f.placeholder)
                    text: String(f.placeholder || "")
                    color: Theme.textPlaceholder; font.family: Theme.uiMonoFamily; font.pixelSize: 10
                }
            }
        }
    }
}
