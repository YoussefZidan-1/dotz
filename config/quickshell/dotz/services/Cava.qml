pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Real-time audio spectrum reader powered by /usr/bin/cava in raw ASCII mode.
// Only runs cava when `active` is true (e.g., while the Media window is open)
// so idle CPU usage stays at 0%.
Singleton {
    id: root

    property bool active: false
    property int barCount: 28
    property var values: {
        const arr = []
        for (let i = 0; i < 28; i++) arr.push(0)
        return arr
    }
    property bool running: proc.running
    property bool available: true
    property int frameCounter: 0

    readonly property string configPath: "/tmp/dotz-cava.conf"
    readonly property string configContent:
        "[general]\n" +
        "bars = " + root.barCount + "\n" +
        "framerate = 45\n" +
        "autosens = 1\n" +
        "sensitivity = 100\n" +
        "[input]\n" +
        "method = pulse\n" +
        "source = auto\n" +
        "[output]\n" +
        "method = raw\n" +
        "raw_target = /dev/stdout\n" +
        "data_format = ascii\n" +
        "ascii_max_range = 100\n" +
        "bar_delimiter = 59\n" +
        "[smoothing]\n" +
        "integral = 72\n" +
        "gravity = 120\n"

    FileView {
        id: cfgFile
        path: root.configPath
        printErrors: false
    }

    onActiveChanged: {
        if (active) {
            try {
                cfgFile.setText(root.configContent)
            } catch (e) {}
            startDelay.restart()
        } else {
            startDelay.stop()
            proc.running = false
            // Reset bars smoothly to zero
            const zero = []
            for (let i = 0; i < root.barCount; i++) zero.push(0)
            root.values = zero
            root.frameCounter++
        }
    }

    Timer {
        id: startDelay
        interval: 240
        onTriggered: {
            if (root.active && !proc.running) {
                proc.running = true
            }
        }
    }

    Process {
        id: proc
        command: ["cava", "-p", root.configPath]
        running: false
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: (line) => {
                if (!line) return
                const parts = line.trim().split(";")
                const n = root.barCount
                const next = new Array(n)
                for (let i = 0; i < n; i++) {
                    const v = i < parts.length ? parseInt(parts[i], 10) : 0
                    next[i] = isNaN(v) ? 0 : Math.max(0, Math.min(1, v / 100))
                }
                root.values = next
                root.frameCounter++
            }
        }
        onExited: (code) => {
            if (code === 127) root.available = false
        }
    }
}
