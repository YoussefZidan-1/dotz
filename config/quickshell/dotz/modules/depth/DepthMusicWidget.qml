import QtQuick
import QtQuick.Shapes
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services
import "../../utils/depthPresets.js" as Presets

// Renders all 4 customizable Layer 2 Music Player widgets:
//   - music_card    : Slanted Sonic Mania Now Playing card
//   - music_vinyl   : Rotating vinyl disc + track info + mini EQ
//   - music_minimal : Giant floating 3D cutout song title behind depth art
//   - music_deck    : Compact hero deck with art + controls + live CAVA strip
Item {
    id: root

    required property var widget
    property real uiScale: 1.0
    property bool previewMode: false

    readonly property string wType: widget ? String(widget.type || "music_card") : "music_card"
    readonly property color col1: widget && widget.color ? widget.color : Theme.gold
    readonly property color col2: widget && widget.secondaryColor ? widget.secondaryColor : Theme.cyan
    readonly property color outCol: widget && widget.outlineColor ? widget.outlineColor : Theme.ink
    readonly property bool showArt: widget ? (widget.showArt !== false) : true
    readonly property bool showTitle: widget ? (widget.showTitle !== false) : true
    readonly property bool showArtist: widget ? (widget.showArtist !== false) : true
    readonly property bool showProgress: widget ? (widget.showProgress !== false) : true
    readonly property bool showControls: widget ? (widget.showControls !== false) : true
    readonly property bool showMiniEq: widget ? (widget.showMiniEq !== false) : true
    readonly property bool spinArt: widget ? (widget.spinArt !== false) : true
    readonly property string artShape: widget && widget.artShape ? String(widget.artShape) : (wType === "music_vinyl" ? "vinyl" : "square")
    readonly property real artSize: Math.round((widget && widget.artSize !== undefined ? Number(widget.artSize) : (wType === "music_vinyl" ? 104 : 74)) * uiScale)
    readonly property string fontFamily: {
        const s = widget ? widget.fontSlot : "display"
        if (s === "title") return Theme.titleFamily
        if (s === "logo") return Theme.logoFamily
        if (s === "mono") return Theme.monoFamily
        if (s === "zone") return Theme.zoneFamily
        return Theme.displayFamily
    }

    readonly property bool hasTimeline: previewMode || (Media.hasPlayer && Media.length > 0)
    readonly property string trackTitle: previewMode ? "STUDIOPOLIS ZONE ACT 1" : (Media.title || (Media.hasPlayer ? (Media.source || "LIVE STREAM") : "NO TRACK PLAYING"))
    readonly property string trackArtist: previewMode ? "Tee Lopes • Sonic Mania OST" : (Media.artist || (Media.hasPlayer ? (Media.playing ? "Live • No timeline info" : (Media.source || "Paused")) : "Open a music player"))
    readonly property real prog: previewMode ? 0.42 : Media.progress
    readonly property string artSrc: previewMode ? "" : (Media.artUrl || "")
    readonly property bool isPlaying: previewMode ? true : Media.playing

    // Reusable Album Art / Spinning Vinyl sub-component
    component ArtDisc: Item {
        width: root.artSize
        height: root.artSize
        visible: root.showArt

        // Rotating container (ONLY runs when actively playing and NOT in preview!)
        Item {
            id: spinWrap
            anchors.fill: parent
            RotationAnimator on rotation {
                running: root.spinArt && (root.artShape === "vinyl" || root.artShape === "circle") && root.isPlaying && !root.previewMode && root.visible
                from: 0; to: 360
                duration: 6000
                loops: Animation.Infinite
            }

            // Outer vinyl record body when artShape === "vinyl"
            Rectangle {
                visible: root.artShape === "vinyl"
                anchors.fill: parent
                radius: width / 2
                color: "#111116"
                border.color: root.col1
                border.width: 2

                // Concentric vinyl grooves
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.84; height: width; radius: width / 2
                    color: "transparent"; border.color: Qt.rgba(1, 1, 1, 0.14); border.width: 1
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.68; height: width; radius: width / 2
                    color: "transparent"; border.color: Qt.rgba(1, 1, 1, 0.10); border.width: 1
                }
            }

            // Album artwork face (clipped circle for vinyl/circle, rounded square otherwise)
            ClippingRectangle {
                anchors.centerIn: parent
                width: Math.round(root.artShape === "vinyl" ? parent.width * 0.54 : parent.width)
                height: width
                radius: Math.round(root.artShape === "square" ? 8 * root.uiScale : width / 2)
                color: Theme.blue
                border.color: root.artShape === "vinyl" ? "#FFFFFF" : root.col1
                border.width: 2

                Image {
                    anchors.fill: parent
                    source: root.artSrc
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    visible: status === Image.Ready
                }
                PixelIcon {
                    anchors.centerIn: parent
                    visible: root.artSrc.length === 0
                    kind: "note"
                    size: Math.round(parent.width * 0.58)
                    color: root.col1
                    accentColor: root.col2
                }
            }

            // Tiny vinyl spindle hole
            Rectangle {
                visible: root.artShape === "vinyl"
                anchors.centerIn: parent
                width: Math.max(6, Math.round(parent.width * 0.11))
                height: width; radius: width / 2
                color: Theme.ink
                border.color: root.col1
                border.width: 1.5
            }
        }
    }

    // Crisp geometric vector transport icons (no system emoji glyphs!)
    component ControlsRow: Row {
        spacing: Math.round(8 * root.uiScale)
        visible: root.showControls

        Rectangle {
            width: Math.round(28 * root.uiScale); height: width; radius: width / 2
            color: pM.containsMouse ? root.col1 : Qt.alpha(Theme.ink, 0.72)
            border.color: root.col1; border.width: 1.5
            Canvas {
                anchors.centerIn: parent
                width: Math.round(12 * root.uiScale); height: width
                readonly property color ic: pM.containsMouse ? Theme.ink : Theme.white
                onIcChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d"); ctx.reset(); ctx.fillStyle = ic
                    const w = width, h = height
                    ctx.fillRect(w * 0.10, h * 0.18, w * 0.16, h * 0.64)
                    ctx.beginPath(); ctx.moveTo(w * 0.88, h * 0.16); ctx.lineTo(w * 0.30, h * 0.50); ctx.lineTo(w * 0.88, h * 0.84); ctx.closePath(); ctx.fill()
                }
            }
            MouseArea { id: pM; anchors.fill: parent; enabled: !root.previewMode; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Media.previous() }
        }
        Rectangle {
            width: Math.round(32 * root.uiScale); height: width; radius: width / 2
            color: tM.containsMouse ? Theme.gold : root.col1
            border.color: Theme.ink; border.width: 2
            Canvas {
                anchors.centerIn: parent
                width: Math.round(13 * root.uiScale); height: width
                readonly property bool isP: root.isPlaying
                onIsPChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d"); ctx.reset(); ctx.fillStyle = Theme.ink
                    const w = width, h = height
                    if (isP) {
                        ctx.fillRect(w * 0.18, h * 0.14, w * 0.24, h * 0.72)
                        ctx.fillRect(w * 0.58, h * 0.14, w * 0.24, h * 0.72)
                    } else {
                        ctx.beginPath(); ctx.moveTo(w * 0.24, h * 0.12); ctx.lineTo(w * 0.88, h * 0.50); ctx.lineTo(w * 0.24, h * 0.88); ctx.closePath(); ctx.fill()
                    }
                }
            }
            MouseArea { id: tM; anchors.fill: parent; enabled: !root.previewMode; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Media.toggle() }
        }
        Rectangle {
            width: Math.round(28 * root.uiScale); height: width; radius: width / 2
            color: nM.containsMouse ? root.col1 : Qt.alpha(Theme.ink, 0.72)
            border.color: root.col1; border.width: 1.5
            Canvas {
                anchors.centerIn: parent
                width: Math.round(12 * root.uiScale); height: width
                readonly property color ic: nM.containsMouse ? Theme.ink : Theme.white
                onIcChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d"); ctx.reset(); ctx.fillStyle = ic
                    const w = width, h = height
                    ctx.fillRect(w * 0.74, h * 0.18, w * 0.16, h * 0.64)
                    ctx.beginPath(); ctx.moveTo(w * 0.12, h * 0.16); ctx.lineTo(w * 0.70, h * 0.50); ctx.lineTo(w * 0.12, h * 0.84); ctx.closePath(); ctx.fill()
                }
            }
            MouseArea { id: nM; anchors.fill: parent; enabled: !root.previewMode; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Media.next() }
        }
    }

    // Progress bar with smart MPRIS fallback:
    //   - Real timeline available -> crisp seekable progress bar
    //   - Missing duration/timeline (e.g. SimpMusic / streams) -> slowly animated
    //     ragged GPU zigzag wave line + bold LIVE badge (zero Canvas overhead!)
    component ProgBar: Item {
        id: pb
        height: root.hasTimeline ? Math.max(5, Math.round(7 * root.uiScale)) : Math.max(14, Math.round(16 * root.uiScale))
        visible: root.showProgress

        // Normal seekable bar when MPRIS provides real track length
        Item {
            visible: root.hasTimeline
            anchors.fill: parent
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Qt.rgba(1, 1, 1, 0.22)
            }
            Rectangle {
                height: parent.height
                width: Math.max(0, parent.width * root.prog)
                radius: height / 2
                color: root.col1
            }
            MouseArea {
                anchors.fill: parent
                enabled: !root.previewMode && Media.canSeek
                cursorShape: Qt.PointingHandCursor
                onClicked: (m) => Media.seekFraction(m.x / Math.max(1, width))
            }
        }

        // Smart fallback: slowly animated ragged wave line + LIVE / IDLE pill
        Item {
            visible: !root.hasTimeline
            anchors.fill: parent

            Item {
                id: waveClip
                anchors.left: parent.left
                anchors.right: liveBadge.left
                anchors.rightMargin: Math.round(6 * root.uiScale)
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height
                clip: true

                readonly property real period: Math.max(10, Math.round(14 * root.uiScale))
                property real phase: 0

                NumberAnimation on phase {
                    from: 0
                    to: waveClip.period
                    duration: 1800
                    loops: Animation.Infinite
                    running: !root.hasTimeline && root.isPlaying && !root.previewMode && root.visible && pb.visible
                }

                // Crisp slowly-scrolling ragged zigzag line (pure GPU Shape!)
                Shape {
                    x: -waveClip.phase
                    y: 0
                    width: waveClip.width + waveClip.period * 2
                    height: waveClip.height

                    // Subtle faint backing rail
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: Qt.rgba(1, 1, 1, 0.20)
                        strokeWidth: 1.5
                        startX: 0; startY: waveClip.height / 2
                        PathLine { x: waveClip.width + waveClip.period * 2; y: waveClip.height / 2 }
                    }

                    // Animated ragged sawtooth / signal waveform
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: root.isPlaying ? root.col1 : Qt.rgba(1, 1, 1, 0.45)
                        strokeWidth: Math.max(1.6, 2.0 * root.uiScale)
                        joinStyle: ShapePath.MiterJoin
                        capStyle: ShapePath.RoundCap
                        readonly property real cy: waveClip.height / 2
                        readonly property real amp: Math.max(3, waveClip.height * 0.34)
                        readonly property real p: waveClip.period
                        startX: 0; startY: cy
                        PathLine { x: p * 0.25; y: cy - amp * 0.85 }
                        PathLine { x: p * 0.50; y: cy + amp * 0.55 }
                        PathLine { x: p * 0.75; y: cy - amp * 0.40 }
                        PathLine { x: p * 1.00; y: cy }
                        PathLine { x: p * 1.25; y: cy - amp * 0.85 }
                        PathLine { x: p * 1.50; y: cy + amp * 0.55 }
                        PathLine { x: p * 1.75; y: cy - amp * 0.40 }
                        PathLine { x: p * 2.00; y: cy }
                    }

                    // Repeat tile across the entire bar width seamlessly!
                    Repeater {
                        model: Math.ceil((waveClip.width + waveClip.period * 2) / Math.max(8, waveClip.period * 2))
                        Shape {
                            required property int index
                            x: index * waveClip.period * 2
                            width: waveClip.period * 2
                            height: waveClip.height
                            visible: index > 0
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: root.isPlaying ? root.col1 : Qt.rgba(1, 1, 1, 0.45)
                                strokeWidth: Math.max(1.6, 2.0 * root.uiScale)
                                joinStyle: ShapePath.MiterJoin
                                capStyle: ShapePath.RoundCap
                                readonly property real cy: waveClip.height / 2
                                readonly property real amp: Math.max(3, waveClip.height * 0.34)
                                readonly property real p: waveClip.period
                                startX: 0; startY: cy
                                PathLine { x: p * 0.25; y: cy - amp * 0.85 }
                                PathLine { x: p * 0.50; y: cy + amp * 0.55 }
                                PathLine { x: p * 0.75; y: cy - amp * 0.40 }
                                PathLine { x: p * 1.00; y: cy }
                                PathLine { x: p * 1.25; y: cy - amp * 0.85 }
                                PathLine { x: p * 1.50; y: cy + amp * 0.55 }
                                PathLine { x: p * 1.75; y: cy - amp * 0.40 }
                                PathLine { x: p * 2.00; y: cy }
                            }
                        }
                    }
                }
            }

            // Bold LIVE (or IDLE) status pill with blinking dot
            Rectangle {
                id: liveBadge
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: liveRow.implicitWidth + Math.round(10 * root.uiScale)
                height: Math.max(13, Math.round(15 * root.uiScale))
                radius: 3
                color: Media.hasPlayer ? (root.isPlaying ? Theme.red : Theme.ink) : Theme.ink
                border.color: Media.hasPlayer ? (root.isPlaying ? Theme.ink : root.col1) : Qt.rgba(1, 1, 1, 0.35)
                border.width: 1

                Row {
                    id: liveRow
                    anchors.centerIn: parent
                    spacing: Math.round(4 * root.uiScale)

                    Rectangle {
                        visible: Media.hasPlayer
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(4, Math.round(5 * root.uiScale))
                        height: width
                        radius: width / 2
                        color: root.isPlaying ? Theme.gold : Qt.rgba(1, 1, 1, 0.5)
                        SequentialAnimation on opacity {
                            loops: Animation.Infinite
                            running: Media.hasPlayer && root.isPlaying && !root.hasTimeline && root.visible && pb.visible
                            NumberAnimation { to: 0.25; duration: 680; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1.0; duration: 680; easing.type: Easing.InOutSine }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Media.hasPlayer ? (root.isPlaying ? "LIVE" : "PAUSED") : "IDLE"
                        color: Media.hasPlayer && root.isPlaying ? Theme.white : root.col1
                        font.family: Theme.monoFamily
                        font.pixelSize: Math.max(7, Math.round(8 * root.uiScale))
                        font.bold: true
                        textFormat: Text.PlainText
                    }
                }
            }
        }
    }

    // ===================== 1) TRACK BANNER (MINIMAL GIANT 3D) =====================
    Column {
        id: minCol
        visible: root.wType === "music_minimal"
        anchors.centerIn: parent
        spacing: Math.round(6 * root.uiScale)

        CutoutText {
            visible: root.showTitle
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.trackTitle
            uppercase: true
            color: root.col1
            bottomColor: (widget && widget.autoShade) ? Presets.autoShadeHex(root.col1) : "transparent"
            outlineColor: root.outCol
            shadowColor: root.outCol
            outlineWidth: Math.max(1.5, Number(widget && widget.outlineWidth !== undefined ? widget.outlineWidth : 3.0))
            shadowX: 2; shadowY: 3; shadowSteps: 2
            font.family: root.fontFamily
            font.pixelSize: Math.round(44 * root.uiScale)
            width: Math.round(720 * root.uiScale)
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
        }
        Text {
            visible: root.showArtist
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.trackArtist
            color: root.col2
            style: Text.Outline; styleColor: root.outCol
            font.family: Theme.monoFamily
            font.pixelSize: Math.round(14 * root.uiScale)
            font.bold: true
            textFormat: Text.PlainText
        }
        ProgBar {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(320 * root.uiScale)
        }
    }

    // ===================== 2) NOW PLAYING CARD & VINYL =====================
    Row {
        id: cardRow
        visible: root.wType === "music_card" || root.wType === "music_vinyl"
        anchors.centerIn: parent
        spacing: Math.round(14 * root.uiScale)

        ArtDisc {
            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.round((root.wType === "music_vinyl" ? 210 : 250) * root.uiScale)
            spacing: Math.round(6 * root.uiScale)

            Text {
                visible: root.showTitle
                width: parent.width
                elide: Text.ElideRight
                text: root.trackTitle
                color: root.col1
                style: root.outCol ? Text.Outline : Text.Normal
                styleColor: root.outCol
                font.family: root.fontFamily
                font.pixelSize: Math.round(18 * root.uiScale)
                font.bold: true
                textFormat: Text.PlainText
            }
            Text {
                visible: root.showArtist
                width: parent.width
                elide: Text.ElideRight
                text: root.trackArtist
                color: Theme.white
                opacity: 0.88
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: Math.round(11 * root.uiScale)
                textFormat: Text.PlainText
            }
            ProgBar { width: parent.width }

            Row {
                width: parent.width
                spacing: Math.round(10 * root.uiScale)
                ControlsRow { anchors.verticalCenter: parent.verticalCenter }
                DepthCavaWidget {
                    visible: root.showMiniEq
                    anchors.verticalCenter: parent.verticalCenter
                    previewMode: root.previewMode
                    uiScale: root.uiScale * 0.42
                    widget: Presets.cloneWidget(root.widget, {
                        type: "cava_bars",
                        vizWidth: root.showControls ? 220 : 420,
                        vizHeight: 64,
                        barCount: Math.min(18, Number(root.widget.barCount) || 12),
                        segments: 7,
                        barGap: 4
                    })
                }
            }
        }
    }

    // ===================== 3) MINI HERO DECK (WITH FULL CAVA STRIP) =====================
    Column {
        id: deckCol
        visible: root.wType === "music_deck"
        anchors.centerIn: parent
        spacing: Math.round(10 * root.uiScale)

        Row {
            spacing: Math.round(14 * root.uiScale)
            ArtDisc { anchors.verticalCenter: parent.verticalCenter }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(300 * root.uiScale)
                spacing: Math.round(6 * root.uiScale)

                Text {
                    visible: root.showTitle
                    width: parent.width; elide: Text.ElideRight
                    text: root.trackTitle
                    color: root.col1
                    font.family: root.fontFamily
                    font.pixelSize: Math.round(20 * root.uiScale)
                    font.bold: true
                    textFormat: Text.PlainText
                }
                Text {
                    visible: root.showArtist
                    width: parent.width; elide: Text.ElideRight
                    text: root.trackArtist
                    color: Theme.white; opacity: 0.85
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: Math.round(12 * root.uiScale)
                    textFormat: Text.PlainText
                }
                ProgBar { width: parent.width }
                ControlsRow {}
            }
        }

        DepthCavaWidget {
            visible: root.showMiniEq
            anchors.horizontalCenter: parent.horizontalCenter
            previewMode: root.previewMode
            uiScale: root.uiScale
            widget: Presets.cloneWidget(root.widget, {
                type: "cava_bars",
                vizWidth: Math.max(240, Number(root.widget.vizWidth) || 396),
                vizHeight: Math.max(32, Math.min(120, Number(root.widget.vizHeight) || 52)),
                segments: Number(root.widget.segments) || 8
            })
        }
    }

    implicitWidth: wType === "music_minimal" ? minCol.implicitWidth : (wType === "music_deck" ? deckCol.implicitWidth : cardRow.implicitWidth)
    implicitHeight: wType === "music_minimal" ? minCol.implicitHeight : (wType === "music_deck" ? deckCol.implicitHeight : cardRow.implicitHeight)
    width: implicitWidth
    height: implicitHeight
}
