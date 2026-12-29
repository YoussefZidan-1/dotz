import QtQuick
import QtQuick.Shapes
import qs.theme

// Iconic Sonic Mania hexagonal "MAIN MENU" header ribbon:
// Pure GPU Scene Graph (Shape + PathSvg — zero Canvas FBOs!).
// Royal blue (#0028D8) hexagon banner with signal red (#D81800) bottom-left
// angled trim, alternating red/green (#00A838) sawtooth center trim, green
// bottom-right trim, and huge 3D cutout yellow-to-orange lettering protruding
// above and below the banner edges.
Item {
    id: root

    property string text: "MAIN MENU"
    property int fontSize: 50
    property real ribbonHeight: 46
    property real pointSize: 36
    property real trimThickness: 7
    property real sidePadding: 48
    property int toothCount: 6

    property real minRibbonWidth: 260
    property real maxRibbonWidth: 0

    readonly property real naturalWidth: Math.max(minRibbonWidth, titleText.implicitWidth + sidePadding * 2 + pointSize * 1.3)
    readonly property real ribbonWidth: maxRibbonWidth > 0 ? Math.min(naturalWidth, maxRibbonWidth) : naturalWidth
    readonly property real maxTextWidth: Math.max(20, width - Math.min(pointSize, width * 0.16) * 2 - Math.min(sidePadding, width * 0.12) * 0.8)

    implicitWidth: ribbonWidth
    implicitHeight: Math.max(ribbonHeight + 22, titleText.implicitHeight)

    // Theme-reactive flat/inset title bar driven by Chrome Contract headerStyle
    Rectangle {
        visible: Theme.chromeHeaderStyle !== "ribbon"
        width: root.width
        height: root.ribbonHeight
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.surfaceDeep
        border.color: Theme.outline
        border.width: Theme.chromeIsBevel ? Theme.chromeFrameBorder : 0
        Rectangle { visible: Theme.chromeIsBevel; x: 2; y: 2; width: Math.max(0, parent.width - 4); height: 2; color: Theme.chromeInsetLight }
        Rectangle { visible: Theme.chromeIsBevel; x: 2; y: 2; width: 2; height: Math.max(0, parent.height - 4); color: Theme.chromeInsetLight }
        Rectangle { visible: Theme.chromeIsBevel; x: 2; y: Math.max(2, parent.height - 4); width: Math.max(0, parent.width - 4); height: 2; color: Theme.chromeInsetDark }
        Rectangle { visible: Theme.chromeIsBevel; x: Math.max(2, parent.width - 4); y: 2; width: 2; height: Math.max(0, parent.height - 4); color: Theme.chromeInsetDark }
    }

    Shape {
        id: ribbonShape
        visible: Theme.chromeHeaderStyle === "ribbon" && width > 40 && height > 10
        width: root.width
        height: root.ribbonHeight + root.trimThickness + 12
        anchors.verticalCenter: parent.verticalCenter

        readonly property real t: root.trimThickness
        readonly property real rh: root.ribbonHeight
        readonly property real p: Math.min(root.pointSize, width * 0.16)
        readonly property real topY: (height - rh) / 2
        readonly property real midY: topY + rh / 2
        readonly property real botY: topY + rh
        readonly property real innerW: width - p * 2
        readonly property real teethW: Math.min(innerW * 0.52, Math.max(120, root.toothCount * 30))
        readonly property real teethX0: (width - teethW) / 2
        readonly property real teethX1: teethX0 + teethW
        readonly property int nTeeth: Math.max(4, root.toothCount)
        readonly property real tw: teethW / nTeeth
        readonly property real toothDepth: t + 4

        readonly property string redPath: {
            if (width <= 40 || height <= 10) return ""
            const rx1 = p - 1 + Math.max(0, teethX0 - p + 2)
            let d = "M0 " + midY + "L" + p + " " + botY + "L" + p + " " + (botY + t) + "L-2 " + (midY + t * 0.65) + "Z"
            d += "M" + (p - 1) + " " + botY + "L" + rx1 + " " + botY + "L" + rx1 + " " + (botY + t) + "L" + (p - 1) + " " + (botY + t) + "Z"
            for (let i = 0; i < nTeeth; i += 2) {
                const x0 = teethX0 + i * tw
                d += "M" + x0 + " " + (botY - 1) + "L" + (x0 + tw) + " " + (botY - 1) + "L" + (x0 + tw / 2) + " " + (botY + toothDepth) + "Z"
            }
            return d
        }

        readonly property string greenPath: {
            if (width <= 40 || height <= 10) return ""
            const gx1 = teethX1 - 1 + Math.max(0, (width - p) - teethX1 + 2)
            let d = "M" + width + " " + midY + "L" + (width - p) + " " + botY + "L" + (width - p) + " " + (botY + t) + "L" + (width + 2) + " " + (midY + t * 0.65) + "Z"
            d += "M" + (teethX1 - 1) + " " + botY + "L" + gx1 + " " + botY + "L" + gx1 + " " + (botY + t) + "L" + (teethX1 - 1) + " " + (botY + t) + "Z"
            for (let i = 1; i < nTeeth; i += 2) {
                const x0 = teethX0 + i * tw
                d += "M" + x0 + " " + (botY - 1) + "L" + (x0 + tw) + " " + (botY - 1) + "L" + (x0 + tw / 2) + " " + (botY + toothDepth) + "Z"
            }
            return d
        }

        readonly property string bluePath: {
            if (width <= 40 || height <= 10) return ""
            return "M0 " + midY
                + "L" + p + " " + topY
                + "L" + (width - p) + " " + topY
                + "L" + width + " " + midY
                + "L" + (width - p) + " " + botY
                + "L" + p + " " + botY + "Z"
        }

        ShapePath {
            fillColor: Theme.red
            strokeWidth: 0
            PathSvg { path: ribbonShape.redPath }
        }
        ShapePath {
            fillColor: Theme.green
            strokeWidth: 0
            PathSvg { path: ribbonShape.greenPath }
        }
        ShapePath {
            fillColor: Theme.blue
            strokeWidth: 0
            PathSvg { path: ribbonShape.bluePath }
        }
    }

    // 3D cutout lettering that protrudes above & below the ribbon with a subtle arcade bob
    CutoutText {
        id: titleText
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -3
        scale: (implicitWidth > 0 && implicitWidth > root.maxTextWidth)
            ? Math.max(0.5, root.maxTextWidth / implicitWidth)
            : 1.0
        transformOrigin: Item.Center
        text: root.text
        uppercase: true
        color: Theme.gold
        bottomColor: Theme.goldDeep
        outlineColor: Theme.ink
        shadowColor: Theme.ink
        outlineWidth: 3.5
        shadowX: 3
        shadowY: 4.5
        shadowSteps: 3
        font.family: Theme.titleFamily
        font.pixelSize: root.fontSize
        font.weight: Theme.weightHeavy
        font.letterSpacing: 2.5

        transform: Translate {
            id: bobShift
            y: 0
        }

        SequentialAnimation {
            loops: Animation.Infinite
            running: root.visible && !Config.reducedMotion
            NumberAnimation { target: bobShift; property: "y"; to: -2.5; duration: 1500; easing.type: Easing.InOutSine }
            NumberAnimation { target: bobShift; property: "y"; to: 1.5; duration: 1500; easing.type: Easing.InOutSine }
        }
    }
}
