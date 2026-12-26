pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.theme

// Full PipeWire audio controller (output + >100% boost + microphone input +
// output/input device switching + per-app playback stream mixer).
Singleton {
    id: root

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: sink ? sink.audio : null
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var sourceAudio: source ? source.audio : null

    readonly property bool boostEnabled: !!Config.get("audio.boostEnabled", false)
    readonly property real maxVolume: boostEnabled ? 1.5 : 1.0

    // Reactive device & per-app stream lists from PipeWire
    readonly property var allNodes: Pipewire.nodes ? Pipewire.nodes.values : []
    readonly property var sinks: allNodes.filter(n => n && n.isSink && !n.isStream)
    readonly property var sources: allNodes.filter(n => n && !n.isSink && !n.isStream && n.audio)
    readonly property var appStreams: allNodes.filter(n => n && n.isStream && n.audio)

    // Keep active defaults + app streams tracked so their audio objects stay ready.
    PwObjectTracker {
        objects: {
            const list = []
            if (root.sink) list.push(root.sink)
            if (root.source) list.push(root.source)
            for (let i = 0; i < root.appStreams.length; i++) list.push(root.appStreams[i])
            return list
        }
    }

    // Default output sink
    readonly property bool available: sink !== null && audio !== null
    readonly property bool ready: available && sink.ready === true
    readonly property real volume: audio ? audio.volume : 0
    readonly property bool muted: audio ? audio.muted : false
    readonly property real shown: muted ? 0 : volume
    readonly property string sinkName: sink ? String(sink.description || sink.nickname || sink.name || "Output") : ""

    // Default microphone source
    readonly property bool micAvailable: source !== null && sourceAudio !== null
    readonly property bool micReady: micAvailable && source.ready === true
    readonly property real micVolume: sourceAudio ? sourceAudio.volume : 0
    readonly property bool micMuted: sourceAudio ? sourceAudio.muted : false
    readonly property string sourceName: source ? String(source.description || source.nickname || source.name || "Microphone") : ""

    function setBoostEnabled(on) {
        Config.setValue("audio.boostEnabled", !!on)
        if (!on && audio && audio.volume > 1.0) audio.volume = 1.0
    }

    function setVolume(v) {
        if (audio)
            audio.volume = Math.max(0, Math.min(root.maxVolume, v))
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

    function setMicVolume(v) {
        if (sourceAudio)
            sourceAudio.volume = Math.max(0, Math.min(1.0, v))
    }

    function setMicMuted(m) {
        if (sourceAudio)
            sourceAudio.muted = m
    }

    function toggleMicMute() {
        if (sourceAudio)
            sourceAudio.muted = !sourceAudio.muted
    }

    function setDefaultSink(node) {
        if (!node) return
        Pipewire.preferredDefaultAudioSink = node
    }

    function setDefaultSource(node) {
        if (!node) return
        Pipewire.preferredDefaultAudioSource = node
    }

    function setAppVolume(node, v) {
        if (node && node.audio)
            node.audio.volume = Math.max(0, Math.min(root.maxVolume, v))
    }

    function toggleAppMute(node) {
        if (node && node.audio)
            node.audio.muted = !node.audio.muted
    }

    function nodeLabel(node) {
        if (!node) return ""
        const props = node.properties || ({})
        return String(props["application.name"] || node.description || node.nickname || node.name || "Audio")
    }
}
