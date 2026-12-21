import QtQuick
import qs.theme

// Sharp inner card: solid pure black right-leaning slanted bar with optional
// crimson under-bar and generous padding. Unclipped for 3D cutout headers.
Slant {
    id: root

    property real padding: 18

    slant: Theme.slantCard
    fill: Theme.cardInk
    borderColor: Theme.ink
    borderWidth: 0
    shadowX: 6
    shadowY: 6
    shadowColor: Theme.crimson
    shadowVisible: false
    padLeft: root.padding
    padRight: root.padding
    padTop: root.padding
    padBottom: root.padding
}
