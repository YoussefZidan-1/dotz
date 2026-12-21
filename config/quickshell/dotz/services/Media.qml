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
    readonly property var player: {
        const list = players
        for (let i = 0; i < list.length; i++) {
            if (list[i].isPlaying && list[i].canControl)
                return list[i]
        }
        for (let j = 0; j < list.length; j++) {
            if (list[j].canControl)
                return list[j]
        }
        return list.length > 0 ? list[0] : null
    }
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
    readonly property bool canSeek: hasPlayer && length > 0

    // Optimistic seek override prevents snap-back while MPRIS catches up
    property bool seekHold: false
    property real seekTarget: 0
    property int tick: 0

    readonly property real position: {
        void tick
        if (seekHold) return seekTarget
        return player ? player.position : 0
    }
    readonly property real progress: length > 0 ? Math.max(0, Math.min(1, position / length)) : 0

    Timer {
        interval: 500
        repeat: true
        running: root.playing
        onTriggered: root.tick++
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

    function previewSeek(frac) {
        if (!hasPlayer || length <= 0) return
        const f = Math.max(0, Math.min(1, frac))
        seekTarget = f * length
        seekHold = true
        seekHoldTimer.restart()
    }

    function seekFraction(frac) {
        if (!player || length <= 0) return
        const f = Math.max(0, Math.min(1, frac))
        const target = Math.max(0, Math.min(length, f * length))
        const current = player.position || 0
        const delta = target - current

        seekTarget = target
        seekHold = true
        seekHoldTimer.restart()

        // 1) Try native MPRIS relative seek / position assignment
        try {
            if (typeof player.seek === "function") {
                player.seek(delta)
            }
        } catch (e) {}

        try {
            player.position = target
        } catch (e2) {}

        // 2) Fallback via playerctl (absolute position first; also handles relative delta players)
        const secStr = target.toFixed(1)
        const pName = player.dbusName ? player.dbusName.replace(/^org\.mpris\.MediaPlayer2\./, "") : ""
        if (pName.length > 0) {
            Quickshell.execDetached(["playerctl", "-p", pName, "position", secStr])
        } else {
            Quickshell.execDetached(["playerctl", "position", secStr])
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
