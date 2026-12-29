import QtQuick
import qs.theme

// Sonic Mania 3D cutout text: thick black pixel outline, hard stepped 3D
// shadow extrusion, and optional two-tone yellow-to-orange fill.
// Pure native QML Text layers for exact font metrics, Bold/Italic support,
// and razor-sharp rendering on every DPI.
Item {
    id: root

    property string text: ""
    property alias font: face.font
    property color color: Theme.white
    property color bottomColor: "transparent"   // optional lower-half tint (e.g. #D86800 on headers)
    property color outlineColor: Theme.ink
    property color shadowColor: Theme.ink
    property real outlineWidth: 2.5
    property real shadowX: 2
    property real shadowY: 3
    property int shadowSteps: 2
    property bool uppercase: false
    property int elide: Text.ElideNone
    property int horizontalAlignment: Text.AlignLeft
    property int verticalAlignment: Text.AlignVCenter

    readonly property string displayText: uppercase ? text.toUpperCase() : text
    readonly property bool elided: elide !== Text.ElideNone
    readonly property bool hasBottomTint: bottomColor.a > 0
    readonly property real pad: Math.ceil(outlineWidth)
    readonly property real extraX: Math.max(0, shadowX)
    readonly property real extraY: Math.max(0, shadowY)

    implicitWidth: face.implicitWidth + pad * 2 + extraX
    implicitHeight: face.implicitHeight + pad * 2 + extraY

    readonly property real boxW: elided ? Math.max(0, width - pad * 2 - extraX) : face.implicitWidth
    readonly property real boxH: face.implicitHeight

    // 1) Outer outline around the deepest shadow step (when cutout text chrome is active)
    Repeater {
        model: (Theme.chromeUseCutoutText && root.outlineWidth >= 3.0 && root.shadowSteps > 1 && (root.shadowX !== 0 || root.shadowY !== 0)) ? 4 : 0
        Text {
            required property int index
            readonly property real angle: index * Math.PI / 2 + Math.PI / 4
            x: root.pad + root.shadowX + Math.round(Math.cos(angle) * root.outlineWidth)
            y: root.pad + root.shadowY + Math.round(Math.sin(angle) * root.outlineWidth)
            width: root.boxW
            height: root.boxH
            text: root.displayText
            font: face.font
            color: root.outlineColor
            elide: root.elide
            horizontalAlignment: root.horizontalAlignment
            verticalAlignment: root.verticalAlignment
            textFormat: Text.PlainText
        }
    }

    // 2) Stepped hard 3D shadow extrusion (capped to 1 step on small labels < 22px)
    Repeater {
        id: shadowRep
        readonly property int nSteps: (Theme.chromeUseCutoutText && (root.shadowX !== 0 || root.shadowY !== 0))
            ? (face.font.pixelSize < 22 ? 1 : Math.max(1, root.shadowSteps))
            : 0
        model: nSteps
        Text {
            required property int index
            readonly property real t: (index + 1) / Math.max(1, shadowRep.nSteps)
            x: root.pad + root.shadowX * t
            y: root.pad + root.shadowY * t
            width: root.boxW
            height: root.boxH
            text: root.displayText
            font: face.font
            color: root.shadowColor
            elide: root.elide
            horizontalAlignment: root.horizontalAlignment
            verticalAlignment: root.verticalAlignment
            textFormat: Text.PlainText
        }
    }

    // 3) Crisp pixel-snapped black outline around front face
    //    (8 offsets only on big headers >= 28px & >= 2.8px; 4 orthogonal offsets on buttons/labels;
    //     1-node native Text.Outline on tiny labels < 2.0px — looks identical, ~55% fewer nodes!)
    Repeater {
        id: faceOutline
        readonly property int nOffsets: Theme.chromeUseCutoutText
            ? ((root.outlineWidth >= 2.8 && face.font.pixelSize >= 28) ? 8 : (root.outlineWidth >= 2.0 ? 4 : 0))
            : 0
        model: nOffsets
        Text {
            required property int index
            readonly property real angle: index * (Math.PI * 2 / Math.max(1, faceOutline.nOffsets))
            x: root.pad + Math.round(Math.cos(angle) * root.outlineWidth)
            y: root.pad + Math.round(Math.sin(angle) * root.outlineWidth)
            width: root.boxW
            height: root.boxH
            text: root.displayText
            font: face.font
            color: root.outlineColor
            elide: root.elide
            horizontalAlignment: root.horizontalAlignment
            verticalAlignment: root.verticalAlignment
            textFormat: Text.PlainText
        }
    }

    // 4) Main solid front face
    Text {
        id: face
        x: root.pad
        y: root.pad
        width: root.boxW
        height: root.boxH
        text: root.displayText
        color: root.color
        style: !Theme.chromeUseCutoutText ? Text.Raised : ((root.outlineWidth > 0 && root.outlineWidth < 2.0) ? Text.Outline : Text.Normal)
        styleColor: !Theme.chromeUseCutoutText ? Theme.chromeTextShadow : root.outlineColor
        elide: root.elide
        horizontalAlignment: root.horizontalAlignment
        verticalAlignment: root.verticalAlignment
        textFormat: Text.PlainText
    }

    // 5) Optional lower-half orange/warm band (lazy-loaded so untinted labels skip clip + duplicate Text)
    Loader {
        active: root.hasBottomTint && Theme.chromeUseCutoutText
        x: root.pad
        y: root.pad + root.boxH * 0.56
        width: root.boxW
        height: root.boxH * 0.44
        sourceComponent: Item {
            anchors.fill: parent
            clip: true

            Text {
                y: -root.boxH * 0.56
                width: root.boxW
                height: root.boxH
                text: root.displayText
                font: face.font
                color: root.bottomColor
                elide: root.elide
                horizontalAlignment: root.horizontalAlignment
                verticalAlignment: root.verticalAlignment
                textFormat: Text.PlainText
            }
        }
    }
}
