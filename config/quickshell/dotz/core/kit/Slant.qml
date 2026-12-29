import QtQuick
import QtQuick.Shapes
import qs.theme

// Authentic Sonic Mania slanted bar: right-leaning parallelogram (/) with sharp
// corners, flat fill, crisp border, and a solid parallel offset under-bar
// (e.g. #C80800 crimson on active/hovered menu items).
// Content is NOT clipped so 3D cutout text can pop cleanly above the top edge.
Item {
    id: root

    property real slant: Theme.slant
    property color fill: Theme.cardInk
    property color borderColor: Theme.ink
    property real borderWidth: 0
    property color shadowColor: Theme.crimson
    property real shadowX: Theme.shadowOffset
    property real shadowY: Theme.shadowOffset
    property bool shadowVisible: false
    property real lift: 0
    property real padLeft: 0
    property real padRight: 0
    property real padTop: 0
    property real padBottom: 0
    default property alias content: contentItem.data

    readonly property real s: Theme.chromeIsSlanted ? Math.min(slant, Math.max(0, width * 0.45)) : 0

    Behavior on lift {
        NumberAnimation { duration: 95; easing.type: Easing.OutCubic }
    }

    // Parallel offset under-bar (lazy-loaded strictly when visible!)
    Loader {
        active: root.shadowVisible && Theme.chromeHasHardShadow
        sourceComponent: Shape {
            width: root.width + Math.abs(root.shadowX)
            height: root.height + Math.abs(root.shadowY)
            ShapePath {
                fillColor: root.shadowColor
                strokeWidth: 0
                startX: root.shadowX + root.s
                startY: root.shadowY
                PathLine { x: root.shadowX + root.width; y: root.shadowY }
                PathLine { x: root.shadowX + Math.max(0, root.width - root.s); y: root.shadowY + root.height }
                PathLine { x: root.shadowX; y: root.shadowY + root.height }
                PathLine { x: root.shadowX + root.s; y: root.shadowY }
            }
        }
    }

    // Active face (lazy-loads ONLY the active chrome surface instead of both!)
    Loader {
        sourceComponent: Theme.chromeIsSlanted ? slantFaceComp : rectFaceComp
    }

    Component {
        id: rectFaceComp
        Rectangle {
            width: root.width
            height: root.height
            radius: Theme.chrome.radius
            color: root.fill
            border.color: Theme.chromeIsBevel ? Theme.outline : root.borderColor
            border.width: Theme.chromeIsBevel ? Theme.chromeFrameBorder : root.borderWidth
            Rectangle { visible: Theme.chromeIsBevel; x: 2; y: 2; width: Math.max(0, parent.width - 4); height: 2; color: Theme.chromeBevelLight; opacity: 0.78 }
            Rectangle { visible: Theme.chromeIsBevel; x: 2; y: 2; width: 2; height: Math.max(0, parent.height - 4); color: Theme.chromeBevelLight; opacity: 0.78 }
            Rectangle { visible: Theme.chromeIsBevel; x: 2; y: Math.max(2, parent.height - 4); width: Math.max(0, parent.width - 4); height: 2; color: Theme.chromeBevelDark; opacity: 0.85 }
            Rectangle { visible: Theme.chromeIsBevel; x: Math.max(2, parent.width - 4); y: 2; width: 2; height: Math.max(0, parent.height - 4); color: Theme.chromeBevelDark; opacity: 0.85 }
        }
    }

    Component {
        id: slantFaceComp
        Shape {
            x: -root.lift
            y: -root.lift
            width: root.width
            height: root.height
            ShapePath {
                fillColor: root.fill
                strokeColor: root.borderColor
                strokeWidth: root.borderWidth
                joinStyle: ShapePath.MiterJoin
                startX: root.s + root.borderWidth * 0.4
                startY: root.borderWidth / 2
                PathLine { x: root.width - root.borderWidth / 2; y: root.borderWidth / 2 }
                PathLine { x: Math.max(root.borderWidth / 2, root.width - root.s - root.borderWidth * 0.4); y: root.height - root.borderWidth / 2 }
                PathLine { x: root.borderWidth / 2; y: root.height - root.borderWidth / 2 }
                PathLine { x: root.s + root.borderWidth * 0.4; y: root.borderWidth / 2 }
            }
        }
    }

    // Unclipped content container so 3D cutout letters can protrude cleanly
    Item {
        id: contentItem
        x: -root.lift + root.padLeft + root.s * 0.5 + root.borderWidth
        y: -root.lift + root.padTop + root.borderWidth
        width: Math.max(0, root.width - root.padLeft - root.padRight - root.s - root.borderWidth * 2)
        height: Math.max(0, root.height - root.padTop - root.padBottom - root.borderWidth * 2)
    }
}
