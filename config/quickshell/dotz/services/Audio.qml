pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// Default audio output (PipeWire via Quickshell).
Singleton {
    id: root

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: sink ? sink.audio : null

    // Keep the default sink tracked so its audio object becomes ready.
    PwObjectTracker {
        objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : []
    }
    readonly property bool available: sink !== null && audio !== null
    readonly property bool ready: available && sink.ready === true
    readonly property real volume: audio ? audio.volume : 0
    readonly property bool muted: audio ? audio.muted : false
    readonly property real shown: muted ? 0 : volume

    function setVolume(v) {
        if (audio)
            audio.volume = Math.max(0, Math.min(1, v))
    }

    function nudge(delta) {
        if (audio)
            setVolume(volume + delta)
    }

    function setMuted(m) {
        if (audio)
            audio.muted = m
    }

    function toggleMute() {
        if (audio)
            audio.muted = !audio.muted
    }
}
