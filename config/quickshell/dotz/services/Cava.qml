pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Real-time audio spectrum reader powered by /usr/bin/cava in raw ASCII mode.
// Zero per-frame array/string allocations: mutates pre-allocated buffers in place
// and bumps frameCounter so 60 FPS playback keeps RAM flat.
Singleton {
    id: root

    property bool active: false
    property bool depthActive: false
    readonly property bool shouldRun: (active || depthActive) && !ShellState.locked && !(Compositor.focusedFullscreen && !ShellState.panel && !Depth.editMode)

    property int barCount: 28
    readonly property int rawBinCount: 48

    property int engineFramerate: 60
    property string engineSource: "auto"
    property bool engineAutosens: true
    property int engineSensitivity: 100
    property int engineIntegral: 48
    property int engineGravity: 140
    property int engineNoiseReduction: 60
    property string engineChannels: "stereo"

    property var _rawBuf: {
        const arr = new Array(48)
        for (let i = 0; i < 48; i++) arr[i] = 0
        return arr
    }
    property var _legacyBuf: {
        const arr = new Array(28)
        for (let i = 0; i < 28; i++) arr[i] = 0
        return arr
    }

    property var values: _legacyBuf
    property var rawValues: _rawBuf
    property bool running: proc.running
    property bool available: true
    property int frameCounter: 0
    property bool hasSignal: false
    property int _silentTicks: 0
    property double _lastFrameMs: 0

    property int _crashCount: 0
    property double _lastStartMs: 0

    readonly property string configPath: ((Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/dotz-cava.conf")
    readonly property string configContent:
        "[general]\n" +
        "bars = " + root.rawBinCount + "\n" +
        "framerate = " + Math.max(15, Math.min(120, root.engineFramerate)) + "\n" +
        "sleep_timer = 0\n" +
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
            root._crashCount = 0
            root.writeConfig()
            startDelay.restart()
        } else {
            restartDebounce.stop()
            startDelay.stop()
            crashRetry.stop()
            root._crashCount = 0
            proc.running = false
            root._zeroBuffers(false)
        }
    }

    function _zeroBuffers(onlyIfNonZero) {
        let changed = false
        for (let i = 0; i < root._rawBuf.length; i++) {
            if (root._rawBuf[i] !== 0) { root._rawBuf[i] = 0; changed = true }
        }
        for (let j = 0; j < root._legacyBuf.length; j++) {
            if (root._legacyBuf[j] !== 0) { root._legacyBuf[j] = 0; changed = true }
        }
        root.hasSignal = false
        root._silentTicks = 0
        root._lastFrameMs = 0
        if (!onlyIfNonZero || changed) root.frameCounter++
    }

    // When PipeWire suspends the monitor stream on pause/stop, cava stops emitting
    // lines completely. Smoothly decay any leftover bars at 60 FPS instead of lagging
    // or freezing mid-air; stops automatically (0% idle CPU) once silent.
    Timer {
        id: silenceWatch
        interval: 16
        repeat: true
        running: root.shouldRun && root.hasSignal
        property double _lastTickMs: 0
        onRunningChanged: _lastTickMs = running ? Date.now() : 0
        onTriggered: {
            const now = Date.now()
            if (now - root._lastFrameMs < 70) {
                _lastTickMs = now
                return
            }
            const dt = Math.max(8, Math.min(48, now - (_lastTickMs || (now - 16))))
            _lastTickMs = now
            const decay = Math.pow(0.84, dt / 16.6)
            let anyLeft = false
            const raw = root._rawBuf
            const leg = root._legacyBuf
            for (let i = 0; i < raw.length; i++) {
                const nv = raw[i] * decay
                if (nv < 0.015) raw[i] = 0
                else { raw[i] = nv; anyLeft = true }
            }
            for (let j = 0; j < leg.length; j++) {
                const nv = leg[j] * decay
                if (nv < 0.015) leg[j] = 0
                else { leg[j] = nv; anyLeft = true }
            }
            if (!anyLeft) {
                root.hasSignal = false
                root._silentTicks = 0
            }
            root.frameCounter++
        }
    }

    Timer {
        id: startDelay
        interval: 220
        onTriggered: {
            if (root.shouldRun && !proc.running) {
                root._lastStartMs = Date.now()
                proc.running = true
            }
        }
    }

    Timer {
        id: crashRetry
        interval: 1000
        onTriggered: {
            if (root.shouldRun && root.available && !proc.running) {
                root.writeConfig()
                startDelay.restart()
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
                const len = line.length
                const rn = root.rawBinCount
                const raw = root._rawBuf
                let maxVal = 0
                let pos = 0
                let dirty = false

                for (let i = 0; i < rn; i++) {
                    let nv = 0
                    if (pos < len) {
                        let acc = 0
                        let hasDigit = false
                        while (pos < len) {
                            const c = line.charCodeAt(pos++)
                            if (c === 59) break
                            if (c >= 48 && c <= 57) {
                                acc = acc * 10 + (c - 48)
                                hasDigit = true
                            }
                        }
                        if (hasDigit) nv = acc >= 100 ? 1.0 : (acc * 0.01)
                    }
                    if (nv !== raw[i]) {
                        raw[i] = nv
                        dirty = true
                    }
                    if (nv > maxVal) maxVal = nv
                }

                if (maxVal <= 0.001) {
                    if (root._silentTicks >= 8) {
                        root._zeroBuffers(true)
                        return
                    }
                    root._silentTicks++
                } else {
                    root._silentTicks = 0
                    root._lastFrameMs = Date.now()
                    root.hasSignal = true
                }

                if (!dirty) return

                if (root.active) {
                    const bn = root.barCount
                    const next = root._legacyBuf
                    for (let j = 0; j < bn; j++) {
                        const posIdx = (j / Math.max(1, bn - 1)) * (rn - 1)
                        const lo = Math.floor(posIdx)
                        const hi = Math.min(rn - 1, lo + 1)
                        const f = posIdx - lo
                        next[j] = raw[lo] * (1 - f) + raw[hi] * f
                    }
                }
                root.frameCounter++
            }
        }
        onExited: (code) => {
            if (code === 127) {
                root.available = false
                return
            }
            if (!root.shouldRun || !root.available) return
            // Auto-restart with bounded backoff on unexpected exit (e.g. PipeWire restart / suspend).
            const uptime = Date.now() - root._lastStartMs
            root._crashCount = uptime > 10000 ? 1 : (root._crashCount + 1)
            if (root._crashCount <= 6) {
                crashRetry.interval = Math.min(15000, 600 * Math.pow(2, root._crashCount - 1))
                crashRetry.restart()
            }
        }
    }
}
