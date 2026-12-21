pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Screen brightness via brightnessctl and /sys/class/backlight.
// If brightnessctl or a backlight device is missing, "available" stays false.
Singleton {
    id: root

    property bool available: false
    property string device: ""
    property real max: 1
    property real current: 1
    property real percent: max > 0 ? Math.max(0, Math.min(1, current / max)) : 0

    Process {
        id: probe
        running: true
        command: ["sh", "-c", "command -v brightnessctl >/dev/null 2>&1 && brightnessctl -m 2>/dev/null | head -n 1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const line = this.text.trim()
                if (!line) return
                const parts = line.split(",")
                if (parts.length < 4) return
                const cur = parseFloat(parts[2])
                const mx = parseFloat(parts.length >= 5 ? parts[4] : parts[3])
                if (isNaN(cur) || isNaN(mx) || mx <= 0) return
                root.device = parts[0]
                root.current = cur
                root.max = mx
                root.available = true
                sysfs.path = "/sys/class/backlight/" + root.device + "/brightness"
            }
        }
    }

    FileView {
        id: sysfs
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const v = parseFloat(text())
            if (!isNaN(v) && root.max > 0)
                root.current = Math.min(v, root.max)
        }
    }

    function setPercent(p) {
        if (!available) return
        const clamped = Math.max(0.01, Math.min(1, p))
        const raw = Math.max(1, Math.round(clamped * max))
        current = raw
        Quickshell.execDetached(["brightnessctl", "-d", device, "set", String(raw)])
    }

    function refresh() {
        if (available) sysfs.reload()
    }
}
