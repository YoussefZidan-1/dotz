import QtQuick
import qs.theme
import qs.components
import qs.services
import "../../utils/depthPresets.js" as Presets
import "../../utils/widgetRegistry.js" as WidgetRegistry

// Unified Lazy Layer-2 Depth Widget host dispatched strictly via `WidgetRegistry.rendererFor(type)`:
//   - "builtin:clock" | "builtin:cava" | "builtin:music" | "builtin:text" | "builtin:image" | "plugin"
//
// Only the ACTIVE renderer component is instantiated (zero hidden Clock/CAVA/Music trees in RAM/QSG!),
// and plugin widgets receive live reactive updates whenever Inspector schema controls change!
Item {
    id: root

    required property var widget
    property real uiScale: 1.0
    property bool previewMode: false

    readonly property string wType: widget ? String(widget.type || "full") : "full"
    readonly property var wMeta: WidgetRegistry.metaFor(wType)
    readonly property string renderer: WidgetRegistry.rendererFor(wType)
    readonly property string pluginEntry: (wMeta && wMeta.entry) ? String(wMeta.entry) : ""
    readonly property bool isPlugin: renderer === "plugin" && pluginEntry.length > 0
    readonly property bool directResize: WidgetRegistry.hasCapability(wType, "directResize")
    readonly property bool hideStopped: WidgetRegistry.hasCapability(wType, "needsMedia")
        && !previewMode && !Depth.editMode && !!(widget && widget.hideWhenStopped) && !Media.hasPlayer

    readonly property string fontFamily: {
        const s = widget ? widget.fontSlot : "title"
        if (s === "display") return Theme.displayFamily
        if (s === "logo") return Theme.logoFamily
        if (s === "mono") return Theme.monoFamily
        if (s === "zone") return Theme.zoneFamily
        return Theme.titleFamily
    }
    readonly property color mainColor: widget && widget.color ? widget.color : Theme.white
    readonly property color shadeColor: Presets.autoShadeHex(mainColor)
    readonly property color outColor: widget && widget.outlineColor ? widget.outlineColor : Theme.ink
    readonly property color shColor: widget && widget.shadowColor ? widget.shadowColor : Theme.ink
    readonly property color cardColor: widget && widget.bgColor ? widget.bgColor : Theme.ink
    readonly property real baseSize: {
        if (wType === "hour") return 230
        if (wType === "stacked") return 118
        if (wType === "badge") return 78
        if (wType === "arcade") return 96
        return 148
    }
    readonly property string hourStr: Qt.formatTime(Time.now, Time.use24h ? "HH" : "hh")
    readonly property string minStr: Qt.formatTime(Time.now, "mm")
    readonly property string dateStr: Qt.formatDate(Time.now, "dddd  •  dd MMM").toUpperCase()

    // Juicy spring pop-in when loaded onto the desktop
    property real popScale: previewMode ? 1.0 : 0.72
    property real popOpacity: previewMode ? 1.0 : 0.0
    Component.onCompleted: {
        if (!previewMode) {
            root.popScale = 1.0
            root.popOpacity = 1.0
        }
    }
    Behavior on popScale { enabled: !Config.reducedMotion; SpringAnimation { spring: 5.8; damping: 0.34; mass: 0.8 } }
    Behavior on popOpacity { enabled: !Config.reducedMotion; NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

    readonly property real bgPad: widget && widget.bgEnabled ? (Number(widget.bgPadding) || 18) : 0
    readonly property real bgSlantVal: widget ? (Number(widget.bgSlant) || 0) : 0
    readonly property var _defSz: WidgetRegistry.defaultSizeFor(wType)
    readonly property real bodyW: bodyLoader.item ? Math.max(24, bodyLoader.item.implicitWidth || bodyLoader.item.width || root._defSz.width) : root._defSz.width
    readonly property real bodyH: bodyLoader.item ? Math.max(24, bodyLoader.item.implicitHeight || bodyLoader.item.height || root._defSz.height) : root._defSz.height

    readonly property real naturalWidth: bodyW + bgPad * 2 + bgSlantVal
    readonly property real naturalHeight: bodyH + (widget && widget.bgEnabled ? Math.max(12, bgPad * 1.2) : 0)

    readonly property real customW: (!previewMode && widget && Number(widget.customWidth) > 0) ? Number(widget.customWidth) : 0
    readonly property real customH: (!previewMode && widget && Number(widget.customHeight) > 0) ? Number(widget.customHeight) : 0
    readonly property real baseScale: previewMode ? 1.0 : (widget ? (Number(widget.scale) || 1.0) : 1.0)
    readonly property bool keepAspect: !widget || widget.lockAspect !== false
    readonly property real _fitScale: (customW > 0 && customH > 0 && naturalWidth > 0 && naturalHeight > 0)
        ? Math.min(customW / naturalWidth, customH / naturalHeight)
        : (customW > 0 && naturalWidth > 0 ? customW / naturalWidth : (customH > 0 && naturalHeight > 0 ? customH / naturalHeight : baseScale))
    readonly property real effScaleX: directResize ? (customW > 0 ? 1.0 : baseScale) : (customW <= 0 && customH <= 0 ? baseScale : (keepAspect ? _fitScale : (customW > 0 && naturalWidth > 0 ? customW / naturalWidth : baseScale)))
    readonly property real effScaleY: directResize ? (customH > 0 ? 1.0 : baseScale) : (customW <= 0 && customH <= 0 ? baseScale : (keepAspect ? _fitScale : (customH > 0 && naturalHeight > 0 ? customH / naturalHeight : baseScale)))

    implicitWidth: naturalWidth
    implicitHeight: naturalHeight
    width: naturalWidth
    height: naturalHeight
    visible: !hideStopped
    rotation: previewMode ? 0 : (widget ? (Number(widget.rotation) || 0) : 0)
    opacity: (previewMode ? 1.0 : (widget ? Number(widget.opacity) || 0.96 : 0.96)) * root.popOpacity

    function _syncPluginProps() {
        if (!root.isPlugin || !bodyLoader.item) return
        if (bodyLoader.item.hasOwnProperty("widget")) bodyLoader.item.widget = root.widget
        if (bodyLoader.item.hasOwnProperty("uiScale")) bodyLoader.item.uiScale = root.uiScale
        if (bodyLoader.item.hasOwnProperty("previewMode")) bodyLoader.item.previewMode = root.previewMode
    }
    onWidgetChanged: root._syncPluginProps()
    onUiScaleChanged: root._syncPluginProps()
    onPreviewModeChanged: root._syncPluginProps()

    transform: Scale {
        origin.x: root.width / 2
        origin.y: root.height / 2
        xScale: root.effScaleX * root.popScale
        yScale: root.effScaleY * root.popScale
    }

    // Optional soft outer blur/glow behind background card
    Repeater {
        model: (widget && widget.bgEnabled && Number(widget.bgBlur) > 0) ? Math.min(4, Math.ceil(Number(widget.bgBlur) / 5)) : 0
        Rectangle {
            required property int index
            readonly property real pad: (index + 1) * Math.max(2, Number(widget.bgBlur) * 0.45)
            x: -pad; y: -pad
            width: parent.width + pad * 2
            height: parent.height + pad * 2
            radius: Math.max(0, Number(widget.bgRadius || 0) + pad * 0.5)
            color: Qt.alpha(root.cardColor, (Number(widget.bgOpacity) || 0.45) * 0.16)
        }
    }

    // Optional customizable background card (flat/rounded OR slanted)
    Rectangle {
        visible: !!(widget && widget.bgEnabled) && root.bgSlantVal <= 0
        anchors.fill: parent
        radius: widget ? (Number(widget.bgRadius) || 0) : 0
        color: Qt.alpha(root.cardColor, widget ? (Number(widget.bgOpacity) || 0.45) : 0.45)
        border.color: root.wType === "arcade" ? root.mainColor : Qt.alpha(Theme.white, 0.25)
        border.width: root.wType === "arcade" ? 3 : 1.5
    }
    Slant {
        visible: !!(widget && widget.bgEnabled) && root.bgSlantVal > 0
        anchors.fill: parent
        slant: root.bgSlantVal
        fill: Qt.alpha(root.cardColor, widget ? (Number(widget.bgOpacity) || 0.45) : 0.45)
        borderColor: root.mainColor
        borderWidth: 2
        shadowVisible: !previewMode
        shadowColor: Theme.ink
        shadowX: 5
        shadowY: 5
    }

    // SINGLE lazy Loader dispatching strictly on WidgetRegistry.rendererFor(type)!
    Loader {
        id: bodyLoader
        anchors.centerIn: parent
        source: root.isPlugin ? ("file://" + root.pluginEntry) : ""
        sourceComponent: {
            if (root.isPlugin) return null
            if (root.renderer === "builtin:cava") return cavaComp
            if (root.renderer === "builtin:music") return musicComp
            if (root.renderer === "builtin:text") return textComp
            if (root.renderer === "builtin:image") return imageComp
            return clockComp
        }
        onLoaded: root._syncPluginProps()
    }

    Component {
        id: clockComp
        Column {
            spacing: Math.round((root.wType === "stacked" ? -10 : 8) * root.uiScale)

            MorphingClockText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: (root.wType === "hour" || root.wType === "stacked") ? root.hourStr : Time.time
                fontFamily: root.fontFamily
                fontSize: Math.round(root.baseSize * root.uiScale)
                letterSpacing: Math.round((root.widget && root.widget.letterSpacing !== undefined ? Number(root.widget.letterSpacing) : (root.wType === "arcade" ? 6 : 3)) * root.uiScale)
                color: root.mainColor
                autoShade: !!(root.widget && root.widget.autoShade)
                bottomColor: root.shadeColor
                outlineColor: root.outColor
                outlineWidth: root.widget ? (Number(root.widget.outlineWidth) || 0) : 3
                shadeSteps: root.widget ? (Number(root.widget.shadeSteps) || 2) : 2
                shadeX: root.widget ? (Number(root.widget.shadeX) || 2) : 2
                shadeY: root.widget ? (Number(root.widget.shadeY) || 3) : 3
                shadowEnabled: !root.previewMode && !!(root.widget && root.widget.shadowEnabled)
                shadowColor: root.shColor
                shadowBlur: root.widget ? (Number(root.widget.shadowBlur) || 0) : 0
                shadowOffsetX: root.widget ? (Number(root.widget.shadowOffsetX) || 0) : 0
                shadowOffsetY: root.widget ? (Number(root.widget.shadowOffsetY) || 0) : 0
                hollow: root.wType === "outline"
                morphEnabled: !root.previewMode && !!(root.widget && root.widget.morphDigits)
            }

            MorphingClockText {
                visible: root.wType === "stacked"
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.minStr
                fontFamily: root.fontFamily
                fontSize: Math.round(root.baseSize * root.uiScale)
                letterSpacing: Math.round(3 * root.uiScale)
                color: root.mainColor
                autoShade: !!(root.widget && root.widget.autoShade)
                bottomColor: root.shadeColor
                outlineColor: root.outColor
                outlineWidth: root.widget ? (Number(root.widget.outlineWidth) || 0) : 3
                shadowEnabled: !root.previewMode && !!(root.widget && root.widget.shadowEnabled)
                shadowColor: root.shColor
                shadowBlur: root.widget ? (Number(root.widget.shadowBlur) || 0) : 0
                shadowOffsetX: root.widget ? (Number(root.widget.shadowOffsetX) || 0) : 0
                shadowOffsetY: root.widget ? (Number(root.widget.shadowOffsetY) || 0) : 0
                hollow: false
                morphEnabled: !root.previewMode && !!(root.widget && root.widget.morphDigits)
            }

            Slant {
                visible: !!(root.widget && root.widget.showDate) && root.wType !== "stacked" && root.wType !== "hour" && root.wType !== "badge"
                anchors.horizontalCenter: parent.horizontalCenter
                width: dateTxt.implicitWidth + Math.round(34 * root.uiScale)
                height: Math.round(28 * root.uiScale)
                slant: root.wType === "arcade" ? 0 : 9
                fill: Qt.alpha(Theme.ink, 0.72)
                borderColor: root.mainColor
                borderWidth: 2
                shadowVisible: !root.previewMode
                shadowColor: Theme.crimson
                shadowX: 3
                shadowY: 3

                Text {
                    id: dateTxt
                    anchors.centerIn: parent
                    text: root.dateStr
                    font.family: Theme.displayFamily
                    font.pixelSize: Math.max(1, Math.round(14 * root.uiScale))
                    font.letterSpacing: 1.4
                    color: Theme.gold
                    textFormat: Text.PlainText
                }
            }

            Text {
                visible: !!(root.widget && root.widget.showDate) && root.wType === "badge"
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.dateStr
                font.family: Theme.uiMonoFamily
                font.pixelSize: Math.max(1, Math.round(13 * root.uiScale))
                font.bold: true
                font.letterSpacing: 1.2
                color: root.mainColor
                opacity: 0.88
                textFormat: Text.PlainText
            }
        }
    }

    Component {
        id: cavaComp
        DepthCavaWidget {
            widget: root.widget
            uiScale: root.uiScale
            previewMode: root.previewMode
        }
    }

    Component {
        id: musicComp
        DepthMusicWidget {
            widget: root.widget
            uiScale: root.uiScale
            previewMode: root.previewMode
        }
    }

    Component {
        id: textComp
        Text {
            text: (root.widget && root.widget.text) ? String(root.widget.text) : "dotz"
            textFormat: Text.PlainText
            color: root.mainColor
            font.family: root.fontFamily
            font.pixelSize: Math.max(1, Math.round((root.widget && Number(root.widget.fontSize) > 0 ? Number(root.widget.fontSize) : 44) * root.uiScale))
            font.bold: true
        }
    }

    Component {
        id: imageComp
        Image {
            width: Math.round((root.widget && Number(root.widget.imageSize) > 0 ? Number(root.widget.imageSize) : 160) * root.uiScale)
            height: width
            source: (root.widget && root.widget.imagePath)
                ? ("file://" + String(root.widget.imagePath).split("/").map(seg => encodeURIComponent(seg)).join("/"))
                : ""
            sourceSize.width: Math.max(1, width * 2)
            sourceSize.height: Math.max(1, height * 2)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: false
        }
    }
}
