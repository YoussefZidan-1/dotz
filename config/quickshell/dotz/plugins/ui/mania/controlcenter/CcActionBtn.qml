import QtQuick
import qs.theme
import qs.components
import qs.core.kit

// Crisp, guaranteed-hitbox slanted action button for Control Center.
// Supports text, crisp DotzIcon pure-QML pixel sprite, or both (zero emojis!).
// Never clips labels, supports active/danger/confirm states, contrast-safe across all theme palettes!
Slant {
    id: ab

    property string label: ""
    property string iconKind: ""
    property real iconSize: 12
    property bool active: false
    property bool danger: false
    property bool busy: false
    property bool enabledBtn: true
    property int fontSize: 10
    property color labelColor: ab.danger
        ? Theme.onDanger
        : (ab.active ? Theme.onSecondary : Theme.uiText)

    signal clicked()

    height: 28
    slant: Theme.chromeIsSlanted ? 6 : 0
    fill: ab.danger
        ? Theme.red
        : (ab.active ? Theme.gold : (abM.containsMouse && ab.enabledBtn ? Theme.surfaceHover : Theme.surfaceDeep))
    borderColor: ab.danger
        ? Theme.crimson
        : (ab.active ? Theme.ink : (abM.containsMouse && ab.enabledBtn ? Theme.cyan : Theme.gridLine))
    borderWidth: (ab.active || ab.danger) ? 2 : 1.5
    shadowVisible: Theme.chromeHasHardShadow && (ab.active || ab.danger || (abM.containsMouse && ab.enabledBtn))
    shadowColor: ab.danger ? Theme.ink : (ab.active ? Theme.crimson : Theme.ink)
    shadowX: 2
    shadowY: 2
    lift: !ab.enabledBtn ? 0 : (abM.pressed ? -1 : (abM.containsMouse ? 1.2 : 0))
    padLeft: 6
    padRight: 6
    opacity: ab.enabledBtn ? (ab.busy ? 0.72 : 1.0) : 0.45
    implicitWidth: Math.max(ab.label.length > 0 ? 44 : 28, innerRow.implicitWidth + (ab.label.length > 0 ? 18 : 12))

    Behavior on fill { enabled: !Config.reducedMotion; ColorAnimation { duration: 110 } }

    Row {
        id: innerRow
        anchors.centerIn: parent
        spacing: 4

        DotzIcon {
            visible: ab.iconKind.length > 0
            kind: ab.iconKind
            size: ab.iconSize
            color: ab.labelColor
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: ab.label.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: ab.label
            color: ab.labelColor
            font.family: Theme.uiMonoFamily
            font.pixelSize: ab.fontSize
            font.bold: true
            elide: Text.ElideRight
            maximumLineCount: 1
            textFormat: Text.PlainText
        }
    }

    MouseArea {
        id: abM
        anchors.fill: parent
        enabled: ab.enabledBtn && !ab.busy
        hoverEnabled: true
        cursorShape: ab.enabledBtn ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: ab.clicked()
    }
}
