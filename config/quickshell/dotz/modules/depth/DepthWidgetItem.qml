import QtQuick
import qs.theme
import qs.components
import qs.services
import "../../utils/depthPresets.js" as Presets

// Unified Layer 2 Depth Widget renderer — RAM-OPTIMIZED with strict Loader isolation:
//   - Only the ACTIVE widget type's body (Clock OR CAVA OR Music) is ever allocated!
//     (Previously every Clock silently mounted hidden CAVA + Music Canvases.)
//   - Tiny previewMode cards skip GPU MultiEffect FBO shadow textures!
Item {
    id: item

    required property var widget
    property real uiScale: 1.0
    property bool previewMode: false

    readonly property string wType: widget ? (widget.type || "full") : "full"
    readonly property bool isCava: Presets.isCavaType(wType)
    readonly property bool isMusic: Presets.isMusicType(wType)
    readonly property bool isClock: !isCava && !isMusic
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
    readonly property real bodyW: isCava ? (cavaLoader.item ? cavaLoader.item.implicitWidth : 240)
        : (isMusic ? (musicLoader.item ? musicLoader.item.implicitWidth : 240)
            : (clockLoader.item ? clockLoader.item.implicitWidth : 200))
    readonly property real bodyH: isCava ? (cavaLoader.item ? cavaLoader.item.implicitHeight : 100)
        : (isMusic ? (musicLoader.item ? musicLoader.item.implicitHeight : 90)
            : (clockLoader.item ? clockLoader.item.implicitHeight : 100))

    readonly property real naturalWidth: bodyW + bgPad * 2 + bgSlantVal
    readonly property real naturalHeight: bodyH + (widget && widget.bgEnabled ? Math.max(12, bgPad * 1.2) : 0)

    readonly property real customW: (!previewMode && widget && Number(widget.customWidth) > 0) ? Number(widget.customWidth) : 0
    readonly property real customH: (!previewMode && widget && Number(widget.customHeight) > 0) ? Number(widget.customHeight) : 0
    readonly property real baseScale: previewMode ? 1.0 : (widget ? (Number(widget.scale) || 1.0) : 1.0)
    readonly property real effScaleX: (isCava || customW <= 0 || naturalWidth <= 0) ? (isCava && customW > 0 ? 1.0 : baseScale) : (customW / naturalWidth)
    readonly property real effScaleY: (isCava || customH <= 0 || naturalHeight <= 0) ? (isCava && customH > 0 ? 1.0 : baseScale) : (customH / naturalHeight)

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

    // ================= LAZY CLOCK BODY =================
    Loader {
        id: clockLoader
        active: item.isClock
        anchors.centerIn: parent
        sourceComponent: Component {
            Column {
                spacing: Math.round((item.wType === "stacked" ? -10 : 8) * item.uiScale)

                MorphingClockText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: (item.wType === "hour" || item.wType === "stacked") ? item.hourStr : Time.time
                    fontFamily: item.fontFamily
                    fontSize: Math.round(item.baseSize * item.uiScale)
                    letterSpacing: Math.round((item.widget && item.widget.letterSpacing !== undefined ? Number(item.widget.letterSpacing) : (item.wType === "arcade" ? 6 : 3)) * item.uiScale)
                    color: item.mainColor
                    autoShade: !!(item.widget && item.widget.autoShade)
                    bottomColor: item.shadeColor
                    outlineColor: item.outColor
                    outlineWidth: item.widget ? (Number(item.widget.outlineWidth) || 0) : 3
                    shadeSteps: item.widget ? (Number(item.widget.shadeSteps) || 2) : 2
                    shadeX: item.widget ? (Number(item.widget.shadeX) || 2) : 2
                    shadeY: item.widget ? (Number(item.widget.shadeY) || 3) : 3
                    // Skip expensive GPU MultiEffect FBOs inside tiny Widget Explorer previews!
                    shadowEnabled: !item.previewMode && !!(item.widget && item.widget.shadowEnabled)
                    shadowColor: item.shColor
                    shadowBlur: item.widget ? (Number(item.widget.shadowBlur) || 0) : 0
                    shadowOffsetX: item.widget ? (Number(item.widget.shadowOffsetX) || 0) : 0
                    shadowOffsetY: item.widget ? (Number(item.widget.shadowOffsetY) || 0) : 0
                    hollow: item.wType === "outline"
                    morphEnabled: !item.previewMode && !!(item.widget && item.widget.morphDigits)
                }

                MorphingClockText {
                    visible: item.wType === "stacked"
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: item.minStr
                    fontFamily: item.fontFamily
                    fontSize: Math.round(item.baseSize * item.uiScale)
                    letterSpacing: Math.round(3 * item.uiScale)
                    color: item.mainColor
                    autoShade: !!(item.widget && item.widget.autoShade)
                    bottomColor: item.shadeColor
                    outlineColor: item.outColor
                    outlineWidth: item.widget ? (Number(item.widget.outlineWidth) || 0) : 3
                    shadowEnabled: !item.previewMode && !!(item.widget && item.widget.shadowEnabled)
                    shadowColor: item.shColor
                    shadowBlur: item.widget ? (Number(item.widget.shadowBlur) || 0) : 0
                    shadowOffsetX: item.widget ? (Number(item.widget.shadowOffsetX) || 0) : 0
                    shadowOffsetY: item.widget ? (Number(item.widget.shadowOffsetY) || 0) : 0
                    hollow: false
                    morphEnabled: !item.previewMode && !!(item.widget && item.widget.morphDigits)
                }

                Slant {
                    visible: !!(item.widget && item.widget.showDate) && item.wType !== "stacked" && item.wType !== "hour" && item.wType !== "badge"
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: dateTxt.implicitWidth + Math.round(34 * item.uiScale)
                    height: Math.round(28 * item.uiScale)
                    slant: item.wType === "arcade" ? 0 : 9
                    fill: Qt.alpha(Theme.ink, 0.72)
                    borderColor: item.mainColor
                    borderWidth: 2
                    shadowVisible: !item.previewMode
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
                    visible: !!(item.widget && item.widget.showDate) && item.wType === "badge"
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: item.dateStr
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: Math.round(13 * item.uiScale)
                    font.bold: true
                    font.letterSpacing: 1.2
                    color: item.mainColor
                    opacity: 0.88
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // ================= LAZY CAVA VISUALIZER BODY =================
    Loader {
        id: cavaLoader
        active: item.isCava
        anchors.centerIn: parent
        sourceComponent: Component {
            DepthCavaWidget {
                widget: item.widget
                uiScale: item.uiScale
                previewMode: item.previewMode
            }
        }
    }

    // ================= LAZY MUSIC PLAYER BODY =================
    Loader {
        id: musicLoader
        active: item.isMusic
        anchors.centerIn: parent
        sourceComponent: Component {
            DepthMusicWidget {
                widget: item.widget
                uiScale: item.uiScale
                previewMode: item.previewMode
            }
        }
    }
}
