import QtQuick
import qs.theme

// Iconic Sonic Mania hexagonal "MAIN MENU" header ribbon:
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

    onWidthChanged: ribbonCanvas.requestPaint()
    onHeightChanged: ribbonCanvas.requestPaint()
    onRibbonHeightChanged: ribbonCanvas.requestPaint()
    onPointSizeChanged: ribbonCanvas.requestPaint()
    onTrimThicknessChanged: ribbonCanvas.requestPaint()
    onToothCountChanged: ribbonCanvas.requestPaint()
    onMaxRibbonWidthChanged: ribbonCanvas.requestPaint()

    Connections {
        target: Theme
        function onTransitionTokenChanged() { ribbonCanvas.requestPaint() }
    }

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

    Canvas {
        id: ribbonCanvas
        visible: Theme.chromeHeaderStyle === "ribbon"
        width: root.width
        height: root.ribbonHeight + root.trimThickness + 12
        anchors.verticalCenter: parent.verticalCenter

        onPaint: {
            const ctx = getContext("2d")
            const w = width
            const h = height
            ctx.reset()
            if (w <= 40 || h <= 10) return

            const t = root.trimThickness
            const rh = root.ribbonHeight
            const p = Math.min(root.pointSize, w * 0.16)
            const topY = (h - rh) / 2
            const midY = topY + rh / 2
            const botY = topY + rh

            // Helper: draw bottom-left red trim (#D81800)
            ctx.fillStyle = Theme.red
            ctx.beginPath()
            ctx.moveTo(0, midY)
            ctx.lineTo(p, botY)
            ctx.lineTo(p, botY + t)
            ctx.lineTo(-2, midY + t * 0.65)
            ctx.closePath()
            ctx.fill()

            // Horizontal bottom-left red segment up to sawtooth center
            const innerW = w - p * 2
            const teethW = Math.min(innerW * 0.52, Math.max(120, root.toothCount * 30))
            const teethX0 = (w - teethW) / 2
            const teethX1 = teethX0 + teethW

            ctx.fillStyle = Theme.red
            ctx.fillRect(p - 1, botY, Math.max(0, teethX0 - p + 2), t)

            // Horizontal bottom-right green segment (#00A838)
            ctx.fillStyle = Theme.green
            ctx.fillRect(teethX1 - 1, botY, Math.max(0, (w - p) - teethX1 + 2), t)

            // Bottom-right angled green trim
            ctx.fillStyle = Theme.green
            ctx.beginPath()
            ctx.moveTo(w, midY)
            ctx.lineTo(w - p, botY)
            ctx.lineTo(w - p, botY + t)
            ctx.lineTo(w + 2, midY + t * 0.65)
            ctx.closePath()
            ctx.fill()

            // Main royal blue hexagonal banner (#0028D8)
            ctx.fillStyle = Theme.blue
            ctx.beginPath()
            ctx.moveTo(0, midY)
            ctx.lineTo(p, topY)
            ctx.lineTo(w - p, topY)
            ctx.lineTo(w, midY)
            ctx.lineTo(w - p, botY)
            ctx.lineTo(p, botY)
            ctx.closePath()
            ctx.fill()

            // Sawtooth zig-zag center trim alternating signal red & kelly green
            const n = Math.max(4, root.toothCount)
            const tw = teethW / n
            const toothDepth = t + 4
            for (let i = 0; i < n; i++) {
                const x0 = teethX0 + i * tw
                const xm = x0 + tw / 2
                const x1 = x0 + tw
                ctx.fillStyle = (i % 2 === 0) ? Theme.red : Theme.green
                ctx.beginPath()
                ctx.moveTo(x0, botY - 1)
                ctx.lineTo(x1, botY - 1)
                ctx.lineTo(xm, botY + toothDepth)
                ctx.closePath()
                ctx.fill()
            }

            // Crisp upward blue cutouts between teeth to make the sawtooth pop
            ctx.fillStyle = Theme.blue
            for (let i = 1; i < n; i++) {
                const xMid = teethX0 + i * tw
                ctx.beginPath()
                ctx.moveTo(xMid - tw * 0.24, botY)
                ctx.lineTo(xMid + tw * 0.24, botY)
                ctx.lineTo(xMid, botY - 4)
                ctx.closePath()
                ctx.fill()
            }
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
