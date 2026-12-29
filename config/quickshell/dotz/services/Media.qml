pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// Active media player (MPRIS via Quickshell). Prefers the playing player.
// Adds live position tick, instant optimistic seek preview, and multi-backend
// seeking (MPRIS position, MPRIS relative seek, and playerctl fallback) so
// clicking or dragging the time bar works across Spotify, SimpMusic, mpv, etc.
Singleton {
    id: root

    readonly property var players: Mpris.players ? Mpris.players.values : []
    property string selectedPlayerKey: ""
    function _playerKey(p) {
        if (!p) return ""
        return String(p.dbusName || p.identity || "")
    }
    readonly property var player: {
        const list = players
        if (list.length === 0) return null
        if (root.selectedPlayerKey.length > 0) {
            for (let k = 0; k < list.length; k++) {
                if (root._playerKey(list[k]) === root.selectedPlayerKey) return list[k]
            }
        }
        for (let i = 0; i < list.length; i++) {
            if (list[i].isPlaying && list[i].canControl)
                return list[i]
        }
        for (let j = 0; j < list.length; j++) {
            if (list[j].canControl)
                return list[j]
        }
        return list[0]
    }
    readonly property int playerCount: players.length
    readonly property bool shuffleSupported: !!(player && player.shuffleSupported)
    readonly property bool shuffle: !!(player && player.shuffle)
    readonly property bool loopSupported: !!(player && player.loopSupported)
    readonly property int loopState: player ? Number(player.loopState || 0) : 0
    readonly property string loopLabel: loopState === MprisLoopState.Track ? "ONE" : (loopState === MprisLoopState.Playlist ? "ALL" : "OFF")
    readonly property bool hasPlayer: player !== null
    readonly property bool playing: player ? player.isPlaying : false
    readonly property string title: player && player.trackTitle ? player.trackTitle : ""
    readonly property string artist: player && player.trackArtist ? player.trackArtist : ""
    readonly property string album: player && player.trackAlbum ? player.trackAlbum : ""
    readonly property string artUrl: player && player.trackArtUrl ? player.trackArtUrl : ""
    readonly property string source: player && player.identity ? player.identity : ""
    readonly property real length: player ? player.length : 0
    readonly property bool canNext: player ? player.canGoNext : false
    readonly property bool canPrevious: player ? player.canGoPrevious : false

    // Detect players with missing OR frozen MPRIS timeline (e.g. SimpMusic reporting
    // position ~0.000008 forever while playing!).
    property real _lastPos: -1
    property int _stuckTicks: 0
    property string _lastTrackKey: ""
    readonly property string trackKey: (source + "|" + title + "|" + artist)
    readonly property bool positionStuck: playing && _stuckTicks >= 2 && position < 0.05
    readonly property bool hasTimeline: hasPlayer && length > 0 && !isNaN(length) && !positionStuck
    readonly property bool canSeek: hasTimeline

    // Optimistic seek override prevents snap-back while MPRIS catches up
    property bool seekHold: false
    property real seekTarget: 0
    property int tick: 0

    readonly property real position: {
        void tick
        if (seekHold) return seekTarget
        return player ? player.position : 0
    }
    readonly property real progress: hasTimeline ? Math.max(0, Math.min(1, position / length)) : 0

    onTrackKeyChanged: {
        root._lastPos = -1
        root._stuckTicks = 0
    }
    onPlayingChanged: {
        if (!playing) root._stuckTicks = 0
    }

    property int timelineConsumers: 0
    readonly property bool _timelineVisible: root.timelineConsumers > 0
        || ShellState.panel === "mediaPopup"
        || ShellState.panel === "dashboard"
        || ShellState.panel === "controlCenter"

    Timer {
        interval: 1000
        repeat: true
        running: root.playing && (root._timelineVisible || root._stuckTicks < 2)
        onTriggered: {
            root.tick++
            const p = root.player ? Number(root.player.position || 0) : 0
            if (p < 0.05 && Math.abs(p - root._lastPos) < 0.01) {
                root._stuckTicks = Math.min(10, root._stuckTicks + 1)
            } else if (p > 0.05 && Math.abs(p - root._lastPos) > 0.01) {
                root._stuckTicks = 0
            }
            root._lastPos = p
        }
    }

    Timer {
        id: seekHoldTimer
        interval: 750
        onTriggered: {
            root.seekHold = false
            root.tick++
        }
    }

    function toggle() {
        if (player && player.canTogglePlaying)
            player.togglePlaying()
    }

    function next() {
        seekHold = false
        if (player && player.canGoNext)
            player.next()
    }

    function previous() {
        seekHold = false
        if (player && player.canGoPrevious)
            player.previous()
    }

    function selectPlayer(index) {
        if (index < 0 || index >= players.length) {
            root.selectedPlayerKey = ""
            return
        }
        root.selectedPlayerKey = root._playerKey(players[index])
        root.seekHold = false
        root.tick++
    }

    function nextPlayer() {
        if (players.length <= 1) return
        const cur = players.indexOf(player)
        const nextIdx = (cur + 1) % players.length
        root.selectPlayer(nextIdx)
    }

    function toggleShuffle() {
        if (player && player.shuffleSupported) {
            player.shuffle = !player.shuffle
        }
    }

    function cycleLoop() {
        if (!player || !player.loopSupported) return
        if (player.loopState === MprisLoopState.None) player.loopState = MprisLoopState.Playlist
        else if (player.loopState === MprisLoopState.Playlist) player.loopState = MprisLoopState.Track
        else player.loopState = MprisLoopState.None
    }

    onPlayersChanged: {
        if (root.selectedPlayerKey.length === 0) return
        for (let i = 0; i < root.players.length; i++) {
            if (root._playerKey(root.players[i]) === root.selectedPlayerKey) return
        }
        root.selectedPlayerKey = ""
    }

    function previewSeek(frac) {
        if (!hasPlayer || !player.canSeek || length <= 0) return
        const f = Math.max(0, Math.min(1, frac))
        seekTarget = f * length
        seekHold = true
        seekHoldTimer.restart()
    }

    function cancelSeekHold() {
        seekHoldTimer.stop()
        root.seekHold = false
        root.tick++
    }

    function seekFraction(frac) {
        if (!player || !player.canSeek || length <= 0) return
        const f = Math.max(0, Math.min(1, frac))
        const target = Math.max(0, Math.min(length, f * length))
        const current = player.position || 0
        const delta = target - current

        seekTarget = target
        seekHold = true
        seekHoldTimer.restart()

        // Fire a SINGLE seek backend to avoid double-seeking on sensitive players.
        let dispatched = false
        try {
            if (typeof player.seek === "function") {
                player.seek(delta)
                dispatched = true
            }
        } catch (e) {}

        if (!dispatched) {
            try {
                player.position = target
                dispatched = true
            } catch (e2) {}
        }

        if (!dispatched) {
            const secStr = target.toFixed(1)
            const pName = player.dbusName ? player.dbusName.replace(/^org\.mpris\.MediaPlayer2\./, "") : ""
            if (pName.length > 0) {
                Quickshell.execDetached(["playerctl", "-p", pName, "position", secStr])
            } else {
                Quickshell.execDetached(["playerctl", "position", secStr])
            }
        }
        root.tick++
    }

    function clockText(seconds) {
        const s = Math.max(0, Math.floor(seconds || 0))
        const m = Math.floor(s / 60)
        const r = s % 60
        return m + ":" + (r < 10 ? "0" + r : r)
    }
}
