import QtQuick
import qs.theme
import qs.components
import qs.services
import "../../utils/depthPresets.js" as Presets
import "../../utils/widgetRegistry.js" as WidgetRegistry

// Unified Layer 2 Depth Widget renderer dispatching cleanly across:
//   - Clock widgets (7 styles)
//   - CAVA audio visualizers (6 styles — crisp unlimited direct canvas resize!)
//   - Music players (4 styles — smooth unlimited free WxH or locked-ratio resize!)
//   - Text label & Sticker/Image built-ins (`text_*`, `image_*`)
//   - Drop-in widget plugins registered via WidgetRegistry with an `entry` QML path!
// Supports window-style unlimited resizing via `customWidth` / `customHeight` for ALL plugins!
Item {
    id: item

    required property var widget
    property real uiScale: 1.0
    property bool previewMode: false

    readonly property string wType: widget ? (widget.type || "full") : "full"
    readonly property var wMeta: WidgetRegistry.metaFor(wType)
    readonly property string pluginEntry: (wMeta && wMeta.entry) ? String(wMeta.entry) : ""
    readonly property bool isPlugin: pluginEntry.length > 0
    readonly property bool isText: !isPlugin && wType.indexOf("text_") === 0
    readonly property bool isImage: !isPlugin && wType.indexOf("image_") === 0
    readonly property bool isCava: !isPlugin && !isText && !isImage && Presets.isCavaType(wType)
    readonly property bool isMusic: !isPlugin && !isText && !isImage && Presets.isMusicType(wType)
    readonly property bool isClock: !isPlugin && !isText && !isImage && !isCava && !isMusic
    readonly property bool hideStopped: isMusic && !previewMode && !Depth.editMode && !!(widget && widget.hideWhenStopped) && !Media.hasPlayer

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
            item.popScale = 1.0
            item.popOpacity = 1.0
        }
    }
    Behavior on popScale { SpringAnimation { spring: 5.8; damping: 0.34; mass: 0.8 } }
    Behavior on popOpacity { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

    readonly property real bgPad: widget && widget.bgEnabled ? (Number(widget.bgPadding) || 18) : 0
    readonly property real bgSlantVal: widget ? (Number(widget.bgSlant) || 0) : 0
    readonly property real bodyW: isPlugin ? Math.max(80, pluginLoader.implicitWidth)
        : (isText ? Math.max(40, textBody.implicitWidth)
        : (isImage ? Math.max(40, imageBody.width)
        : (isCava ? cavaBody.implicitWidth : (isMusic ? musicBody.implicitWidth : clockBox.implicitWidth))))
    readonly property real bodyH: isPlugin ? Math.max(40, pluginLoader.implicitHeight)
        : (isText ? Math.max(24, textBody.implicitHeight)
        : (isImage ? Math.max(40, imageBody.height)
        : (isCava ? cavaBody.implicitHeight : (isMusic ? musicBody.implicitHeight : clockBox.implicitHeight))))

    // Natural unscaled dimensions (exposed so DepthWallpaper border resize matches pixel-for-pixel!)
    readonly property real naturalWidth: bodyW + bgPad * 2 + bgSlantVal
    readonly property real naturalHeight: bodyH + (widget && widget.bgEnabled ? Math.max(12, bgPad * 1.2) : 0)

    // Free unlimited X/Y resize factors:
    //   - CAVA widgets resize their canvas directly (1:1 razor crisp at any size!)
    //   - When lockAspect is ON (default), use ONE uniform scale so proportional
    //     clock digits changing width (e.g. "11:11" -> "20:58") NEVER skew/stretch!
    readonly property real customW: (!previewMode && widget && Number(widget.customWidth) > 0) ? Number(widget.customWidth) : 0
    readonly property real customH: (!previewMode && widget && Number(widget.customHeight) > 0) ? Number(widget.customHeight) : 0
    readonly property real baseScale: previewMode ? 1.0 : (widget ? (Number(widget.scale) || 1.0) : 1.0)
    readonly property bool keepAspect: !widget || widget.lockAspect !== false
    readonly property real _fitScale: (customW > 0 && customH > 0 && naturalWidth > 0 && naturalHeight > 0)
        ? Math.min(customW / naturalWidth, customH / naturalHeight)
        : (customW > 0 && naturalWidth > 0 ? customW / naturalWidth : (customH > 0 && naturalHeight > 0 ? customH / naturalHeight : baseScale))
    readonly property real effScaleX: isCava ? (customW > 0 ? 1.0 : baseScale) : (customW <= 0 && customH <= 0 ? baseScale : (keepAspect ? _fitScale : (customW > 0 && naturalWidth > 0 ? customW / naturalWidth : baseScale)))
    readonly property real effScaleY: isCava ? (customH > 0 ? 1.0 : baseScale) : (customW <= 0 && customH <= 0 ? baseScale : (keepAspect ? _fitScale : (customH > 0 && naturalHeight > 0 ? customH / naturalHeight : baseScale)))

    implicitWidth: naturalWidth
    implicitHeight: naturalHeight
    width: naturalWidth
    height: naturalHeight
    visible: !hideStopped
    rotation: previewMode ? 0 : (widget ? (Number(widget.rotation) || 0) : 0)
    opacity: (previewMode ? 1.0 : (widget ? Number(widget.opacity) || 0.96 : 0.96)) * item.popOpacity

    transform: Scale {
        origin.x: item.width / 2
        origin.y: item.height / 2
        xScale: item.effScaleX * item.popScale
        yScale: item.effScaleY * item.popScale
    }

    // Optional soft outer blur/glow behind the widget background card
    Repeater {
        model: (widget && widget.bgEnabled && Number(widget.bgBlur) > 0) ? Math.min(4, Math.ceil(Number(widget.bgBlur) / 5)) : 0
        Rectangle {
            required property int index
            readonly property real pad: (index + 1) * Math.max(2, Number(widget.bgBlur) * 0.45)
            x: -pad; y: -pad
            width: parent.width + pad * 2
            height: parent.height + pad * 2
            radius: Math.max(0, Number(widget.bgRadius || 0) + pad * 0.5)
            color: Qt.alpha(item.cardColor, (Number(widget.bgOpacity) || 0.45) * 0.16)
        }
    }

    // Optional customizable background card (flat/rounded OR Mania slanted!)
    Rectangle {
        visible: !!(widget && widget.bgEnabled) && item.bgSlantVal <= 0
        anchors.fill: parent
        radius: widget ? (Number(widget.bgRadius) || 0) : 0
        color: Qt.alpha(item.cardColor, widget ? (Number(widget.bgOpacity) || 0.45) : 0.45)
        border.color: item.wType === "arcade" ? item.mainColor : Qt.alpha(Theme.white, 0.25)
        border.width: item.wType === "arcade" ? 3 : 1.5
    }
    Slant {
        visible: !!(widget && widget.bgEnabled) && item.bgSlantVal > 0
        anchors.fill: parent
        slant: item.bgSlantVal
        fill: Qt.alpha(item.cardColor, widget ? (Number(widget.bgOpacity) || 0.45) : 0.45)
        borderColor: item.mainColor
        borderWidth: 2
        shadowVisible: !previewMode
        shadowColor: Theme.ink
        shadowX: 5
        shadowY: 5
    }

    // ================= CLOCK BODY =================
    Column {
        id: clockBox
        visible: item.isClock
        anchors.centerIn: parent
        spacing: Math.round((item.wType === "stacked" ? -10 : 8) * item.uiScale)

        MorphingClockText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: (item.wType === "hour" || item.wType === "stacked") ? item.hourStr : Time.time
            fontFamily: item.fontFamily
            fontSize: Math.round(item.baseSize * item.uiScale)
            letterSpacing: Math.round((widget && widget.letterSpacing !== undefined ? Number(widget.letterSpacing) : (item.wType === "arcade" ? 6 : 3)) * item.uiScale)
            color: item.mainColor
            autoShade: !!(widget && widget.autoShade)
            bottomColor: item.shadeColor
            outlineColor: item.outColor
            outlineWidth: widget ? (Number(widget.outlineWidth) || 0) : 3
            shadeSteps: widget ? (Number(widget.shadeSteps) || 2) : 2
            shadeX: widget ? (Number(widget.shadeX) || 2) : 2
            shadeY: widget ? (Number(widget.shadeY) || 3) : 3
            shadowEnabled: !item.previewMode && !!(widget && widget.shadowEnabled)
            shadowColor: item.shColor
            shadowBlur: widget ? (Number(widget.shadowBlur) || 0) : 0
            shadowOffsetX: widget ? (Number(widget.shadowOffsetX) || 0) : 0
            shadowOffsetY: widget ? (Number(widget.shadowOffsetY) || 0) : 0
            hollow: item.wType === "outline"
            morphEnabled: !previewMode && !!(widget && widget.morphDigits)
        }

        MorphingClockText {
            visible: item.wType === "stacked"
            anchors.horizontalCenter: parent.horizontalCenter
            text: item.minStr
            fontFamily: item.fontFamily
            fontSize: Math.round(item.baseSize * item.uiScale)
            letterSpacing: Math.round(3 * item.uiScale)
            color: item.mainColor
            autoShade: !!(widget && widget.autoShade)
            bottomColor: item.shadeColor
            outlineColor: item.outColor
            outlineWidth: widget ? (Number(widget.outlineWidth) || 0) : 3
            shadowEnabled: !item.previewMode && !!(widget && widget.shadowEnabled)
            shadowColor: item.shColor
            shadowBlur: widget ? (Number(widget.shadowBlur) || 0) : 0
            shadowOffsetX: widget ? (Number(widget.shadowOffsetX) || 0) : 0
            shadowOffsetY: widget ? (Number(widget.shadowOffsetY) || 0) : 0
            hollow: false
            morphEnabled: !previewMode && !!(widget && widget.morphDigits)
        }

        Slant {
            visible: !!(widget && widget.showDate) && item.wType !== "stacked" && item.wType !== "hour" && item.wType !== "badge"
            anchors.horizontalCenter: parent.horizontalCenter
            width: dateTxt.implicitWidth + Math.round(34 * item.uiScale)
            height: Math.round(28 * item.uiScale)
            slant: item.wType === "arcade" ? 0 : 9
            fill: Qt.alpha(Theme.ink, 0.72)
            borderColor: item.mainColor
            borderWidth: 2
            shadowVisible: !previewMode
            shadowColor: Theme.crimson
            shadowX: 3
            shadowY: 3

            Text {
                id: dateTxt
                anchors.centerIn: parent
                text: item.dateStr
                font.family: Theme.displayFamily
                font.pixelSize: Math.round(14 * item.uiScale)
                font.letterSpacing: 1.4
                color: Theme.gold
                textFormat: Text.PlainText
            }
        }

        Text {
            visible: !!(widget && widget.showDate) && item.wType === "badge"
            anchors.horizontalCenter: parent.horizontalCenter
            text: item.dateStr
            font.family: Theme.uiMonoFamily
            font.pixelSize: Math.round(13 * item.uiScale)
            font.bold: true
            font.letterSpacing: 1.2
            color: item.mainColor
            opacity: 0.88
            textFormat: Text.PlainText
        }
    }

    // ================= CAVA VISUALIZER BODY =================
    DepthCavaWidget {
        id: cavaBody
        visible: item.isCava
        anchors.centerIn: parent
        widget: item.isCava ? item.widget : Presets.defaultWidget({ type: "cava_bars" })
        uiScale: item.uiScale
        previewMode: item.previewMode
    }

    // ================= MUSIC PLAYER BODY =================
    DepthMusicWidget {
        id: musicBody
        visible: item.isMusic
        anchors.centerIn: parent
        widget: item.isMusic ? item.widget : Presets.defaultWidget({ type: "music_card" })
        uiScale: item.uiScale
        previewMode: item.previewMode
    }

    // ================= BUILT-IN TEXT LABEL WIDGET =================
    Text {
        id: textBody
        visible: item.isText
        anchors.centerIn: parent
        text: (item.widget && item.widget.text) ? String(item.widget.text) : "dotz"
        textFormat: Text.PlainText
        color: item.mainColor
        font.family: item.fontFamily
        font.pixelSize: Math.round((item.widget && Number(item.widget.fontSize) > 0 ? Number(item.widget.fontSize) : 44) * item.uiScale)
        font.bold: true
    }

    // ================= BUILT-IN STICKER / IMAGE WIDGET =================
    Image {
        id: imageBody
        visible: item.isImage
        anchors.centerIn: parent
        width: Math.round((item.widget && Number(item.widget.imageSize) > 0 ? Number(item.widget.imageSize) : 160) * item.uiScale)
        height: width
        source: (item.isImage && item.widget && item.widget.imagePath) ? ("file://" + String(item.widget.imagePath)) : ""
        sourceSize.width: Math.max(1, width * 2)
        sourceSize.height: Math.max(1, height * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: false
    }

    // ================= DROP-IN THIRD-PARTY WIDGET PLUGIN =================
    Loader {
        id: pluginLoader
        active: item.isPlugin
        anchors.centerIn: parent
        source: item.isPlugin ? ("file://" + item.pluginEntry) : ""
        onLoaded: {
            if (!pluginLoader.item) return
            if (pluginLoader.item.hasOwnProperty("widget")) pluginLoader.item.widget = item.widget
            if (pluginLoader.item.hasOwnProperty("uiScale")) pluginLoader.item.uiScale = item.uiScale
            if (pluginLoader.item.hasOwnProperty("previewMode")) pluginLoader.item.previewMode = item.previewMode
        }
    }
}
