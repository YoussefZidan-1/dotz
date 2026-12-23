import QtQuick
import QtQuick.Shapes
import qs.theme

// Iconic Sonic Mania hexagonal "MAIN MENU" header ribbon — pure GPU Shape.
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

    Shape {
        id: ribbonShape
        width: root.width
        height: root.ribbonHeight + root.trimThickness + 12
        anchors.verticalCenter: parent.verticalCenter
        visible: width > 40 && height > 10

        readonly property real w: width
        readonly property real h: height
        readonly property real t: root.trimThickness
        readonly property real rh: root.ribbonHeight
        readonly property real p: Math.min(root.pointSize, w * 0.16)
        readonly property real topY: (h - rh) / 2
        readonly property real midY: topY + rh / 2
        readonly property real botY: topY + rh
        readonly property real innerW: w - p * 2
        readonly property real teethW: Math.min(innerW * 0.52, Math.max(120, root.toothCount * 30))
        readonly property real teethX0: (w - teethW) / 2
        readonly property real teethX1: teethX0 + teethW
        readonly property int n: Math.max(4, root.toothCount)
        readonly property real tw: teethW / n
        readonly property real toothDepth: t + 4

        readonly property string redTeethSvg: {
            if (w <= 40 || h <= 10) return ""
            let d = ""
            for (let i = 0; i < n; i += 2) {
                const x0 = teethX0 + i * tw
                const xm = x0 + tw * 0.5
                const x1 = x0 + tw
                d += "M " + x0.toFixed(1) + " " + (botY - 1).toFixed(1) +
                     " L " + x1.toFixed(1) + " " + (botY - 1).toFixed(1) +
                     " L " + xm.toFixed(1) + " " + (botY + toothDepth).toFixed(1) + " Z "
            }
            return d
        }

        readonly property string greenTeethSvg: {
            if (w <= 40 || h <= 10) return ""
            let d = ""
            for (let i = 1; i < n; i += 2) {
                const x0 = teethX0 + i * tw
                const xm = x0 + tw * 0.5
                const x1 = x0 + tw
                d += "M " + x0.toFixed(1) + " " + (botY - 1).toFixed(1) +
                     " L " + x1.toFixed(1) + " " + (botY - 1).toFixed(1) +
                     " L " + xm.toFixed(1) + " " + (botY + toothDepth).toFixed(1) + " Z "
            }
            return d
        }

        readonly property string blueCutoutsSvg: {
            if (w <= 40 || h <= 10) return ""
            let d = ""
            for (let i = 1; i < n; i++) {
                const xMid = teethX0 + i * tw
                d += "M " + (xMid - tw * 0.24).toFixed(1) + " " + botY.toFixed(1) +
                     " L " + (xMid + tw * 0.24).toFixed(1) + " " + botY.toFixed(1) +
                     " L " + xMid.toFixed(1) + " " + (botY - 4).toFixed(1) + " Z "
            }
            return d
        }

        // Bottom-left angled + horizontal red trim
        ShapePath {
            fillColor: Theme.red; strokeWidth: 0
            startX: 0; startY: ribbonShape.midY
            PathLine { x: ribbonShape.p; y: ribbonShape.botY }
            PathLine { x: ribbonShape.p; y: ribbonShape.botY + ribbonShape.t }
            PathLine { x: 0; y: ribbonShape.midY + ribbonShape.t * 0.65 }
            PathLine { x: 0; y: ribbonShape.midY }
        }
        ShapePath {
            fillColor: Theme.red; strokeWidth: 0
            readonly property real rw: Math.max(0, ribbonShape.teethX0 - ribbonShape.p + 2)
            startX: ribbonShape.p - 1; startY: ribbonShape.botY
            PathLine { x: ribbonShape.p - 1 + rw; y: ribbonShape.botY }
            PathLine { x: ribbonShape.p - 1 + rw; y: ribbonShape.botY + ribbonShape.t }
            PathLine { x: ribbonShape.p - 1; y: ribbonShape.botY + ribbonShape.t }
            PathLine { x: ribbonShape.p - 1; y: ribbonShape.botY }
        }

        // Bottom-right horizontal + angled green trim
        ShapePath {
            fillColor: Theme.green; strokeWidth: 0
            readonly property real gw: Math.max(0, (ribbonShape.w - ribbonShape.p) - ribbonShape.teethX1 + 2)
            startX: ribbonShape.teethX1 - 1; startY: ribbonShape.botY
            PathLine { x: ribbonShape.teethX1 - 1 + gw; y: ribbonShape.botY }
            PathLine { x: ribbonShape.teethX1 - 1 + gw; y: ribbonShape.botY + ribbonShape.t }
            PathLine { x: ribbonShape.teethX1 - 1; y: ribbonShape.botY + ribbonShape.t }
            PathLine { x: ribbonShape.teethX1 - 1; y: ribbonShape.botY }
        }
        ShapePath {
            fillColor: Theme.green; strokeWidth: 0
            startX: ribbonShape.w; startY: ribbonShape.midY
            PathLine { x: ribbonShape.w - ribbonShape.p; y: ribbonShape.botY }
            PathLine { x: ribbonShape.w - ribbonShape.p; y: ribbonShape.botY + ribbonShape.t }
            PathLine { x: ribbonShape.w; y: ribbonShape.midY + ribbonShape.t * 0.65 }
            PathLine { x: ribbonShape.w; y: ribbonShape.midY }
        }

        // Main royal blue hexagonal banner
        ShapePath {
            fillColor: Theme.blue; strokeWidth: 0
            startX: 0; startY: ribbonShape.midY
            PathLine { x: ribbonShape.p; y: ribbonShape.topY }
            PathLine { x: ribbonShape.w - ribbonShape.p; y: ribbonShape.topY }
            PathLine { x: ribbonShape.w; y: ribbonShape.midY }
            PathLine { x: ribbonShape.w - ribbonShape.p; y: ribbonShape.botY }
            PathLine { x: ribbonShape.p; y: ribbonShape.botY }
            PathLine { x: 0; y: ribbonShape.midY }
        }

        // Sawtooth red/green teeth + blue cutouts
        ShapePath {
            fillColor: Theme.red; strokeWidth: 0
            PathSvg { path: ribbonShape.redTeethSvg }
        }
        ShapePath {
            fillColor: Theme.green; strokeWidth: 0
            PathSvg { path: ribbonShape.greenTeethSvg }
        }
        ShapePath {
            fillColor: Theme.blue; strokeWidth: 0
            PathSvg { path: ribbonShape.blueCutoutsSvg }
        }
    }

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

        SequentialAnimation on anchors.verticalCenterOffset {
            loops: Animation.Infinite
            running: root.visible && !Config.reducedMotion
            NumberAnimation { to: -5.5; duration: 1500; easing.type: Easing.InOutSine }
            NumberAnimation { to: -1.5; duration: 1500; easing.type: Easing.InOutSine }
        }
    }
}
