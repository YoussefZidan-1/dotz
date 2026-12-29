import QtQuick
import qs.theme

// Authentic Minecraft 10-icon pixel HUD meter (zero Canvas, zero hardcoded hexes!).
// Supports kind: "heart" (health/battery) | "armor" (RAM free) | "xp" (charge orb).
Item {
    id: root

    property real value: 1.0          // 0..1
    property string kind: "heart"     // "heart" | "armor"
    property color fillColor: kind === "heart" ? Theme.danger : Theme.info
    property color highlightColor: Qt.lighter(fillColor, 1.38)
    property color emptyColor: Theme.bgAlt
    property int iconCount: 10
    property int iconSize: 10
    property int iconGap: 1
    property bool pulseLow: false

    implicitWidth: root.iconCount * root.iconSize + (root.iconCount - 1) * root.iconGap
    implicitHeight: root.iconSize

    readonly property real halfSteps: Math.round(Math.max(0, Math.min(1, root.value)) * root.iconCount * 2)

    SequentialAnimation on opacity {
        running: root.pulseLow && !Config.reducedMotion
        loops: Animation.Infinite
        NumberAnimation { from: 1.0; to: 0.45; duration: 420; easing.type: Easing.InOutSine }
        NumberAnimation { from: 0.45; to: 1.0; duration: 420; easing.type: Easing.InOutSine }
        onRunningChanged: if (!running) root.opacity = 1.0
    }

    Row {
        anchors.fill: parent
        spacing: root.iconGap

        Repeater {
            model: root.iconCount
            Item {
                id: cell
                required property int index
                readonly property int fillState: {
                    const full = (index + 1) * 2
                    const half = full - 1
                    if (root.halfSteps >= full) return 2
                    if (root.halfSteps >= half) return 1
                    return 0
                }
                width: root.iconSize
                height: root.iconSize

                // Pixel HEART silhouette (9x9 grid feel scaled cleanly to iconSize)
                Item {
                    visible: root.kind === "heart"
                    anchors.fill: parent

                    // Dark outline base
                    Rectangle { x: 1; y: 1; width: 3; height: 4; color: Theme.borderStrong }
                    Rectangle { x: 5; y: 1; width: 3; height: 4; color: Theme.borderStrong }
                    Rectangle { x: 0; y: 2; width: 9; height: 3; color: Theme.borderStrong }
                    Rectangle { x: 1; y: 5; width: 7; height: 2; color: Theme.borderStrong }
                    Rectangle { x: 2; y: 7; width: 5; height: 1; color: Theme.borderStrong }
                    Rectangle { x: 3; y: 8; width: 3; height: 1; color: Theme.borderStrong }
                    Rectangle { x: 4; y: 9; width: 1; height: 1; color: Theme.borderStrong }

                    // Empty inner cavity
                    Rectangle { x: 1; y: 2; width: 3; height: 3; color: root.emptyColor }
                    Rectangle { x: 5; y: 2; width: 3; height: 3; color: root.emptyColor }
                    Rectangle { x: 2; y: 3; width: 5; height: 3; color: root.emptyColor }
                    Rectangle { x: 3; y: 6; width: 3; height: 1; color: root.emptyColor }
                    Rectangle { x: 4; y: 7; width: 1; height: 1; color: root.emptyColor }

                    // Left half fill (half OR full heart)
                    Item {
                        visible: cell.fillState >= 1
                        anchors.fill: parent
                        Rectangle { x: 1; y: 2; width: 3; height: 3; color: root.fillColor }
                        Rectangle { x: 2; y: 5; width: 2; height: 2; color: root.fillColor }
                        Rectangle { x: 3; y: 7; width: 1; height: 1; color: root.fillColor }
                        Rectangle { x: 4; y: 3; width: 1; height: 5; color: root.fillColor }
                        // Iconic white/pink top-left pixel glint
                        Rectangle { x: 2; y: 2; width: 1; height: 1; color: root.highlightColor }
                    }

                    // Right half fill (full heart only)
                    Item {
                        visible: cell.fillState >= 2
                        anchors.fill: parent
                        Rectangle { x: 5; y: 2; width: 3; height: 3; color: root.fillColor }
                        Rectangle { x: 5; y: 5; width: 2; height: 2; color: root.fillColor }
                        Rectangle { x: 5; y: 7; width: 1; height: 1; color: root.fillColor }
                    }
                }

                // Pixel ARMOR / SHIELD silhouette (for RAM free!)
                Item {
                    visible: root.kind === "armor"
                    anchors.fill: parent

                    // Dark outline
                    Rectangle { x: 1; y: 1; width: 3; height: 3; color: Theme.borderStrong }
                    Rectangle { x: 5; y: 1; width: 3; height: 3; color: Theme.borderStrong }
                    Rectangle { x: 0; y: 2; width: 9; height: 4; color: Theme.borderStrong }
                    Rectangle { x: 1; y: 6; width: 7; height: 2; color: Theme.borderStrong }
                    Rectangle { x: 2; y: 8; width: 5; height: 1; color: Theme.borderStrong }
                    Rectangle { x: 4; y: 9; width: 1; height: 1; color: Theme.borderStrong }

                    // Empty inner cavity
                    Rectangle { x: 1; y: 2; width: 7; height: 4; color: root.emptyColor }
                    Rectangle { x: 2; y: 6; width: 5; height: 2; color: root.emptyColor }
                    Rectangle { x: 3; y: 8; width: 3; height: 1; color: root.emptyColor }

                    // Left half fill
                    Item {
                        visible: cell.fillState >= 1
                        anchors.fill: parent
                        Rectangle { x: 1; y: 2; width: 3; height: 4; color: root.fillColor }
                        Rectangle { x: 2; y: 6; width: 2; height: 2; color: root.fillColor }
                        Rectangle { x: 4; y: 3; width: 1; height: 5; color: root.fillColor }
                        Rectangle { x: 2; y: 2; width: 2; height: 1; color: root.highlightColor }
                    }

                    // Right half fill
                    Item {
                        visible: cell.fillState >= 2
                        anchors.fill: parent
                        Rectangle { x: 5; y: 2; width: 3; height: 4; color: root.fillColor }
                        Rectangle { x: 5; y: 6; width: 2; height: 2; color: root.fillColor }
                        Rectangle { x: 6; y: 2; width: 1; height: 1; color: root.highlightColor }
                    }
                }
            }
        }
    }
}
