import QtQuick
import qs.theme

// Crisp pure-QML Pixel Icon Library (zero emojis, zero Canvas, zero hardcoded hexes!).
// Shared by ALL UI plugins (mania, minecraft, and third-party skins) and core/surfaces via qs.core.kit.
// Scales cleanly at any DPI using proportional 8x8 / 10x10 pixel grid coordinates.
Item {
    id: root

    property string kind: "star"
    property real size: 16
    property real level: 1.0
    property bool eclipse: false
    property color color: Theme.uiText

    implicitWidth: root.size
    implicitHeight: root.size
    width: root.size
    height: root.size

    readonly property real u: Math.max(1, root.size / 10.0)
    readonly property bool isPixel: {
        switch (root.kind) {
            case "lock":
            case "unlock":
            case "key":
            case "star":
            case "star_empty":
            case "muted":
            case "volume":
            case "warning":
            case "bolt":
            case "gear":
            case "settings":
            case "sun":
            case "moon":
            case "trash":
            case "edit":
            case "clipboard":
            case "stack":
            case "prev":
            case "next":
            case "play":
            case "pause":
            case "shuffle":
            case "loop":
            case "loop_one":
            case "swap":
            case "expand":
            case "copy":
            case "paste":
            case "pin":
            case "tag":
            case "diff":
            case "doc":
            case "clean":
            case "sort":
            case "dedupe":
            case "code":
            case "qr":
            case "open":
            case "close":
            case "check":
            case "plus":
            case "search":
                return true
            default:
                return false
        }
    }

    // ---- LOCK ----
    Item {
        visible: root.kind === "lock" || root.kind === "unlock"
        anchors.fill: parent
        // Shackle
        Rectangle { x: root.u * (root.kind === "unlock" ? 1.5 : 2.5); y: root.u * 1; width: root.u * 5; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * (root.kind === "unlock" ? 1.5 : 2.5); y: root.u * 1.5; width: root.u * 1.2; height: root.u * 3; color: root.color }
        Rectangle { visible: root.kind === "lock"; x: root.u * 6.3; y: root.u * 1.5; width: root.u * 1.2; height: root.u * 3; color: root.color }
        Rectangle { visible: root.kind === "unlock"; x: root.u * 5.3; y: root.u * 1.5; width: root.u * 1.2; height: root.u * 1.8; color: root.color }
        // Body
        Rectangle { x: root.u * 1.5; y: root.u * 4.2; width: root.u * 7; height: root.u * 5; color: root.color }
        // Keyhole cutout
        Rectangle { x: root.u * 4.3; y: root.u * 5.6; width: root.u * 1.4; height: root.u * 2.2; color: Theme.borderStrong }
    }

    // ---- KEY ----
    Item {
        visible: root.kind === "key"
        anchors.fill: parent
        Rectangle { x: root.u * 1; y: root.u * 3; width: root.u * 3.8; height: root.u * 3.8; color: root.color }
        Rectangle { x: root.u * 2.1; y: root.u * 4.1; width: root.u * 1.6; height: root.u * 1.6; color: Theme.borderStrong }
        Rectangle { x: root.u * 4.6; y: root.u * 4.3; width: root.u * 4.6; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 6.8; y: root.u * 5.3; width: root.u * 1; height: root.u * 1.8; color: root.color }
        Rectangle { x: root.u * 8.2; y: root.u * 5.3; width: root.u * 1; height: root.u * 1.4; color: root.color }
    }

    // ---- STAR (filled & outline) ----
    Item {
        visible: root.kind === "star" || root.kind === "star_empty"
        anchors.fill: parent
        readonly property bool filled: root.kind === "star"
        Rectangle { x: root.u * 4.2; y: root.u * 1; width: root.u * 1.6; height: root.u * 2.4; color: root.color; opacity: parent.filled ? 1.0 : 0.45 }
        Rectangle { x: root.u * 1; y: root.u * 3.4; width: root.u * 8; height: root.u * 1.8; color: root.color; opacity: parent.filled ? 1.0 : 0.45 }
        Rectangle { x: root.u * 2.2; y: root.u * 5.2; width: root.u * 5.6; height: root.u * 1.8; color: root.color; opacity: parent.filled ? 1.0 : 0.45 }
        Rectangle { x: root.u * 1.8; y: root.u * 7; width: root.u * 2.1; height: root.u * 2; color: root.color; opacity: parent.filled ? 1.0 : 0.45 }
        Rectangle { x: root.u * 6.1; y: root.u * 7; width: root.u * 2.1; height: root.u * 2; color: root.color; opacity: parent.filled ? 1.0 : 0.45 }
        Rectangle { visible: !parent.filled; x: root.u * 3.4; y: root.u * 4; width: root.u * 3.2; height: root.u * 2.2; color: Theme.bgAlt }
    }

    // ---- VOLUME / MUTED ----
    Item {
        visible: root.kind === "volume" || root.kind === "muted"
        anchors.fill: parent
        // Speaker body
        Rectangle { x: root.u * 1.2; y: root.u * 3.5; width: root.u * 2.2; height: root.u * 3; color: root.color }
        Rectangle { x: root.u * 3.2; y: root.u * 2.3; width: root.u * 1.4; height: root.u * 5.4; color: root.color }
        Rectangle { x: root.u * 4.4; y: root.u * 1.4; width: root.u * 1.2; height: root.u * 7.2; color: root.color }
        // Waves
        Rectangle { visible: root.kind === "volume" && root.level > 0.05; x: root.u * 6.6; y: root.u * 3.2; width: root.u * 1; height: root.u * 3.6; color: root.color }
        Rectangle { visible: root.kind === "volume" && root.level > 0.45; x: root.u * 8.2; y: root.u * 2; width: root.u * 1; height: root.u * 6; color: root.color }
        // Mute X
        Rectangle { visible: root.kind === "muted"; x: root.u * 6.4; y: root.u * 3.1; width: root.u * 1; height: root.u * 1; color: root.color }
        Rectangle { visible: root.kind === "muted"; x: root.u * 8.4; y: root.u * 3.1; width: root.u * 1; height: root.u * 1; color: root.color }
        Rectangle { visible: root.kind === "muted"; x: root.u * 7.4; y: root.u * 4.1; width: root.u * 1; height: root.u * 1.8; color: root.color }
        Rectangle { visible: root.kind === "muted"; x: root.u * 6.4; y: root.u * 5.9; width: root.u * 1; height: root.u * 1; color: root.color }
        Rectangle { visible: root.kind === "muted"; x: root.u * 8.4; y: root.u * 5.9; width: root.u * 1; height: root.u * 1; color: root.color }
    }

    // ---- WARNING ----
    Item {
        visible: root.kind === "warning"
        anchors.fill: parent
        Rectangle { x: root.u * 4.2; y: root.u * 1; width: root.u * 1.6; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 3; y: root.u * 2.6; width: root.u * 4; height: root.u * 1.8; color: root.color }
        Rectangle { x: root.u * 2; y: root.u * 4.4; width: root.u * 6; height: root.u * 2; color: root.color }
        Rectangle { x: root.u * 1; y: root.u * 6.4; width: root.u * 8; height: root.u * 2.4; color: root.color }
        Rectangle { x: root.u * 4.4; y: root.u * 3.1; width: root.u * 1.2; height: root.u * 3.1; color: Theme.borderStrong }
        Rectangle { x: root.u * 4.4; y: root.u * 6.9; width: root.u * 1.2; height: root.u * 1.2; color: Theme.borderStrong }
    }

    // ---- BOLT ----
    Item {
        visible: root.kind === "bolt"
        anchors.fill: parent
        Rectangle { x: root.u * 4.5; y: root.u * 0.8; width: root.u * 3; height: root.u * 1.8; color: root.color }
        Rectangle { x: root.u * 3.2; y: root.u * 2.4; width: root.u * 3.2; height: root.u * 2; color: root.color }
        Rectangle { x: root.u * 2; y: root.u * 4.2; width: root.u * 5.8; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 4.2; y: root.u * 5.4; width: root.u * 2.6; height: root.u * 2; color: root.color }
        Rectangle { x: root.u * 3.2; y: root.u * 7.2; width: root.u * 2; height: root.u * 2; color: root.color }
    }

    // ---- GEAR / SETTINGS ----
    Item {
        visible: root.kind === "gear" || root.kind === "settings"
        anchors.fill: parent
        Rectangle { x: root.u * 4; y: root.u * 0.8; width: root.u * 2; height: root.u * 8.4; color: root.color }
        Rectangle { x: root.u * 0.8; y: root.u * 4; width: root.u * 8.4; height: root.u * 2; color: root.color }
        Rectangle { x: root.u * 2; y: root.u * 2; width: root.u * 6; height: root.u * 6; color: root.color }
        Rectangle { x: root.u * 3.7; y: root.u * 3.7; width: root.u * 2.6; height: root.u * 2.6; color: Theme.borderStrong }
    }

    // ---- SUN ----
    Item {
        visible: root.kind === "sun"
        anchors.fill: parent
        Rectangle { x: root.u * 4.3; y: root.u * 0.8; width: root.u * 1.4; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 4.3; y: root.u * 7.8; width: root.u * 1.4; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 0.8; y: root.u * 4.3; width: root.u * 1.4; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 7.8; y: root.u * 4.3; width: root.u * 1.4; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 2.8; y: root.u * 2.8; width: root.u * 4.4; height: root.u * 4.4; color: root.color }
    }

    // ---- MOON ----
    Item {
        visible: root.kind === "moon"
        anchors.fill: parent
        Rectangle { x: root.u * 2; y: root.u * 1.4; width: root.u * 5.6; height: root.u * 7.2; color: root.color }
        Rectangle { x: root.u * 4.2; y: root.u * 1.8; width: root.u * 4.4; height: root.u * 5.6; color: Theme.borderStrong }
    }

    // ---- TRASH ----
    Item {
        visible: root.kind === "trash"
        anchors.fill: parent
        Rectangle { x: root.u * 3.4; y: root.u * 1; width: root.u * 3.2; height: root.u * 1; color: root.color }
        Rectangle { x: root.u * 1.5; y: root.u * 2.1; width: root.u * 7; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 2.3; y: root.u * 3.6; width: root.u * 5.4; height: root.u * 5.4; color: root.color }
        Rectangle { x: root.u * 3.5; y: root.u * 4.6; width: root.u * 0.9; height: root.u * 3.4; color: Theme.borderStrong }
        Rectangle { x: root.u * 5.6; y: root.u * 4.6; width: root.u * 0.9; height: root.u * 3.4; color: Theme.borderStrong }
    }

    // ---- EDIT ----
    Item {
        visible: root.kind === "edit"
        anchors.fill: parent
        Rectangle { x: root.u * 6.8; y: root.u * 1.2; width: root.u * 2; height: root.u * 2; color: root.color }
        Rectangle { x: root.u * 5.2; y: root.u * 2.8; width: root.u * 2; height: root.u * 2; color: root.color }
        Rectangle { x: root.u * 3.6; y: root.u * 4.4; width: root.u * 2; height: root.u * 2; color: root.color }
        Rectangle { x: root.u * 2; y: root.u * 6; width: root.u * 2; height: root.u * 2; color: root.color }
        Rectangle { x: root.u * 1.2; y: root.u * 7.6; width: root.u * 1.4; height: root.u * 1.4; color: root.color }
    }

    // ---- CLIPBOARD ----
    Item {
        visible: root.kind === "clipboard"
        anchors.fill: parent
        Rectangle { x: root.u * 3.2; y: root.u * 0.8; width: root.u * 3.6; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 1.6; y: root.u * 2; width: root.u * 6.8; height: root.u * 7.2; color: root.color }
        Rectangle { x: root.u * 2.8; y: root.u * 3.4; width: root.u * 4.4; height: root.u * 4.6; color: Theme.borderStrong }
        Rectangle { x: root.u * 3.4; y: root.u * 4.2; width: root.u * 3.2; height: root.u * 0.8; color: root.color }
        Rectangle { x: root.u * 3.4; y: root.u * 5.7; width: root.u * 2.4; height: root.u * 0.8; color: root.color }
    }

    // ---- STACK ----
    Item {
        visible: root.kind === "stack"
        anchors.fill: parent
        Rectangle { x: root.u * 1.4; y: root.u * 2; width: root.u * 7.2; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 1.4; y: root.u * 4.3; width: root.u * 7.2; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 1.4; y: root.u * 6.6; width: root.u * 7.2; height: root.u * 1.4; color: root.color }
    }

    // ---- PREV (|<) ----
    Item {
        visible: root.kind === "prev"
        anchors.fill: parent
        Rectangle { x: root.u * 1.4; y: root.u * 1.6; width: root.u * 1.5; height: root.u * 6.8; color: root.color }
        Rectangle { x: root.u * 3.5; y: root.u * 4.2; width: root.u * 1.4; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 4.9; y: root.u * 3.0; width: root.u * 1.5; height: root.u * 4.0; color: root.color }
        Rectangle { x: root.u * 6.4; y: root.u * 1.8; width: root.u * 1.8; height: root.u * 6.4; color: root.color }
    }

    // ---- NEXT (>|) ----
    Item {
        visible: root.kind === "next"
        anchors.fill: parent
        Rectangle { x: root.u * 1.8; y: root.u * 1.8; width: root.u * 1.8; height: root.u * 6.4; color: root.color }
        Rectangle { x: root.u * 3.6; y: root.u * 3.0; width: root.u * 1.5; height: root.u * 4.0; color: root.color }
        Rectangle { x: root.u * 5.1; y: root.u * 4.2; width: root.u * 1.4; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 7.1; y: root.u * 1.6; width: root.u * 1.5; height: root.u * 6.8; color: root.color }
    }

    // ---- PLAY ----
    Item {
        visible: root.kind === "play"
        anchors.fill: parent
        Rectangle { x: root.u * 2.2; y: root.u * 1.4; width: root.u * 2.0; height: root.u * 7.2; color: root.color }
        Rectangle { x: root.u * 4.2; y: root.u * 2.6; width: root.u * 2.0; height: root.u * 4.8; color: root.color }
        Rectangle { x: root.u * 6.2; y: root.u * 3.8; width: root.u * 1.8; height: root.u * 2.4; color: root.color }
    }

    // ---- PAUSE ----
    Item {
        visible: root.kind === "pause"
        anchors.fill: parent
        Rectangle { x: root.u * 2.0; y: root.u * 1.4; width: root.u * 2.2; height: root.u * 7.2; color: root.color }
        Rectangle { x: root.u * 5.8; y: root.u * 1.4; width: root.u * 2.2; height: root.u * 7.2; color: root.color }
    }

    // ---- SHUFFLE ----
    Item {
        visible: root.kind === "shuffle"
        anchors.fill: parent
        Rectangle { x: root.u * 1.0; y: root.u * 2.4; width: root.u * 2.4; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 1.0; y: root.u * 6.4; width: root.u * 2.4; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 3.4; y: root.u * 3.6; width: root.u * 1.3; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 3.4; y: root.u * 5.2; width: root.u * 1.3; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 4.7; y: root.u * 4.4; width: root.u * 1.2; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 5.9; y: root.u * 2.4; width: root.u * 2.9; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 5.9; y: root.u * 6.4; width: root.u * 2.9; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 7.6; y: root.u * 1.3; width: root.u * 1.2; height: root.u * 3.4; color: root.color }
        Rectangle { x: root.u * 7.6; y: root.u * 5.3; width: root.u * 1.2; height: root.u * 3.4; color: root.color }
    }

    // ---- LOOP / LOOP ONE ----
    Item {
        visible: root.kind === "loop" || root.kind === "loop_one"
        anchors.fill: parent
        Rectangle { x: root.u * 1.2; y: root.u * 2.2; width: root.u * 7.2; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 7.2; y: root.u * 1.1; width: root.u * 1.2; height: root.u * 3.4; color: root.color }
        Rectangle { x: root.u * 1.2; y: root.u * 2.2; width: root.u * 1.2; height: root.u * 3.0; color: root.color }
        Rectangle { x: root.u * 1.6; y: root.u * 6.6; width: root.u * 7.2; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 1.6; y: root.u * 5.5; width: root.u * 1.2; height: root.u * 3.4; color: root.color }
        Rectangle { x: root.u * 7.6; y: root.u * 4.8; width: root.u * 1.2; height: root.u * 3.0; color: root.color }
        // Crisp pixel "1" badge in center for loop_one
        Rectangle { visible: root.kind === "loop_one"; x: root.u * 4.4; y: root.u * 3.6; width: root.u * 1.2; height: root.u * 2.8; color: root.color }
    }

    // ---- SWAP (player switch) ----
    Item {
        visible: root.kind === "swap"
        anchors.fill: parent
        Rectangle { x: root.u * 1.6; y: root.u * 2.5; width: root.u * 6.8; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 6.8; y: root.u * 1.3; width: root.u * 1.6; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 6.8; y: root.u * 3.7; width: root.u * 1.6; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 1.6; y: root.u * 6.3; width: root.u * 6.8; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 1.6; y: root.u * 5.1; width: root.u * 1.6; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 1.6; y: root.u * 7.5; width: root.u * 1.6; height: root.u * 1.2; color: root.color }
    }

    // ---- EXPAND (full view / pop-out) ----
    Item {
        visible: root.kind === "expand"
        anchors.fill: parent
        Rectangle { x: root.u * 1.2; y: root.u * 1.2; width: root.u * 3.0; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 1.2; y: root.u * 1.2; width: root.u * 1.2; height: root.u * 3.0; color: root.color }
        Rectangle { x: root.u * 5.8; y: root.u * 1.2; width: root.u * 3.0; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 7.6; y: root.u * 1.2; width: root.u * 1.2; height: root.u * 3.0; color: root.color }
        Rectangle { x: root.u * 1.2; y: root.u * 7.6; width: root.u * 3.0; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 1.2; y: root.u * 5.8; width: root.u * 1.2; height: root.u * 3.0; color: root.color }
        Rectangle { x: root.u * 5.8; y: root.u * 7.6; width: root.u * 3.0; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 7.6; y: root.u * 5.8; width: root.u * 1.2; height: root.u * 3.0; color: root.color }
    }

    // ---- COPY ----
    Item {
        visible: root.kind === "copy"
        anchors.fill: parent
        Rectangle { x: root.u * 1.2; y: root.u * 1.2; width: root.u * 5.2; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 1.2; y: root.u * 1.2; width: root.u * 1.2; height: root.u * 5.4; color: root.color }
        Rectangle { x: root.u * 3.2; y: root.u * 3.2; width: root.u * 5.6; height: root.u * 5.8; color: root.color }
        Rectangle { x: root.u * 4.4; y: root.u * 4.4; width: root.u * 3.2; height: root.u * 3.4; color: Theme.borderStrong }
    }

    // ---- PASTE ----
    Item {
        visible: root.kind === "paste"
        anchors.fill: parent
        Rectangle { x: root.u * 3.0; y: root.u * 0.8; width: root.u * 4.0; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 1.4; y: root.u * 2.0; width: root.u * 7.2; height: root.u * 7.0; color: root.color }
        Rectangle { x: root.u * 2.6; y: root.u * 3.4; width: root.u * 4.8; height: root.u * 4.4; color: Theme.borderStrong }
        Rectangle { x: root.u * 4.4; y: root.u * 4.0; width: root.u * 1.2; height: root.u * 2.8; color: root.color }
        Rectangle { x: root.u * 3.4; y: root.u * 5.6; width: root.u * 3.2; height: root.u * 1.2; color: root.color }
    }

    // ---- PIN ----
    Item {
        visible: root.kind === "pin"
        anchors.fill: parent
        Rectangle { x: root.u * 2.6; y: root.u * 1.0; width: root.u * 4.8; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 3.4; y: root.u * 2.4; width: root.u * 3.2; height: root.u * 2.6; color: root.color }
        Rectangle { x: root.u * 1.8; y: root.u * 5.0; width: root.u * 6.4; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 4.4; y: root.u * 6.4; width: root.u * 1.2; height: root.u * 2.8; color: root.color }
    }

    // ---- TAG ----
    Item {
        visible: root.kind === "tag"
        anchors.fill: parent
        Rectangle { x: root.u * 1.4; y: root.u * 2.4; width: root.u * 4.8; height: root.u * 5.2; color: root.color }
        Rectangle { x: root.u * 6.2; y: root.u * 3.2; width: root.u * 1.6; height: root.u * 3.6; color: root.color }
        Rectangle { x: root.u * 7.8; y: root.u * 4.1; width: root.u * 1.2; height: root.u * 1.8; color: root.color }
        Rectangle { x: root.u * 2.6; y: root.u * 4.2; width: root.u * 1.4; height: root.u * 1.4; color: Theme.borderStrong }
    }

    // ---- DIFF ----
    Item {
        visible: root.kind === "diff"
        anchors.fill: parent
        Rectangle { x: root.u * 1.2; y: root.u * 1.6; width: root.u * 3.0; height: root.u * 6.8; color: root.color }
        Rectangle { x: root.u * 5.8; y: root.u * 1.6; width: root.u * 3.0; height: root.u * 6.8; color: root.color }
        Rectangle { x: root.u * 2.2; y: root.u * 3.0; width: root.u * 1.0; height: root.u * 1.2; color: Theme.borderStrong }
        Rectangle { x: root.u * 6.8; y: root.u * 5.4; width: root.u * 1.0; height: root.u * 1.2; color: Theme.borderStrong }
    }

    // ---- DOC (send to note) ----
    Item {
        visible: root.kind === "doc"
        anchors.fill: parent
        Rectangle { x: root.u * 1.8; y: root.u * 1.0; width: root.u * 5.0; height: root.u * 8.0; color: root.color }
        Rectangle { x: root.u * 6.8; y: root.u * 2.6; width: root.u * 1.6; height: root.u * 6.4; color: root.color }
        Rectangle { x: root.u * 3.0; y: root.u * 3.4; width: root.u * 3.8; height: root.u * 1.0; color: Theme.borderStrong }
        Rectangle { x: root.u * 3.0; y: root.u * 5.2; width: root.u * 3.8; height: root.u * 1.0; color: Theme.borderStrong }
        Rectangle { x: root.u * 3.0; y: root.u * 7.0; width: root.u * 2.6; height: root.u * 1.0; color: Theme.borderStrong }
    }

    // ---- CLEAN (sparkle / strip URL) ----
    Item {
        visible: root.kind === "clean"
        anchors.fill: parent
        Rectangle { x: root.u * 4.4; y: root.u * 0.8; width: root.u * 1.2; height: root.u * 8.4; color: root.color }
        Rectangle { x: root.u * 0.8; y: root.u * 4.4; width: root.u * 8.4; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 2.8; y: root.u * 2.8; width: root.u * 4.4; height: root.u * 4.4; color: root.color }
    }

    // ---- SORT ----
    Item {
        visible: root.kind === "sort"
        anchors.fill: parent
        Rectangle { x: root.u * 1.4; y: root.u * 1.8; width: root.u * 7.2; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 1.4; y: root.u * 4.3; width: root.u * 5.2; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 1.4; y: root.u * 6.8; width: root.u * 3.0; height: root.u * 1.4; color: root.color }
    }

    // ---- DEDUPE ----
    Item {
        visible: root.kind === "dedupe"
        anchors.fill: parent
        Rectangle { x: root.u * 1.4; y: root.u * 1.8; width: root.u * 4.8; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 1.4; y: root.u * 4.3; width: root.u * 4.8; height: root.u * 1.4; color: root.color; opacity: 0.45 }
        Rectangle { x: root.u * 1.4; y: root.u * 6.8; width: root.u * 4.8; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 6.8; y: root.u * 4.3; width: root.u * 2.0; height: root.u * 1.4; color: root.color }
    }

    // ---- CODE (< >) ----
    Item {
        visible: root.kind === "code"
        anchors.fill: parent
        Rectangle { x: root.u * 1.0; y: root.u * 4.3; width: root.u * 1.4; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 2.4; y: root.u * 2.8; width: root.u * 1.4; height: root.u * 1.5; color: root.color }
        Rectangle { x: root.u * 2.4; y: root.u * 5.7; width: root.u * 1.4; height: root.u * 1.5; color: root.color }
        Rectangle { x: root.u * 7.6; y: root.u * 4.3; width: root.u * 1.4; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 6.2; y: root.u * 2.8; width: root.u * 1.4; height: root.u * 1.5; color: root.color }
        Rectangle { x: root.u * 6.2; y: root.u * 5.7; width: root.u * 1.4; height: root.u * 1.5; color: root.color }
        Rectangle { x: root.u * 4.4; y: root.u * 2.0; width: root.u * 1.2; height: root.u * 6.0; color: root.color }
    }

    // ---- QR ----
    Item {
        visible: root.kind === "qr"
        anchors.fill: parent
        Rectangle { x: root.u * 1.0; y: root.u * 1.0; width: root.u * 3.4; height: root.u * 3.4; color: root.color }
        Rectangle { x: root.u * 1.9; y: root.u * 1.9; width: root.u * 1.6; height: root.u * 1.6; color: Theme.borderStrong }
        Rectangle { x: root.u * 5.6; y: root.u * 1.0; width: root.u * 3.4; height: root.u * 3.4; color: root.color }
        Rectangle { x: root.u * 6.5; y: root.u * 1.9; width: root.u * 1.6; height: root.u * 1.6; color: Theme.borderStrong }
        Rectangle { x: root.u * 1.0; y: root.u * 5.6; width: root.u * 3.4; height: root.u * 3.4; color: root.color }
        Rectangle { x: root.u * 1.9; y: root.u * 6.5; width: root.u * 1.6; height: root.u * 1.6; color: Theme.borderStrong }
        Rectangle { x: root.u * 5.6; y: root.u * 5.6; width: root.u * 1.6; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 7.4; y: root.u * 7.4; width: root.u * 1.6; height: root.u * 1.6; color: root.color }
    }

    // ---- OPEN (external arrow) ----
    Item {
        visible: root.kind === "open"
        anchors.fill: parent
        Rectangle { x: root.u * 1.2; y: root.u * 2.8; width: root.u * 1.2; height: root.u * 6.0; color: root.color }
        Rectangle { x: root.u * 1.2; y: root.u * 7.6; width: root.u * 6.0; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 5.0; y: root.u * 1.2; width: root.u * 3.8; height: root.u * 1.2; color: root.color }
        Rectangle { x: root.u * 7.6; y: root.u * 1.2; width: root.u * 1.2; height: root.u * 3.8; color: root.color }
        Rectangle { x: root.u * 4.8; y: root.u * 3.6; width: root.u * 2.6; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 3.6; y: root.u * 5.0; width: root.u * 1.4; height: root.u * 1.4; color: root.color }
    }

    // ---- CLOSE (pixel X) ----
    Item {
        visible: root.kind === "close"
        anchors.fill: parent
        Rectangle { x: root.u * 1.6; y: root.u * 1.6; width: root.u * 1.6; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 6.8; y: root.u * 1.6; width: root.u * 1.6; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 3.0; y: root.u * 3.0; width: root.u * 1.4; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 5.6; y: root.u * 3.0; width: root.u * 1.4; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 4.2; y: root.u * 4.2; width: root.u * 1.6; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 3.0; y: root.u * 5.6; width: root.u * 1.4; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 5.6; y: root.u * 5.6; width: root.u * 1.4; height: root.u * 1.4; color: root.color }
        Rectangle { x: root.u * 1.6; y: root.u * 6.8; width: root.u * 1.6; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 6.8; y: root.u * 6.8; width: root.u * 1.6; height: root.u * 1.6; color: root.color }
    }

    // ---- CHECK ----
    Item {
        visible: root.kind === "check"
        anchors.fill: parent
        Rectangle { x: root.u * 1.2; y: root.u * 5.0; width: root.u * 1.6; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 2.6; y: root.u * 6.4; width: root.u * 1.8; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 4.2; y: root.u * 5.0; width: root.u * 1.6; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 5.6; y: root.u * 3.6; width: root.u * 1.6; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 7.0; y: root.u * 2.2; width: root.u * 1.8; height: root.u * 1.6; color: root.color }
    }

    // ---- PLUS ----
    Item {
        visible: root.kind === "plus"
        anchors.fill: parent
        Rectangle { x: root.u * 4.2; y: root.u * 1.4; width: root.u * 1.6; height: root.u * 7.2; color: root.color }
        Rectangle { x: root.u * 1.4; y: root.u * 4.2; width: root.u * 7.2; height: root.u * 1.6; color: root.color }
    }

    // ---- SEARCH ----
    Item {
        visible: root.kind === "search"
        anchors.fill: parent
        Rectangle { x: root.u * 1.2; y: root.u * 1.2; width: root.u * 5.4; height: root.u * 5.4; color: root.color }
        Rectangle { x: root.u * 2.4; y: root.u * 2.4; width: root.u * 3.0; height: root.u * 3.0; color: Theme.borderStrong }
        Rectangle { x: root.u * 5.8; y: root.u * 5.8; width: root.u * 1.6; height: root.u * 1.6; color: root.color }
        Rectangle { x: root.u * 7.2; y: root.u * 7.2; width: root.u * 1.6; height: root.u * 1.6; color: root.color }
    }

    // Clean monochrome glyph fallback for non-pixel geometric icons (zero emojis!)
    Text {
        visible: !root.isPixel
        anchors.fill: parent
        color: root.color
        font.family: Theme.uiMonoFamily
        font.pixelSize: Math.max(10, Math.round(root.size))
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        text: {
            switch (root.kind) {
                case "menu":      return "≡"
                case "search":    return "⌕"
                case "wifi":      return "◔"
                case "bluetooth": return "ᛒ"
                case "mic":       return "◉"
                case "power":     return "⏻"
                case "reboot":    return "↻"
                case "logout":    return "↪"
                case "bell":      return "◈"
                case "note":      return "✎"
                case "ring":      return "○"
                case "control":   return "⊞"
                case "camera":    return "◎"
                case "close":     return "✕"
                case "check":     return "✓"
                case "plus":      return "+"
                default:          return "•"
            }
        }
    }
}
