import QtQuick

// Disabled by default: the authentic Sonic Mania Main Menu uses a clean flat
// golden-yellow canvas with static geometric rings, NOT drifting white stripes.
Item {
    id: root

    property color color: "#ffffff"
    property real stripeOpacity: 0
    property real gap: 38
    property real thickness: 13
    property real speed: 0
    property real angle: -0.62
    property real phase: 0

    visible: false
}
