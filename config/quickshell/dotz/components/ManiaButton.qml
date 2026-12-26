import QtQuick
import qs.theme

// Authentic Sonic Mania Menu Button:
// Compact pure black (#000000) right-leaning slanted bar with oversized,
// wide, bold 3D cutout text that genuinely sticks OUT above the top edge of
// the black box. Hovering or selecting snaps the crimson-red (#C80800) under-bar
// out beneath and springs the 3D cutout text dramatically higher!
Item {
    id: root

    property string text: ""
    property string glyph: ""
    property string iconKind: ""       // optional crisp PixelIcon kind
    property color iconColor: "transparent"
    property color iconAccent: "transparent"
    property bool accent: false        // shows crimson under-bar & gold accent text
    property bool danger: false        // red danger bar
    property bool quiet: false         // solid black Mania bar
    property bool active: false        // selected state (OPTIONS in screenshot)
    property bool enabled: true
    property int fontSize: 22
    property real slant: Theme.slantSmall
    property real hPadding: 18
    property real barHeight: 32
    property real popRoom: 18          // headroom above the bar for protruding 3D cutout text
    property real minHeight: 0
    property real minWidth: 0
    property real shadowSize: 6
    property bool popOut: true

    signal clicked()

    readonly property bool hovered: mouse.containsMouse && enabled
    readonly property bool held: mouse.pressed && enabled
    readonly property bool elevated: active || hovered
    readonly property bool showUnderbar: elevated || accent || danger

    readonly property color faceColor: danger ? Theme.red : Theme.ink
    readonly property color underColor: danger ? Theme.ink : Theme.crimson
    readonly property color fgColor: (accent && !danger) ? Theme.gold : Theme.white

    readonly property real effectiveBarH: barHeight
    implicitWidth: Math.max(minWidth, row.implicitWidth + hPadding * 2 + slant * 1.15)
    implicitHeight: Math.max(minHeight, effectiveBarH + (popOut ? popRoom : 4))
    opacity: enabled ? 1 : 0.45
    z: elevated ? 5 : 0

    readonly property bool isDarkCanvas: (Theme.canvas.r * 0.299 + Theme.canvas.g * 0.587 + Theme.canvas.b * 0.114) < 0.45

    // Solid black slanted bar anchored to the bottom so the text breaks out ABOVE it
    Slant {
        id: bar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.effectiveBarH
        slant: root.slant
        fill: root.faceColor
        borderColor: root.elevated ? Theme.gold : (root.isDarkCanvas ? Qt.alpha(Theme.muted, 0.38) : Theme.ink)
        borderWidth: (root.isDarkCanvas || root.elevated) ? 1.5 : 0
        shadowVisible: root.showUnderbar
        shadowColor: root.underColor
        shadowX: root.shadowSize
        shadowY: root.shadowSize
        lift: root.held ? -2 : (root.elevated ? 3 : 0)
    }

    // 3D cutout text positioned relative to the bar's top edge!
    // At rest: ~42% of the letters break outside the top edge.
    // When selected/hovered: springs noticeably HIGHER (~66% out) + slight scale pop!
    Row {
        id: row
        readonly property real restY: bar.y - (root.popOut ? implicitHeight * 0.42 : (implicitHeight - bar.height) / 2)
        readonly property real liftY: bar.y - (root.popOut ? implicitHeight * 0.66 : (implicitHeight - bar.height) / 2 + 2)
        readonly property real targetY: root.held ? (restY + 2) : (root.elevated ? liftY : restY)

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: -bar.lift
        y: targetY
        spacing: 8
        scale: root.held ? 0.96 : (root.elevated ? 1.07 : 1.0)
        transformOrigin: Item.Bottom

        Behavior on y {
            SpringAnimation { spring: 6.2; damping: 0.34; mass: 0.6 }
        }
        Behavior on scale {
            SpringAnimation { spring: 6.0; damping: 0.32 }
        }

        PixelIcon {
            visible: root.iconKind !== ""
            kind: root.iconKind
            size: Math.max(16, Math.round(root.fontSize * 0.98))
            color: root.iconColor.a > 0 ? root.iconColor : (root.elevated && !root.danger ? Theme.gold : root.fgColor)
            accentColor: root.iconAccent.a > 0 ? root.iconAccent : (root.danger ? Theme.crimson : Theme.goldDeep)
            anchors.verticalCenter: parent.verticalCenter
        }

        CutoutText {
            visible: root.glyph !== "" && root.iconKind === ""
            text: root.glyph
            color: root.elevated && !root.danger ? Theme.gold : root.fgColor
            outlineColor: Theme.ink
            shadowColor: Theme.ink
            outlineWidth: 2.5
            shadowX: 1.5
            shadowY: 2.5
            shadowSteps: 2
            font.family: Theme.logoFamily
            font.pixelSize: root.fontSize
            anchors.verticalCenter: parent.verticalCenter
        }

        CutoutText {
            visible: root.text !== ""
            text: root.text
            uppercase: true
            color: root.elevated && !root.danger ? Theme.gold : root.fgColor
            bottomColor: (root.elevated && !root.danger) || (root.accent && !root.danger) ? Theme.goldDeep : "transparent"
            outlineColor: Theme.ink
            shadowColor: Theme.ink
            outlineWidth: 2.8
            shadowX: 2
            shadowY: 3
            shadowSteps: 2
            font.family: Theme.displayFamily
            font.pixelSize: root.fontSize
            font.weight: Theme.weightHeavy
            font.letterSpacing: 1.5
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
