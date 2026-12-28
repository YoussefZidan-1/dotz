import QtQuick
import qs.theme
import qs.components
import qs.services
import "inspector"
import "../../utils/depthPresets.js" as Presets
import "../../utils/widgetRegistry.js" as WidgetRegistry

// Authentic Sonic Mania Context-Aware Widget Settings Inspector (⚙ Knob):
//   - Automatically adapts controls for CLOCK, CAVA visualizer, or MUSIC player!
//   - Spacious 476px layout with Flow wrapping -> ZERO overlapping elements!
//   - Every ManiaSlider sets `wheelEnabled: false` so scrolling NEVER tweaks bars!
//   - Every color setting (Primary, Secondary, Outline, Shadow, Background Card)
//     shows wallpaper swatches FIRST + a CUSTOM button with H/S/V sliders & #HEX!
Item {
    id: insp

    property bool open: false
    property bool engineExpanded: false
    property bool bgExpanded: false
    signal draggedTo(real nx, real ny)
    property bool headerDragging: false
    property real hdStartMX: 0
    property real hdStartMY: 0
    property real hdStartX: 0
    property real hdStartY: 0

    readonly property var w: {
        const _v = Depth.widgetsVersion
        return Depth.selectedWidget()
    }
    readonly property string wType: w ? String(w.type || "full") : "full"
    readonly property var wMeta: WidgetRegistry.metaFor(wType)
    readonly property string wCat: WidgetRegistry.categoryFor(wType)
    readonly property var wSections: WidgetRegistry.inspectorSections(wType)
    readonly property bool hasEq: WidgetRegistry.hasCapability(wType, "needsCava") || (WidgetRegistry.hasCapability(wType, "needsMedia") && !!(w && w.showMiniEq))
    readonly property var pluginSchema: WidgetRegistry.schemaFor(wType)
    readonly property bool hasCustomSchema: WidgetRegistry.rendererFor(wType) === "plugin" || WidgetRegistry.isKind(wType, "text") || WidgetRegistry.isKind(wType, "image")
    readonly property color accentColor: {
        const tok = WidgetRegistry.accentTokenFor(wType)
        if (tok === "cyan") return Theme.cyan
        if (tok === "green") return Theme.green
        if (tok === "blue") return Theme.blue
        if (tok === "red") return Theme.red
        return Theme.gold
    }
    function cap(name) { return WidgetRegistry.hasCapability(insp.wType, name) }
    function hasSec(id) { return insp.wSections.indexOf(id) >= 0 }

    width: 476
    height: Math.min(720, parent ? parent.height - 208 : 620)

    scale: open ? 1.0 : 0.86
    opacity: open ? 1.0 : 0.0
    visible: opacity > 0.01 && !!w
    transformOrigin: Item.Right

    Behavior on scale { SpringAnimation { spring: 6.0; damping: 0.34; mass: 0.72 } }
    Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

    onWChanged: {
        if (!w) return
        if (!nameInput.activeFocus && nameInput.text !== w.name) nameInput.text = w.name
        const nextW = Number(w.customWidth) > 0 ? String(Math.round(Number(w.customWidth))) : "AUTO"
        if (!wBox.activeFocus && wBox.text !== nextW) wBox.text = nextW
        const nextH = Number(w.customHeight) > 0 ? String(Math.round(Number(w.customHeight))) : "AUTO"
        if (!hBox.activeFocus && hBox.text !== nextH) hBox.text = nextH
    }

    function patch(obj) {
        if (!insp.w) return
        Depth.updateWidget(insp.w.id, obj)
    }

    component ManiaSection: Slant {
        default property alias inner: secCol.data
        width: form.width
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

        Column {
            id: secCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 12
        }
    }

    component SecTitle: CutoutText {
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

    // Reusable Color Picker (wallpaper swatches FIRST + CUSTOM H/S/V ManiaSliders + #HEX box!)
    component ColorControl: Column {
        id: cc
        property string label: "COLOR"
        property string value: "#FFFFFF"
        property var extraSwatches: []
        property bool expanded: false
        property real hVal: 0.14
        property real sVal: 0.85
        property real vVal: 1.0
        signal picked(string hex)

        readonly property var allSwatches: {
            const seen = ({})
            const out = []
            const src = (extraSwatches || []).concat(Depth.palette || [])
            for (let i = 0; i < src.length; i++) {
                const hx = String(src[i] || "").toUpperCase()
                if (hx && !seen[hx]) { seen[hx] = true; out.push(hx) }
                if (out.length >= 7) break
            }
            return out
        }

        function syncFromHex(hx) {
            const rgb = Presets.hexToRgb(hx)
            const hsv = Presets.rgbToHsv(rgb.r, rgb.g, rgb.b)
            cc.hVal = hsv.h / 360.0
            cc.sVal = hsv.s
            cc.vVal = hsv.v
            cc.hexDraft = String(hx || "#FFFFFF").toUpperCase()
        }
        property string hexDraft: String(value || "#FFFFFF").toUpperCase()

        width: parent ? parent.width : 360
        spacing: 8

        Flow {
            width: parent.width
            spacing: 6

            Text {
                width: 72
                height: 24
                verticalAlignment: Text.AlignVCenter
                text: cc.label
                color: Theme.textSub
                font.family: Theme.monoFamily
                font.pixelSize: 10
            }

            Repeater {
                model: cc.allSwatches
                Rectangle {
                    required property string modelData
                    width: 24; height: 24
                    color: modelData
                    border.color: String(cc.value).toUpperCase() === modelData.toUpperCase() ? Theme.gold : Theme.white
                    border.width: String(cc.value).toUpperCase() === modelData.toUpperCase() ? 3 : 1
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            cc.picked(modelData)
                            cc.syncFromHex(modelData)
                        }
                    }
                }
            }

            ManiaButton {
                text: cc.expanded ? "CLOSE" : "CUSTOM"
                accent: cc.expanded
                quiet: !cc.expanded
                fontSize: 10; barHeight: 22; popRoom: 5; minWidth: 66; slant: 5; shadowSize: 1
                onClicked: {
                    if (!cc.expanded) cc.syncFromHex(cc.value)
                    cc.expanded = !cc.expanded
                }
            }
        }

        // Lazy-loaded custom HSV color picker (saves 15 ManiaSlider trees when closed!)
        Loader {
            active: cc.expanded
            width: parent.width
            sourceComponent: Component {
                Rectangle {
                    width: cc.width
                    height: customCol.implicitHeight + 20
                    color: Theme.surfaceDeep
                    border.color: Theme.gold
                    border.width: 1.5

                    Column {
                        id: customCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 10
                        spacing: 10

                        Row {
                            spacing: 8
                            Rectangle {
                                width: 44; height: 28
                                color: cc.value
                                border.color: Theme.white; border.width: 2
                            }
                            Rectangle {
                                width: 112; height: 28
                                color: Theme.ink
                                border.color: hexInput.activeFocus ? Theme.gold : Theme.blue
                                border.width: 1.5
                                TextInput {
                                    id: hexInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 8; anchors.rightMargin: 8
                                    verticalAlignment: Text.AlignVCenter
                                    color: Theme.gold
                                    font.family: Theme.uiMonoFamily
                                    font.pixelSize: 12
                                    text: cc.hexDraft
                                    onAccepted: {
                                        let t = text.trim().toUpperCase()
                                        if (!t.startsWith("#")) t = "#" + t
                                        if (/^#[0-9A-F]{6}$/.test(t)) {
                                            cc.picked(t)
                                            cc.syncFromHex(t)
                                        }
                                    }
                                }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "HEX + ENTER"
                                color: Theme.textSub
                                font.family: Theme.monoFamily
                                font.pixelSize: 10
                            }
                        }

                        ManiaSlider {
                            width: parent.width; wheelEnabled: false
                            text: "HUE"; accent: Theme.cyan; accentDeep: Theme.blue
                            value: cc.hVal; valueText: Math.round(cc.hVal * 360) + "°"
                            onMoved: (v) => { cc.hVal = v; const hx = Presets.hsvToHex(v * 360, cc.sVal, cc.vVal); cc.hexDraft = hx; cc.picked(hx) }
                        }
                        ManiaSlider {
                            width: parent.width; wheelEnabled: false
                            text: "SATURATION"; accent: Theme.gold; accentDeep: Theme.goldDeep
                            value: cc.sVal; valueText: Math.round(cc.sVal * 100) + "%"
                            onMoved: (v) => { cc.sVal = v; const hx = Presets.hsvToHex(cc.hVal * 360, v, cc.vVal); cc.hexDraft = hx; cc.picked(hx) }
                        }
                        ManiaSlider {
                            width: parent.width; wheelEnabled: false
                            text: "BRIGHTNESS"; accent: Theme.green; accentDeep: Theme.greenDeep
                            value: cc.vVal; valueText: Math.round(cc.vVal * 100) + "%"
                            onMoved: (v) => { cc.vVal = v; const hx = Presets.hsvToHex(cc.hVal * 360, cc.sVal, v); cc.hexDraft = hx; cc.picked(hx) }
                        }
                    }
                }
            }
        }
    }

    // Swallow clicks AND stray wheel events so scrolling inside never scales widgets!
    MouseArea {
        anchors.fill: parent
        onWheel: (w) => { w.accepted = true }
    }

    PanelFrame {
        anchors.fill: parent
        showRings: true
        animActive: insp.open
        padding: 14
        borderWidth: 4
        shadowSize: 8
        shadowColor: Theme.crimson

        Column {
            anchors.fill: parent
            spacing: 10

            // Draggable authentic Sonic Mania hexagonal header ribbon + Close X
            Item {
                width: parent.width
                height: 46

                MouseArea {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.rightMargin: 40
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    preventStealing: true
                    cursorShape: insp.headerDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: (m) => {
                        const pt = mapToItem(insp.parent, m.x, m.y)
                        insp.headerDragging = true
                        insp.hdStartMX = pt.x; insp.hdStartMY = pt.y
                        insp.hdStartX = insp.x; insp.hdStartY = insp.y
                    }
                    onPositionChanged: (m) => {
                        if (!insp.headerDragging) return
                        const pt = mapToItem(insp.parent, m.x, m.y)
                        insp.draggedTo(insp.hdStartX + (pt.x - insp.hdStartMX), insp.hdStartY + (pt.y - insp.hdStartMY))
                    }
                    onReleased: insp.headerDragging = false
                    onCanceled: insp.headerDragging = false
                }

                ManiaHeader {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 48
                    text: WidgetRegistry.knobTitleFor(insp.wType)
                    fontSize: 22
                    ribbonHeight: 34
                    pointSize: 18
                    sidePadding: 20
                    minRibbonWidth: 160
                    maxRibbonWidth: parent.width - 48
                }

                ManiaButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "X"
                    danger: true
                    fontSize: 12; barHeight: 26; popRoom: 6; minWidth: 34; slant: 6; shadowSize: 2
                    onClicked: Depth.closeInspector()
                }
            }

            // Clear active widget identity strip so you ALWAYS know what you're editing!
            Slant {
                width: parent.width
                height: 26
                slant: 6
                fill: Theme.surfaceDeep
                borderColor: insp.accentColor
                borderWidth: 1.5
                shadowVisible: false
                padLeft: 12; padRight: 12
                Row {
                    anchors.fill: parent
                    spacing: 8
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8; height: 8; radius: 4
                        color: insp.w ? (insp.w.color || Theme.white) : Theme.white
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: insp.w ? (insp.w.name.toUpperCase() + "   •   " + insp.wCat.toUpperCase()) : ""
                        color: insp.accentColor
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 10
                        font.bold: true
                        elide: Text.ElideRight
                        width: Math.max(80, parent.width - 20)
                        textFormat: Text.PlainText
                    }
                }
            }

            Item {
                width: parent.width
                height: parent.height - 92

                Flickable {
                    id: inspFlick
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: form.implicitHeight + 28
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: form
                        width: inspFlick.width - 14
                        spacing: 16

                    // -------- 1) SMART WALLPAPER ANALYSIS & 2x2 SUGGESTIONS --------
                    ManiaSection {
                        SecTitle { text: "SMART SUGGESTIONS" }
                        Text {
                            visible: Depth.analysisText.length > 0
                            width: parent.width
                            wrapMode: Text.Wrap
                            text: Depth.analysisText
                            color: Theme.cyan
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 10
                        }
                        Grid {
                            width: parent.width
                            columns: 2
                            columnSpacing: 8
                            rowSpacing: 8
                            Repeater {
                                model: { const _sv = Depth.suggestionsVersion; return Depth.suggestions }
                                Slant {
                                    id: sugBtn
                                    required property var modelData
                                    width: Math.floor((parent.width - 8) / 2)
                                    height: 46
                                    slant: 7
                                    fill: sgM.containsMouse ? Theme.blue : Theme.surfaceDark
                                    borderColor: sgM.containsMouse ? Theme.gold : sugBtn.modelData.color
                                    borderWidth: sgM.containsMouse ? 2.5 : 1.5
                                    shadowVisible: false
                                    padLeft: 10; padRight: 10
                                    Column {
                                        anchors.centerIn: parent
                                        width: parent.width
                                        spacing: 1
                                        Text {
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                            text: sugBtn.modelData.name
                                            color: Theme.gold
                                            font.family: Theme.displayFamily
                                            font.pixelSize: 11
                                        }
                                        Text {
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                            text: sugBtn.modelData.desc
                                            color: Theme.textSub
                                            font.family: Theme.uiMonoFamily
                                            font.pixelSize: 10
                                        }
                                    }
                                    MouseArea {
                                        id: sgM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Depth.applySuggestion(sugBtn.modelData)
                                    }
                                }
                            }
                        }
                        Flow {
                            width: parent.width
                            spacing: 8
                            ManiaButton {
                                text: "AUTO SPOT (" + (Depth.spots.length > 0 ? Depth.spots.length : 1) + ")"
                                iconKind: "ring"
                                accent: true
                                fontSize: 11; barHeight: 26; popRoom: 6; minWidth: 150; slant: 7; shadowSize: 2
                                onClicked: Depth.autoPlaceSelected()
                            }
                            ManiaButton {
                                text: "RE-ANALYZE"
                                quiet: true
                                fontSize: 10; barHeight: 26; popRoom: 6; minWidth: 110; slant: 7; shadowSize: 2
                                onClicked: Depth.extractPalette()
                            }
                        }
                    }

                    // -------- 2) NAME, SAVE, SAVE AS NEW & DELETE --------
                    ManiaSection {
                        SecTitle { text: "WIDGET PRESET" }
                        Rectangle {
                            width: parent.width
                            height: 32
                            color: Theme.surfaceDeep
                            border.color: nameInput.activeFocus ? Theme.gold : Theme.blue
                            border.width: 2
                            TextInput {
                                id: nameInput
                                anchors.fill: parent
                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                verticalAlignment: Text.AlignVCenter
                                color: Theme.gold
                                font.family: Theme.uiMonoFamily
                                font.pixelSize: 12
                                clip: true
                                text: insp.w ? insp.w.name : ""
                                onEditingFinished: insp.patch({ name: text.trim() || "Widget" })
                            }
                        }
                        Flow {
                            width: parent.width
                            spacing: 8
                            ManiaButton {
                                text: "SAVE"
                                accent: true; fontSize: 10; barHeight: 24; popRoom: 6; minWidth: 74; slant: 6; shadowSize: 2
                                onClicked: { insp.patch({ name: nameInput.text.trim() || "Widget" }); Depth.persist(); Notifs.notifySystem("DEPTH", "SAVED", nameInput.text || "Widget", 1) }
                            }
                            ManiaButton {
                                text: "SAVE AS NEW"
                                fontSize: 10; barHeight: 24; popRoom: 6; minWidth: 118; slant: 6; shadowSize: 2
                                onClicked: { if (insp.w) Depth.saveWidgetAsPreset(insp.w.id, nameInput.text.trim()) }
                            }
                            ManiaButton {
                                text: "DEL"
                                danger: true; fontSize: 10; barHeight: 24; popRoom: 6; minWidth: 58; slant: 6; shadowSize: 2
                                onClicked: { if (insp.w) Depth.removeWidget(insp.w.id) }
                            }
                        }
                    }

                    // -------- 3) COLORS (capability-driven!) --------
                    ManiaSection {
                        visible: insp.hasSec("colors")
                        SecTitle { text: insp.cap("hasAutoShade") ? "COLORS & AUTO 3D SHADE" : "COLORS" }
                        ColorControl {
                            label: insp.cap("hasAutoShade") ? "DIGITS" : "PRIMARY"
                            value: insp.w ? String(insp.w.color) : "#FFFFFF"
                            extraSwatches: ["#FFFFFF", "#F8E000"]
                            onPicked: (hx) => insp.patch({ color: hx })
                        }
                        ColorControl {
                            visible: insp.cap("hasSecondaryColor")
                            label: "ACCENT 2"
                            value: insp.w ? String(insp.w.secondaryColor || "#28D8FF") : "#28D8FF"
                            extraSwatches: ["#28D8FF", "#D81800"]
                            onPicked: (hx) => insp.patch({ secondaryColor: hx })
                        }
                        ColorControl {
                            visible: insp.cap("hasOutline")
                            label: "OUTLINE"
                            value: insp.w ? String(insp.w.outlineColor) : "#000000"
                            extraSwatches: ["#000000", "#FFFFFF"]
                            onPicked: (hx) => insp.patch({ outlineColor: hx })
                        }
                        Flow {
                            visible: insp.hasSec("clock")
                            width: parent.width
                            spacing: 8
                            MiniToggle {
                                text: "AUTO 3D"
                                checked: !!(insp.w && insp.w.autoShade)
                                onClicked: insp.patch({ autoShade: !(insp.w && insp.w.autoShade) })
                            }
                            MiniToggle {
                                text: "MORPH"
                                checked: !!(insp.w && insp.w.morphDigits)
                                onClicked: insp.patch({ morphDigits: !(insp.w && insp.w.morphDigits) })
                            }
                            MiniToggle {
                                text: "DATE"
                                checked: !!(insp.w && insp.w.showDate)
                                onClicked: insp.patch({ showDate: !(insp.w && insp.w.showDate) })
                            }
                        }
                        ManiaSlider {
                            visible: insp.cap("hasAutoShade") && !!(insp.w && insp.w.autoShade)
                            width: parent.width; wheelEnabled: false
                            text: "3D DEPTH"; accent: Theme.gold; accentDeep: Theme.goldDeep
                            value: insp.w ? ((Number(insp.w.shadeSteps) - 1) / 4) : 0.25
                            valueText: (insp.w ? Number(insp.w.shadeSteps) : 2) + "x"
                            onMoved: (v) => insp.patch({ shadeSteps: Math.max(1, Math.min(5, Math.round(1 + v * 4))) })
                        }
                        ManiaSlider {
                            visible: insp.cap("hasAutoShade") && !!(insp.w && insp.w.autoShade)
                            width: parent.width; wheelEnabled: false
                            text: "3D ANGLE X"; accent: Theme.cyan; accentDeep: Theme.cyanDeep
                            value: insp.w ? ((Number(insp.w.shadeX) + 8) / 16) : 0.625
                            valueText: (insp.w ? Math.round(Number(insp.w.shadeX)) : 2) + "px"
                            onMoved: (v) => insp.patch({ shadeX: Math.round(-8 + v * 16) })
                        }
                        ManiaSlider {
                            visible: insp.cap("hasAutoShade") && !!(insp.w && insp.w.autoShade)
                            width: parent.width; wheelEnabled: false
                            text: "3D ANGLE Y"; accent: Theme.cyan; accentDeep: Theme.cyanDeep
                            value: insp.w ? ((Number(insp.w.shadeY) + 8) / 16) : 0.687
                            valueText: (insp.w ? Math.round(Number(insp.w.shadeY)) : 3) + "px"
                            onMoved: (v) => insp.patch({ shadeY: Math.round(-8 + v * 16) })
                        }
                    }

                    // -------- 4) MUSIC PLAYER CONTROLS (lazy-loaded!) --------
                    Loader {
                        width: form.width
                        active: insp.cap("needsMedia")
                        visible: active
                        sourceComponent: InspectorMusicSection { insp: insp }
                    }

                    // -------- 5 & 5B) CAVA VISUALIZER + DSP + ENGINE (lazy-loaded!) --------
                    Loader {
                        width: form.width
                        active: insp.hasEq
                        visible: active
                        sourceComponent: InspectorCavaSection { insp: insp }
                    }

                    // -------- 5C) SCHEMA-DRIVEN PLUGIN WIDGET CONTROLS (lazy-loaded!) --------
                    Loader {
                        width: form.width
                        active: insp.hasCustomSchema && insp.pluginSchema.length > 0
                        visible: active
                        sourceComponent: InspectorSchemaSection {
                            insp: insp
                            title: String((insp.wMeta && insp.wMeta.label) || "PLUGIN OPTIONS").toUpperCase()
                            accentColor: insp.accentColor
                            schema: insp.pluginSchema
                        }
                    }

                    // -------- 6) FONT & TRANSFORM (capability-driven!) --------
                    ManiaSection {
                        SecTitle { text: insp.cap("hasFont") ? "FONT, SIZE & TRANSFORM" : "SIZE & TRANSFORM" }
                        Flow {
                            visible: insp.cap("hasFont")
                            width: parent.width
                            spacing: 6
                            Repeater {
                                model: [
                                    { id: "title", l: "EGGTV" },
                                    { id: "display", l: "MANIA" },
                                    { id: "logo", l: "LOGO" },
                                    { id: "zone", l: "ZONE" },
                                    { id: "mono", l: "MONO" }
                                ]
                                ManiaButton {
                                    required property var modelData
                                    text: modelData.l
                                    accent: !!(insp.w && insp.w.fontSlot === modelData.id)
                                    quiet: !(insp.w && insp.w.fontSlot === modelData.id)
                                    fontSize: 10; barHeight: 22; popRoom: 5; minWidth: 58; slant: 5; shadowSize: 1
                                    onClicked: insp.patch({ fontSlot: modelData.id })
                                }
                            }
                        }
                        Flow {
                            width: parent.width
                            spacing: 8
                            MiniToggle {
                                text: (!insp.w || insp.w.lockAspect !== false) ? "LOCK RATIO" : "FREE W/H"
                                iconKind: (!insp.w || insp.w.lockAspect !== false) ? "lock" : "unlock"
                                checked: !insp.w || insp.w.lockAspect !== false
                                minWidth: 126
                                onClicked: {
                                    if (!insp.w) return
                                    const nextLock = !(insp.w.lockAspect !== false)
                                    Depth.setWidgetLockAspect(insp.w.id, nextLock, 0)
                                }
                            }
                            ManiaButton {
                                text: "RESET SIZE"
                                quiet: true
                                fontSize: 10; barHeight: 24; popRoom: 5; minWidth: 96; slant: 6; shadowSize: 1
                                onClicked: insp.patch({ scale: 1.0, customWidth: 0, customHeight: 0 })
                            }
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.Wrap
                            text: "Drag any of the 8 borders/corners on the widget to resize with NO limit. Type exact px below:"
                            color: Theme.textSub
                            font.family: Theme.uiMonoFamily
                            font.pixelSize: 11
                        }
                        Row {
                            width: parent.width
                            spacing: 8
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "W:"; color: Theme.cyan; font.family: Theme.monoFamily; font.pixelSize: 10 }
                            Rectangle {
                                width: 92; height: 28; color: Theme.surfaceDeep
                                border.color: wBox.activeFocus ? Theme.gold : Theme.blue; border.width: 1.5
                                TextInput {
                                    id: wBox
                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                    verticalAlignment: Text.AlignVCenter; color: Theme.gold
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                    text: insp.w && Number(insp.w.customWidth) > 0 ? String(Math.round(Number(insp.w.customWidth))) : "AUTO"
                                    onAccepted: {
                                        const v = parseInt(text, 10)
                                        if (!isNaN(v) && v >= 24) insp.patch({ customWidth: v })
                                        else insp.patch({ customWidth: 0 })
                                    }
                                }
                            }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "H:"; color: Theme.cyan; font.family: Theme.monoFamily; font.pixelSize: 10 }
                            Rectangle {
                                width: 92; height: 28; color: Theme.surfaceDeep
                                border.color: hBox.activeFocus ? Theme.gold : Theme.blue; border.width: 1.5
                                TextInput {
                                    id: hBox
                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                    verticalAlignment: Text.AlignVCenter; color: Theme.gold
                                    font.family: Theme.uiMonoFamily; font.pixelSize: 11
                                    text: insp.w && Number(insp.w.customHeight) > 0 ? String(Math.round(Number(insp.w.customHeight))) : "AUTO"
                                    onAccepted: {
                                        const v = parseInt(text, 10)
                                        if (!isNaN(v) && v >= 24) insp.patch({ customHeight: v })
                                        else insp.patch({ customHeight: 0 })
                                    }
                                }
                            }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "px (Enter)"; color: Theme.textSub; font.family: Theme.monoFamily; font.pixelSize: 10 }
                        }
                        ManiaSlider {
                            width: parent.width; wheelEnabled: false
                            text: "OPACITY"; accent: Theme.cyan; accentDeep: Theme.cyanDeep
                            value: insp.w ? Number(insp.w.opacity) : 0.96
                            valueText: Math.round((insp.w ? Number(insp.w.opacity) : 0.96) * 100) + "%"
                            onMoved: (v) => insp.patch({ opacity: Math.max(0.15, Math.round(v * 100) / 100) })
                        }
                        ManiaSlider {
                            width: parent.width; wheelEnabled: false
                            text: "ROTATION"; accent: Theme.green; accentDeep: Theme.greenDeep
                            value: insp.w ? ((Number(insp.w.rotation || 0) + 45) / 90) : 0.5
                            valueText: Math.round(insp.w ? (Number(insp.w.rotation) || 0) : 0) + "°"
                            onMoved: (v) => insp.patch({ rotation: Math.round(-45 + v * 90) })
                        }
                        ManiaSlider {
                            visible: insp.hasSec("clock")
                            width: parent.width; wheelEnabled: false
                            text: "SPACING"; accent: Theme.cyan; accentDeep: Theme.blue
                            value: insp.w ? ((Number(insp.w.letterSpacing !== undefined ? insp.w.letterSpacing : 3) + 8) / 32) : 0.34
                            valueText: Math.round(insp.w && insp.w.letterSpacing !== undefined ? Number(insp.w.letterSpacing) : 3) + "px"
                            onMoved: (v) => insp.patch({ letterSpacing: Math.round(-8 + v * 32) })
                        }
                        ManiaSlider {
                            visible: insp.cap("hasOutline")
                            width: parent.width; wheelEnabled: false
                            text: "OUTLINE"; accent: Theme.gold; accentDeep: Theme.goldDeep
                            value: insp.w ? (Number(insp.w.outlineWidth) / 8.0) : 0.375
                            valueText: (insp.w ? Number(insp.w.outlineWidth) : 3).toFixed(1) + "px"
                            onMoved: (v) => insp.patch({ outlineWidth: Math.round(v * 80) / 10 })
                        }
                    }

                    // -------- 7) SMOOTH GAUSSIAN DROP SHADOW --------
                    ManiaSection {
                        visible: insp.hasSec("shadow") && insp.hasSec("clock")
                        SecTitle { text: "SMOOTH DROP SHADOW" }
                        MiniToggle {
                            text: "SHADOW"
                            checked: !!(insp.w && insp.w.shadowEnabled)
                            onClicked: insp.patch({ shadowEnabled: !(insp.w && insp.w.shadowEnabled) })
                        }
                        ColorControl {
                            visible: !!(insp.w && insp.w.shadowEnabled)
                            label: "SH COLOR"
                            value: insp.w ? String(insp.w.shadowColor) : "#000000"
                            extraSwatches: ["#000000", "#0028D8", "#C80800"]
                            onPicked: (hx) => insp.patch({ shadowColor: hx })
                        }
                        ManiaSlider {
                            visible: !!(insp.w && insp.w.shadowEnabled)
                            width: parent.width; wheelEnabled: false
                            text: "SH BLUR"; accent: Theme.red; accentDeep: Theme.crimson
                            value: insp.w ? (Number(insp.w.shadowBlur) / 24.0) : 0.42
                            valueText: Math.round(insp.w ? Number(insp.w.shadowBlur) : 10) + "px"
                            onMoved: (v) => insp.patch({ shadowBlur: Math.round(v * 24) })
                        }
                        ManiaSlider {
                            visible: !!(insp.w && insp.w.shadowEnabled)
                            width: parent.width; wheelEnabled: false
                            text: "OFFSET X"; accent: Theme.gold; accentDeep: Theme.goldDeep
                            value: insp.w ? ((Number(insp.w.shadowOffsetX) + 24) / 48.0) : 0.56
                            valueText: Math.round(insp.w ? Number(insp.w.shadowOffsetX) : 3) + "px"
                            onMoved: (v) => insp.patch({ shadowOffsetX: Math.round(-24 + v * 48) })
                        }
                        ManiaSlider {
                            visible: !!(insp.w && insp.w.shadowEnabled)
                            width: parent.width; wheelEnabled: false
                            text: "OFFSET Y"; accent: Theme.gold; accentDeep: Theme.goldDeep
                            value: insp.w ? ((Number(insp.w.shadowOffsetY) + 24) / 48.0) : 0.60
                            valueText: Math.round(insp.w ? Number(insp.w.shadowOffsetY) : 5) + "px"
                            onMoved: (v) => insp.patch({ shadowOffsetY: Math.round(-24 + v * 48) })
                        }
                    }

                    // -------- 8) BACKGROUND CARD (collapsible to reduce visual density!) --------
                    ManiaSection {
                        Item {
                            width: parent.width
                            height: 24
                            Row {
                                anchors.fill: parent
                                spacing: 8
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: insp.bgExpanded ? "[-]" : "[+]"
                                    color: Theme.gold
                                    font.family: Theme.monoFamily
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                                SecTitle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "BACKGROUND CARD"
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (insp.w && insp.w.bgEnabled) ? "(ON)" : "(OFF)"
                                    color: (insp.w && insp.w.bgEnabled) ? Theme.green : Theme.textSub
                                    font.family: Theme.monoFamily
                                    font.pixelSize: 10
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: insp.bgExpanded = !insp.bgExpanded
                            }
                        }
                        Column {
                            visible: insp.bgExpanded
                            width: parent.width
                            spacing: 12
                            MiniToggle {
                                text: "BG CARD"
                                checked: !!(insp.w && insp.w.bgEnabled)
                                onClicked: insp.patch({ bgEnabled: !(insp.w && insp.w.bgEnabled) })
                            }
                            ColorControl {
                                visible: !!(insp.w && insp.w.bgEnabled)
                                label: "BG COLOR"
                                value: insp.w ? String(insp.w.bgColor) : "#000000"
                                extraSwatches: ["#000000", "#0B1240", "#001A94"]
                                onPicked: (hx) => insp.patch({ bgColor: hx })
                            }
                            ManiaSlider {
                                visible: !!(insp.w && insp.w.bgEnabled)
                                width: parent.width; wheelEnabled: false
                                text: "BG OPACITY"; accent: Theme.green; accentDeep: Theme.greenDeep
                                value: insp.w ? Number(insp.w.bgOpacity) : 0.55
                                valueText: Math.round((insp.w ? Number(insp.w.bgOpacity) : 0.55) * 100) + "%"
                                onMoved: (v) => insp.patch({ bgOpacity: Math.max(0.05, Math.round(v * 100) / 100) })
                            }
                            ManiaSlider {
                                visible: !!(insp.w && insp.w.bgEnabled)
                                width: parent.width; wheelEnabled: false
                                text: "BG RADIUS"; accent: Theme.cyan; accentDeep: Theme.cyanDeep
                                value: insp.w ? (Number(insp.w.bgRadius) / 40.0) : 0.3
                                valueText: Math.round(insp.w ? Number(insp.w.bgRadius) : 12) + "px"
                                onMoved: (v) => insp.patch({ bgRadius: Math.round(v * 40) })
                            }
                            ManiaSlider {
                                visible: !!(insp.w && insp.w.bgEnabled)
                                width: parent.width; wheelEnabled: false
                                text: "BG GLOW/BLUR"; accent: Theme.red; accentDeep: Theme.crimson
                                value: insp.w ? (Number(insp.w.bgBlur) / 24.0) : 0.0
                                valueText: Math.round(insp.w ? Number(insp.w.bgBlur) : 0) + "px"
                                onMoved: (v) => insp.patch({ bgBlur: Math.round(v * 24) })
                            }
                            ManiaSlider {
                                visible: !!(insp.w && insp.w.bgEnabled)
                                width: parent.width; wheelEnabled: false
                                text: "BG PADDING"; accent: Theme.gold; accentDeep: Theme.goldDeep
                                value: insp.w ? ((Number(insp.w.bgPadding || 18) - 4) / 40.0) : 0.35
                                valueText: Math.round(insp.w ? (Number(insp.w.bgPadding) || 18) : 18) + "px"
                                onMoved: (v) => insp.patch({ bgPadding: Math.round(4 + v * 40) })
                            }
                            ManiaSlider {
                                visible: !!(insp.w && insp.w.bgEnabled)
                                width: parent.width; wheelEnabled: false
                                text: "BG SLANT"; accent: Theme.cyan; accentDeep: Theme.blue
                                value: insp.w ? (Number(insp.w.bgSlant || 0) / 24.0) : 0.0
                                valueText: Math.round(insp.w ? (Number(insp.w.bgSlant) || 0) : 0) + "px"
                                onMoved: (v) => insp.patch({ bgSlant: Math.round(v * 24) })
                            }
                        }
                    }
                }
            }

            ManiaScrollBar { flick: inspFlick }
            }
        }
    }
}
