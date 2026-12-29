import QtQuick
import QtQuick.Effects
import qs.theme

// Authentic 20x20 16-bit pixel-art icons rendered from crisp static 40x40 PNG
// sprites (`core/kit/icons/*.png`) instead of per-instance Canvas FBO textures:
//   - Zero Canvas / zero JS onPaint / shared QPixmapCache across all instances!
//   - Pixel-exact 20x20 crispEdges output at any DPI/scale.
//   - Supported kinds: speaker, muted, sun, lock, unlock, gear, moon, logout,
//     reboot, power, bell, ring, note, star, control, wifi, bluetooth.
Item {
    id: root

    property string kind: "ring"
    property real size: 24
    property color color: Theme.gold
    property color accentColor: Theme.goldDeep
    property color outlineColor: Theme.ink
    property color biteColor: Theme.ink     // color used to "eat" the sun (matches bar bg)
    property bool tintEnabled: false        // opt-in MultiEffect colorize (zero FBO overhead when false!)
    property real tintAmount: 0.72
    property real level: 1.0                // for "speaker": 0..1 controls wave arcs
    property real eclipse: 0.0              // for "sun": 0 = full sun, 1 = completely eaten

    implicitWidth: size
    implicitHeight: size

    property real displayEclipse: Math.max(0, Math.min(1, eclipse))
    Behavior on displayEclipse {
        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
    }

    readonly property string _spriteName: {
        if (root.kind === "speaker") {
            if (root.level >= 0.45) return "speaker_2"
            if (root.level > 0.02) return "speaker_1"
            return "speaker_0"
        }
        switch (root.kind) {
            case "muted":
            case "sun":
            case "lock":
            case "unlock":
            case "gear":
            case "moon":
            case "logout":
            case "reboot":
            case "power":
            case "bell":
            case "ring":
            case "note":
            case "clipboard":
            case "control":
            case "wifi":
            case "bluetooth":
                return root.kind
            default:
                return "star"
        }
    }

    Image {
        id: sprite
        anchors.fill: parent
        source: Qt.resolvedUrl("icons/" + root._spriteName + ".png")
        fillMode: Image.PreserveAspectFit
        smooth: false
        mipmap: false
        // Disable shared QImage cache: QSG_TRANSIENT_IMAGES=1 discards CPU pixels after
        // first GL upload, causing black/corrupted squares when another QSGRenderThread
        // window (Bar vs Hub vs Settings) tries to upload the same cached icon!
        cache: false
        layer.enabled: root.tintEnabled
        layer.effect: MultiEffect {
            colorization: root.tintAmount
            colorizationColor: root.color
        }
    }

    // Smooth GPU eclipse disc for "sun" (0 repaints during brightness drags)
    Item {
        anchors.fill: parent
        clip: true
        visible: root.kind === "sun" && root.displayEclipse > 0.02

        Rectangle {
            readonly property real p: Math.min(parent.width, parent.height) / 20
            readonly property real rad: parent.width * 0.30
            x: parent.width * (0.97 - root.displayEclipse * 0.49) - rad
            y: parent.height * 0.46 - rad
            width: rad * 2
            height: rad * 2
            radius: rad
            color: root.biteColor
            border.color: Theme.ink
            border.width: Math.max(1.5, p * 0.75)
        }
    }
}
