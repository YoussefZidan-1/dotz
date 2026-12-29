import QtQuick
import QtQuick.Shapes
import qs.theme

// Mania slider: bold right-leaning slanted track with crisp black outline,
// flat block fill, protruding 3D cutout label, and a crisp slanted knob.
Item {
    id: root

    property real value: 0
    property color accent: Theme.cyan
    property color accentDeep: Theme.cyanDeep
    property string text: ""
    property string glyph: ""
    property string iconKind: ""       // optional PixelIcon kind ("speaker", "muted", "sun", etc.)
    property real iconLevel: 1.0
    property string valueText: Math.round(Math.max(0, Math.min(1, value)) * 100) + "%"
    property bool active: true
    property bool wheelEnabled: true
    signal moved(real v)

    property real display: Math.max(0, Math.min(1, value))
    Behavior on display { enabled: !Config.reducedMotion; NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

    implicitWidth: 300
    implicitHeight: 56
    opacity: active ? 1 : 0.5

    // Label row (plenty of clearance above the track)
    Item {
        id: topRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 24

        Row {
            spacing: 6
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            PixelIcon {
                visible: root.iconKind !== ""
                kind: root.iconKind
                size: 20
                level: root.iconLevel
                eclipse: root.iconKind === "sun" ? Math.max(0, Math.min(1, 1 - root.value)) : 0
                biteColor: Theme.ink
                color: root.accent
                accentColor: root.accentDeep
                scale: root.iconKind === "speaker" ? (0.94 + root.iconLevel * 0.16) : 1.0
                Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 6.0; damping: 0.36 } }
                anchors.verticalCenter: parent.verticalCenter
            }

            CutoutText {
                visible: root.glyph !== "" && root.iconKind === ""
                text: root.glyph
                color: root.accent
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 1.8
                shadowX: 1
                shadowY: 1.5
                shadowSteps: 1
                font.family: Theme.logoFamily
                font.pixelSize: 13
                anchors.verticalCenter: parent.verticalCenter
            }

            CutoutText {
                text: root.text
                uppercase: true
                color: Theme.white
                outlineColor: Theme.ink
                shadowColor: Theme.ink
                outlineWidth: 2
                shadowX: 1.5
                shadowY: 2
                shadowSteps: 1
                font.family: Theme.displayFamily
                font.pixelSize: 16
                font.weight: Theme.weightHeavy
                font.letterSpacing: 1.0
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.valueText
            color: root.accent
            font.family: Theme.monoFamily
            font.pixelSize: 13
            font.bold: true
            textFormat: Text.PlainText
        }
    }

    // Track area
    Item {
        id: barArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: topRow.bottom
        anchors.topMargin: 6
        anchors.bottom: parent.bottom

        readonly property real barH: 16
        readonly property real s: 10
        readonly property real trackY: Math.round((height - barH) / 2)

        // Track fill (dark slate) with crisp white/black contrast border
        Shape {
            y: barArea.trackY
            width: barArea.width
            height: barArea.barH
            ShapePath {
                fillColor: Theme.track
                strokeColor: Theme.white
                strokeWidth: 2
                joinStyle: ShapePath.MiterJoin
                startX: barArea.s + 1
                startY: 1
                PathLine { x: barArea.width - 1; y: 1 }
                PathLine { x: Math.max(1, barArea.width - barArea.s - 1); y: barArea.barH - 1 }
                PathLine { x: 1; y: barArea.barH - 1 }
                PathLine { x: barArea.s + 1; y: 1 }
            }
        }

        // Active flat fill bar
        Shape {
            id: fillShape
            y: barArea.trackY
            width: barArea.width
            height: barArea.barH
            readonly property real frac: Math.max(0, Math.min(1, root.display))
            readonly property real innerW: Math.max(0, (barArea.width - barArea.s - 6) * frac)
            visible: frac > 0.01
            ShapePath {
                fillColor: root.accent
                strokeWidth: 0
                startX: barArea.s + 2
                startY: 3
                PathLine { x: barArea.s + 2 + fillShape.innerW; y: 3 }
                PathLine { x: 4 + fillShape.innerW; y: barArea.barH - 3 }
                PathLine { x: 4; y: barArea.barH - 3 }
                PathLine { x: barArea.s + 2; y: 3 }
            }
        }

        // Right-leaning slanted knob
        Item {
            id: knob
            readonly property real avail: Math.max(1, barArea.width - 24)
            x: 2 + Math.max(0, Math.min(1, root.display)) * avail
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: barArea.barH + 10
            scale: drag.pressed ? 1.15 : (drag.containsMouse ? 1.08 : 1.0)
            Behavior on scale { enabled: !Config.reducedMotion; SpringAnimation { spring: 5; damping: 0.3 } }

            Slant {
                anchors.fill: parent
                slant: Theme.chromeIsSlanted ? 7 : 0
                fill: Theme.chromeIsSlanted ? Theme.gold : Theme.surface
                borderColor: Theme.chromeIsSlanted ? Theme.ink : Theme.borderStrong
                borderWidth: Theme.chromeIsSlanted ? 2.5 : 2
                shadowVisible: Theme.chromeIsSlanted && Theme.chromeHasHardShadow
                shadowColor: Theme.crimson
                shadowX: 3
                shadowY: 3
            }
        }

        MouseArea {
            id: drag
            anchors.fill: parent
            anchors.topMargin: -10
            anchors.bottomMargin: -10
            hoverEnabled: true
            enabled: root.active
            cursorShape: Qt.PointingHandCursor
            preventStealing: true

            function apply(mx) {
                const p = Math.max(0, Math.min(1, (mx - 2) / Math.max(1, barArea.width - 24)))
                root.moved(p)
            }
            onPressed: (m) => apply(m.x)
            onPositionChanged: (m) => {
                if (pressed) apply(m.x)
            }
            onWheel: (w) => {
                if (!root.wheelEnabled) {
                    w.accepted = false
                    return
                }
                const step = w.angleDelta.y > 0 ? 0.05 : -0.05
                root.moved(Math.max(0, Math.min(1, root.value + step)))
                w.accepted = true
            }
        }
    }
}
