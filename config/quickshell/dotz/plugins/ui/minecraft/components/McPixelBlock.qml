import QtQuick
import qs.theme

// Iconic pure-QML pixel block emblems (zero Canvas, zero hardcoded hexes!).
// kind: "grass" (Hub / World Menu badge) | "disc" (Jukebox vinyl disc)
Item {
    id: root

    property string kind: "grass"
    property int size: 24
    property bool spinning: false

    implicitWidth: root.size
    implicitHeight: root.size
    width: root.size
    height: root.size

    // Grass Block (classic Minecraft world icon)
    Item {
        visible: root.kind === "grass"
        anchors.fill: parent

        readonly property real u: Math.max(1, root.size / 8)

        Rectangle {
            anchors.fill: parent
            color: Theme.borderStrong
        }
        // Dirt body
        Rectangle {
            x: parent.u * 0.5; y: parent.u * 0.5
            width: parent.width - parent.u; height: parent.height - parent.u
            color: Theme.secondaryDeep
        }
        // Darker soil speckles
        Rectangle { x: parent.u * 1.5; y: parent.u * 4.5; width: parent.u * 1.2; height: parent.u * 1.2; color: Qt.darker(Theme.secondaryDeep, 1.32) }
        Rectangle { x: parent.u * 5.0; y: parent.u * 5.5; width: parent.u * 1.3; height: parent.u * 1.3; color: Qt.darker(Theme.secondaryDeep, 1.32) }
        Rectangle { x: parent.u * 3.0; y: parent.u * 6.0; width: parent.u * 1.1; height: parent.u * 1.1; color: Qt.lighter(Theme.secondaryDeep, 1.18) }
        // Grass top turf
        Rectangle {
            x: parent.u * 0.5; y: parent.u * 0.5
            width: parent.width - parent.u; height: parent.u * 2.2
            color: Theme.success
        }
        // Jagged turf overhang pixels
        Rectangle { x: parent.u * 0.5; y: parent.u * 2.5; width: parent.u * 1.3; height: parent.u * 1.1; color: Theme.success }
        Rectangle { x: parent.u * 3.0; y: parent.u * 2.5; width: parent.u * 1.4; height: parent.u * 0.9; color: Theme.success }
        Rectangle { x: parent.u * 5.6; y: parent.u * 2.5; width: parent.u * 1.9; height: parent.u * 1.2; color: Theme.successDeep }
        // Top highlight glint
        Rectangle { x: parent.u * 0.5; y: parent.u * 0.5; width: parent.width - parent.u; height: parent.u * 0.6; color: Qt.lighter(Theme.success, 1.35) }
    }

    // Jukebox Music Disc ("Cat" / "C418" emerald center!)
    Item {
        id: discWrap
        visible: root.kind === "disc"
        anchors.fill: parent

        RotationAnimation on rotation {
            running: root.kind === "disc" && root.spinning && !Config.reducedMotion
            from: 0; to: 360; duration: 4200; loops: Animation.Infinite
        }

        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.9
            height: parent.height * 0.64
            radius: height / 2
            color: Theme.borderStrong
            Rectangle {
                anchors.centerIn: parent
                width: parent.width - 4
                height: parent.height - 4
                radius: height / 2
                color: Theme.track
            }
            // Grooves highlight
            Rectangle {
                anchors.centerIn: parent
                width: parent.width * 0.72
                height: parent.height * 0.62
                radius: height / 2
                color: "transparent"
                border.color: Qt.alpha(Theme.white, 0.16)
                border.width: 1
            }
            // Iconic green label center
            Rectangle {
                anchors.centerIn: parent
                width: parent.width * 0.34
                height: parent.height * 0.38
                radius: height / 2
                color: Theme.success
                Rectangle {
                    anchors.centerIn: parent
                    width: Math.max(2, parent.width * 0.34)
                    height: Math.max(2, parent.height * 0.34)
                    radius: height / 2
                    color: Theme.borderStrong
                }
            }
        }
    }
}
