pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Real-time audio spectrum reader powered by /usr/bin/cava in raw ASCII mode.
// Runs ONE lightweight shared 48-bin FFT engine whenever `active` (MediaView/Popup)
// OR `depthActive` (any enabled Desktop CAVA/Music-EQ widget) is true, so idle CPU is 0%.
// Each desktop CAVA widget applies its own independent DSP (smoothing, gravity,
// noise gate, frequency cutoffs, reverse, mirror, monstercat) on top of `rawValues`!
Singleton {
    id: root

    property bool active: false
    property bool depthActive: false
    readonly property bool shouldRun: active || depthActive

    // Public display count for legacy Bar/MediaView consumers
    property int barCount: 28
    // High-resolution raw FFT bin count fed to per-widget DSP processors
    readonly property int rawBinCount: 48

    // Configurable live cava engine parameters (restart-debounced!)
    // Runs at full silky 60 FPS whenever audio is active; drops to 0% repaints in silence!
    property int engineFramerate: 60
    property string engineSource: "auto"
    property bool engineAutosens: true
    property int engineSensitivity: 100
    property int engineIntegral: 48
    property int engineGravity: 140
    property int engineNoiseReduction: 60
    property string engineChannels: "stereo"   // "stereo" or "mono"

    property var values: {
        const arr = []
        for (let i = 0; i < 28; i++) arr.push(0)
        return arr
    }
    property var rawValues: {
        const arr = []
        for (let i = 0; i < 48; i++) arr.push(0)
        return arr
    }
    property bool running: proc.running
    property bool available: true
    property int frameCounter: 0
    property bool hasSignal: false
    property int _silentTicks: 0

    readonly property string configPath: "/tmp/dotz-cava.conf"
    readonly property string configContent:
        "[general]\n" +
        "bars = " + root.rawBinCount + "\n" +
        "framerate = " + Math.max(15, Math.min(120, root.engineFramerate)) + "\n" +
        "autosens = " + (root.engineAutosens ? 1 : 0) + "\n" +
        "sensitivity = " + Math.max(10, Math.min(500, root.engineSensitivity)) + "\n" +
        "[input]\n" +
        "method = pulse\n" +
        "source = " + (root.engineSource && root.engineSource.trim() ? root.engineSource.trim() : "auto") + "\n" +
        "[output]\n" +
        "method = raw\n" +
        "raw_target = /dev/stdout\n" +
        "data_format = ascii\n" +
        "ascii_max_range = 100\n" +
        "bar_delimiter = 59\n" +
        "channels = " + (root.engineChannels === "mono" ? "mono" : "stereo") + "\n" +
        "[smoothing]\n" +
        "integral = " + Math.max(0, Math.min(99, root.engineIntegral)) + "\n" +
        "gravity = " + Math.max(20, Math.min(400, root.engineGravity)) + "\n" +
        "noise_reduction = " + Math.max(0, Math.min(1, root.engineNoiseReduction / 100)).toFixed(2) + "\n"

    FileView {
        id: cfgFile
        path: root.configPath
        printErrors: false
    }

    function writeConfig() {
        try {
            cfgFile.setText(root.configContent)
        } catch (e) {}
    }

    function applyEngineSettings(opts) {
        if (!opts || typeof opts !== "object") return
        if (opts.framerate !== undefined) root.engineFramerate = Math.max(15, Math.min(120, Math.round(Number(opts.framerate))))
        if (opts.source !== undefined) root.engineSource = String(opts.source || "auto").trim() || "auto"
        if (opts.autosens !== undefined) root.engineAutosens = !!opts.autosens
        if (opts.sensitivity !== undefined) root.engineSensitivity = Math.max(10, Math.min(500, Math.round(Number(opts.sensitivity))))
        if (opts.integral !== undefined) root.engineIntegral = Math.max(0, Math.min(99, Math.round(Number(opts.integral))))
        if (opts.gravity !== undefined) root.engineGravity = Math.max(20, Math.min(400, Math.round(Number(opts.gravity))))
        if (opts.noiseReduction !== undefined) root.engineNoiseReduction = Math.max(0, Math.min(100, Math.round(Number(opts.noiseReduction))))
        if (opts.channels !== undefined) root.engineChannels = opts.channels === "mono" ? "mono" : "stereo"
        restartEngine()
    }

    function restartEngine() {
        if (!root.shouldRun) {
            root.writeConfig()
            return
        }
        restartDebounce.restart()
    }

    Timer {
        id: restartDebounce
        interval: 160
        onTriggered: {
            if (!root.shouldRun) return
            proc.running = false
            root.writeConfig()
            startDelay.restart()
        }
    }

    onShouldRunChanged: {
        if (shouldRun) {
            root.writeConfig()
            startDelay.restart()
        } else {
            restartDebounce.stop()
            startDelay.stop()
            proc.running = false
            const zero = new Array(root.barCount).fill(0)
            const zRaw = new Array(root.rawBinCount).fill(0)
            root.values = zero
            root.rawValues = zRaw
            root.frameCounter++
        }
    }

    Timer {
        id: startDelay
        interval: 200
        onTriggered: {
            if (root.shouldRun && !proc.running) {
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
                const rn = root.rawBinCount
                let maxVal = 0
                const raw = new Array(rn)
                for (let i = 0; i < rn; i++) {
                    const v = i < parts.length ? parseInt(parts[i], 10) : 0
                    const nv = isNaN(v) ? 0 : Math.max(0, Math.min(1, v / 100))
                    raw[i] = nv
                    if (nv > maxVal) maxVal = nv
                }

                // Silence gate: wait 18 quiet frames (~300ms at 60 FPS) so even soft
                // notes & full gravity falloff animate smoothly, then idle at 0% CPU!
                if (maxVal <= 0.001) {
                    if (root._silentTicks >= 18) {
                        root.hasSignal = false
                        return
                    }
                    root._silentTicks++
                } else {
                    root._silentTicks = 0
                    root.hasSignal = true
                }

                root.rawValues = raw

                // Downsample smoothly to 28 legacy bars only when MediaView/Popup needs them
                if (root.active) {
                    const bn = root.barCount
                    const next = new Array(bn)
                    for (let j = 0; j < bn; j++) {
                        const pos = (j / Math.max(1, bn - 1)) * (rn - 1)
                        const lo = Math.floor(pos)
                        const hi = Math.min(rn - 1, lo + 1)
                        const f = pos - lo
                        next[j] = raw[lo] * (1 - f) + raw[hi] * f
                    }
                    root.values = next
                }
                root.frameCounter++
            }
        }
        onExited: (code) => {
            if (code === 127) root.available = false
        }
    }
}
