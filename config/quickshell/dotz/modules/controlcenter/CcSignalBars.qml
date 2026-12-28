import QtQuick
import qs.theme

// Crisp 4-bar GPU Rectangle Wi-Fi signal strength indicator (zero font tofu).
Row {
    id: bars
    property int signalPct: 0
    property color activeColor: Theme.cyan
    property color idleColor: Theme.track
    spacing: 2
    implicitWidth: 18
    implicitHeight: 14

    readonly property int level: {
        if (signalPct >= 75) return 4
        if (signalPct >= 50) return 3
        if (signalPct >= 25) return 2
        if (signalPct > 0) return 1
        return 0
    }

    Repeater {
        model: 4
        Rectangle {
            required property int index
            anchors.bottom: parent.bottom
            width: 3
            height: 4 + index * 3
            color: (index < bars.level) ? bars.activeColor : bars.idleColor
        }
    }
}
