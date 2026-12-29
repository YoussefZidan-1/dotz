import QtQuick
import qs.theme
import qs.core.kit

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
    property string dotzIcon: ""       // optional crisp DotzIcon pure-QML pixel sprite
    property real dotzIconSize: 0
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

    readonly property bool isBevel: Theme.chromeButtonStyle === "bevel"
    readonly property color faceColor: isBevel
        ? (hovered && !danger ? Theme.blue : (danger ? Theme.red : (active || accent ? Theme.chromeButtonActiveFill : Theme.canvas)))
        : (danger ? Theme.red : Theme.ink)
    readonly property color underColor: danger ? Theme.ink : (Theme.chromeIsSlanted ? Theme.crimson : Theme.borderStrong)
    readonly property color fgColor: isBevel
        ? ((hovered || danger || Theme.isDark) ? Theme.white : Theme.uiText)
        : ((accent && !danger) ? Theme.gold : Theme.white)

    readonly property bool isIconOnly: root.dotzIcon !== "" && root.text === "" && root.glyph === ""
    readonly property real effectiveBarH: Math.max(barHeight, (!popOut || isIconOnly || !Theme.chromeIsSlanted) ? (row.implicitHeight + 8) : barHeight)
    implicitWidth: Math.max(minWidth, row.implicitWidth + hPadding * 2 + (isBevel ? 6 : (Theme.chromeIsSlanted ? slant * 1.15 : 8)))
    implicitHeight: Math.max(minHeight, effectiveBarH + (popOut && !isIconOnly && Theme.chromeIsSlanted ? popRoom : 4))
    opacity: enabled ? 1 : 0.45
    z: elevated ? 5 : 0

    readonly property bool isDarkCanvas: Theme.isDark

    // Solid bar driven by Chrome Contract buttonStyle / surfaceStyle
    Slant {
        id: bar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.effectiveBarH
        slant: Theme.chromeIsSlanted ? root.slant : 0
        fill: root.faceColor
        borderColor: root.isBevel ? Theme.outline : (root.elevated ? Theme.gold : (root.isDarkCanvas ? Qt.alpha(Theme.muted, 0.38) : Theme.ink))
        borderWidth: root.isBevel ? Theme.chromeFrameBorder : ((root.isDarkCanvas || root.elevated) ? 1.5 : 0)
        shadowVisible: root.showUnderbar && Theme.chromeHasHardShadow && !root.isBevel
        shadowColor: root.underColor
        shadowX: root.shadowSize
        shadowY: root.shadowSize
        lift: Theme.chromeIsSlanted ? (root.held ? -2 : (root.elevated ? 3 : 0)) : 0
    }

    // Cutout or crisp flat button label driven by Chrome Contract
    Row {
        id: row
        readonly property real restY: (root.popOut && !root.isIconOnly && Theme.chromeIsSlanted) ? (bar.y - implicitHeight * 0.42) : (bar.y + (bar.height - implicitHeight) / 2)
        readonly property real liftY: (root.popOut && !root.isIconOnly && Theme.chromeIsSlanted) ? (bar.y - implicitHeight * 0.66) : (bar.y + (bar.height - implicitHeight) / 2)
        readonly property real targetY: root.held ? (restY + 1) : (root.elevated ? liftY : restY)

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: Theme.chromeIsSlanted ? -bar.lift : 0
        y: targetY
        spacing: 8
        scale: Theme.chromeIsSlanted ? (root.held ? 0.96 : (root.elevated ? 1.07 : 1.0)) : 1.0
        transformOrigin: Item.Bottom

        Behavior on y {
            enabled: !Config.reducedMotion
            SpringAnimation { spring: 6.2; damping: 0.34; mass: 0.6 }
        }
        Behavior on scale {
            enabled: !Config.reducedMotion
            SpringAnimation { spring: 6.0; damping: 0.32 }
        }

        DotzIcon {
            visible: root.dotzIcon !== "" && root.iconKind === ""
            kind: root.dotzIcon
            size: root.dotzIconSize > 0 ? root.dotzIconSize : Math.max(13, Math.round(root.fontSize * 0.95))
            color: root.iconColor.a > 0 ? root.iconColor : (root.elevated && !root.danger ? Theme.gold : root.fgColor)
            anchors.verticalCenter: parent.verticalCenter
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
            outlineWidth: root.fontSize >= 18 ? 2.5 : 1.6
            shadowX: root.fontSize >= 18 ? 1.5 : 1
            shadowY: root.fontSize >= 18 ? 2.5 : 1.5
            shadowSteps: root.fontSize >= 18 ? 2 : 1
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
            outlineWidth: root.fontSize >= 18 ? 2.8 : 1.8
            shadowX: root.fontSize >= 18 ? 2 : 1
            shadowY: root.fontSize >= 18 ? 3 : 1.5
            shadowSteps: root.fontSize >= 18 ? 2 : 1
            font.family: Theme.displayFamily
            font.pixelSize: root.fontSize
            font.weight: Theme.weightHeavy
            font.letterSpacing: root.fontSize <= 12 ? 0.6 : 1.5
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
