import QtQuick
import QtQuick.Effects
import qs.theme
import "../../utils/depthPresets.js" as Presets

// Smooth digit-morphing clock text with optional Sonic Mania 3D internal shading
// (two-tone vertical gradient + hard 3D digit extrusion on the letters themselves,
// just like the Bar clock!) and TRUE hardware-accelerated Qt6 MultiEffect
// Gaussian drop shadow (eliminates stepped/pixelated ghost copies at any size!).
// Zero idle CPU: animations run ONLY when a character actually changes.
Item {
    id: root

    property string text: "12:00"
    property string fontFamily: Theme.titleFamily
    property real fontSize: 120
    property real letterSpacing: 2
    property color color: Theme.white
    property bool autoShade: true
    property color bottomColor: Presets.autoShadeHex(color)
    property color outlineColor: Theme.ink
    property real outlineWidth: 3.0
    property bool shadowEnabled: true
    property color shadowColor: Theme.ink
    property real shadowBlur: 6
    property real shadowOffsetX: 3
    property real shadowOffsetY: 5
    property int shadeSteps: 2
    property real shadeX: 2
    property real shadeY: 3
    property bool hollow: false
    property bool morphEnabled: true

    readonly property var chars: String(root.text || "").split("")
    readonly property real padShadow: root.shadowEnabled ? (Math.ceil(root.shadowBlur * 1.4) + Math.max(Math.abs(root.shadowOffsetX), Math.abs(root.shadowOffsetY))) : 0
    readonly property real padFace: Math.ceil(root.outlineWidth) + Math.max(Math.abs(root.shadeX), Math.abs(root.shadeY)) + 4
    readonly property bool animateDigits: root.morphEnabled && !Config.reducedMotion

    implicitWidth: charRow.implicitWidth + Math.ceil(root.outlineWidth * 2) + root.padShadow + 12
    implicitHeight: charRow.implicitHeight + Math.ceil(root.outlineWidth * 2) + root.padShadow + 12

    // Live face container: allocate MultiEffect GPU FBO ONLY when Gaussian shadowBlur > 0!
    // Hard shadows (shadowBlur <= 0) draw a zero-FBO offset duplicate directly.
    // Quantize textureSize to 16px steps so subtle digit width deltas don't reallocate the FBO!
    Item {
        id: faceLayer
        anchors.fill: parent
        layer.enabled: root.shadowEnabled && root.shadowBlur > 0
        layer.smooth: true
        layer.textureSize: Qt.size(
            Math.min(2048, Math.max(16, Math.ceil(width * 1.5 / 16) * 16)),
            Math.min(2048, Math.max(16, Math.ceil(height * 1.5 / 16) * 16))
        )
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: root.shadowColor
            shadowBlur: Math.max(0, Math.min(1.0, root.shadowBlur / 24.0))
            shadowHorizontalOffset: root.shadowOffsetX
            shadowVerticalOffset: root.shadowOffsetY
            shadowOpacity: 0.72
            autoPaddingEnabled: true
        }

        // Zero-FBO hard drop shadow when shadowBlur <= 0
        Text {
            visible: root.shadowEnabled && root.shadowBlur <= 0
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: root.shadowOffsetX
            anchors.verticalCenterOffset: root.shadowOffsetY
            text: root.text
            font.family: root.fontFamily
            font.pixelSize: Math.max(1, Math.round(root.fontSize))
            font.letterSpacing: root.letterSpacing
            color: root.shadowColor
            opacity: 0.85
            textFormat: Text.PlainText
        }

        Row {
            id: charRow
            anchors.centerIn: parent
            spacing: root.letterSpacing

            Repeater {
                model: root.chars.length
                Item {
                    id: slot
                    required property int index
                    readonly property string targetChar: root.chars[index] || ""
                    property string currentChar: targetChar
                    property string prevChar: ""
                    property real morph: 1.0
                    readonly property real travel: Math.max(10, root.fontSize * 0.42)
                    readonly property bool isMorphing: slot.prevChar.length > 0 && slot.morph < 0.999

                    width: Math.max(measureText.implicitWidth, 4)
                    height: Math.max(measureText.implicitHeight, root.fontSize * 1.02)

                    onTargetCharChanged: {
                        if (slot.currentChar === slot.targetChar) return
                        if (!root.animateDigits || !slot.visible) {
                            morphAnim.stop()
                            slot.currentChar = slot.targetChar
                            slot.prevChar = ""
                            slot.morph = 1.0
                            return
                        }
                        slot.prevChar = slot.currentChar
                        slot.currentChar = slot.targetChar
                        morphAnim.restart()
                    }

                    SequentialAnimation {
                        id: morphAnim
                        PropertyAction { target: slot; property: "morph"; value: 0.0 }
                        NumberAnimation {
                            target: slot
                            property: "morph"
                            to: 1.0
                            duration: 260
                            easing.type: Easing.OutCubic
                        }
                        ScriptAction { script: slot.prevChar = "" }
                    }

                    // Invisible metric measurer keeps digit width rock steady
                    Text {
                        id: measureText
                        visible: false
                        text: slot.targetChar
                        font.family: root.fontFamily
                        font.pixelSize: Math.max(1, Math.round(root.fontSize))
                        textFormat: Text.PlainText
                    }

                    // Vertical reel clip with generous horizontal/vertical extrusion padding
                    Item {
                        anchors.centerIn: parent
                        width: slot.width + root.padFace * 2 + 16
                        height: slot.height + root.padFace * 2 + 8
                        clip: slot.isMorphing

                        // Outgoing digit: IDENTICAL face/3D shading as incoming (zero flat-to-3D jump!)
                        Item {
                            visible: slot.isMorphing
                            anchors.centerIn: parent
                            width: measureText.implicitWidth + 16
                            height: measureText.implicitHeight + 16
                            opacity: Math.max(0, 1.0 - slot.morph * 1.45)
                            scale: 1.0 - slot.morph * 0.12
                            transform: Translate { y: -slot.morph * slot.travel }

                            CutoutText {
                                visible: root.autoShade && !root.hollow
                                anchors.centerIn: parent
                                text: slot.prevChar
                                color: root.color
                                bottomColor: root.bottomColor
                                outlineColor: root.outlineColor
                                shadowColor: root.outlineColor
                                outlineWidth: Math.max(1.2, root.outlineWidth)
                                shadowX: root.shadeX
                                shadowY: root.shadeY
                                shadowSteps: Math.max(1, Math.min(5, root.shadeSteps))
                                font.family: root.fontFamily
                                font.pixelSize: Math.max(1, Math.round(root.fontSize))
                            }

                            Text {
                                visible: !root.autoShade || root.hollow
                                anchors.centerIn: parent
                                text: slot.prevChar
                                font.family: root.fontFamily
                                font.pixelSize: Math.max(1, Math.round(root.fontSize))
                                color: root.hollow ? Qt.alpha(root.outlineColor, 0.06) : root.color
                                style: root.outlineWidth > 0 ? Text.Outline : Text.Normal
                                styleColor: root.outlineColor
                                textFormat: Text.PlainText
                            }
                        }

                        // Incoming digit: smooth vertical reel settle with identical extrusion alignment
                        Item {
                            anchors.centerIn: parent
                            width: measureText.implicitWidth + 16
                            height: measureText.implicitHeight + 16
                            opacity: slot.isMorphing ? Math.min(1.0, slot.morph * 1.2) : 1.0
                            scale: slot.isMorphing ? (0.90 + slot.morph * 0.10) : 1.0
                            transform: Translate { y: slot.isMorphing ? ((1.0 - slot.morph) * slot.travel) : 0 }

                            CutoutText {
                                visible: root.autoShade && !root.hollow
                                anchors.centerIn: parent
                                text: slot.currentChar
                                color: root.color
                                bottomColor: root.bottomColor
                                outlineColor: root.outlineColor
                                shadowColor: root.outlineColor
                                outlineWidth: Math.max(1.2, root.outlineWidth)
                                shadowX: root.shadeX
                                shadowY: root.shadeY
                                shadowSteps: Math.max(1, Math.min(5, root.shadeSteps))
                                font.family: root.fontFamily
                                font.pixelSize: Math.max(1, Math.round(root.fontSize))
                            }

                            Text {
                                visible: !root.autoShade || root.hollow
                                anchors.centerIn: parent
                                text: slot.currentChar
                                font.family: root.fontFamily
                                font.pixelSize: Math.max(1, Math.round(root.fontSize))
                                color: root.hollow ? Qt.alpha(root.outlineColor, 0.06) : root.color
                                style: root.outlineWidth > 0 ? Text.Outline : Text.Normal
                                styleColor: root.outlineColor
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }
            }
        }
    }
}
