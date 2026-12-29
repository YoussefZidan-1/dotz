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

    readonly property bool hasTimeline: previewMode || Media.hasTimeline
    readonly property string trackTitle: previewMode ? "STUDIOPOLIS ZONE ACT 1" : (Media.title || (Media.hasPlayer ? (Media.source || "LIVE STREAM") : "NO TRACK PLAYING"))
    readonly property string trackArtist: previewMode ? "Tee Lopes • Sonic Mania OST" : (Media.artist || (Media.hasPlayer ? (Media.playing ? "Live • No timeline info" : (Media.source || "Paused")) : "Open a music player"))
    readonly property real prog: previewMode ? 0.42 : Media.progress
    readonly property string artSrc: previewMode ? "" : (Media.artUrl || "")
    readonly property bool isPlaying: previewMode ? true : Media.playing
    property bool _countingTimeline: false
    readonly property bool _wantTimeline: !root.previewMode && root.visible && root.showProgress
    function _syncTimelineConsumer() {
        if (root._wantTimeline && !root._countingTimeline) {
            root._countingTimeline = true
            Media.timelineConsumers++
        } else if (!root._wantTimeline && root._countingTimeline) {
            root._countingTimeline = false
            Media.timelineConsumers = Math.max(0, Media.timelineConsumers - 1)
        }
    }
    on_WantTimelineChanged: root._syncTimelineConsumer()
    Component.onCompleted: root._syncTimelineConsumer()
    Component.onDestruction: {
        if (root._countingTimeline) {
            root._countingTimeline = false
            Media.timelineConsumers = Math.max(0, Media.timelineConsumers - 1)
        }
    }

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
                running: root.spinArt && (root.artShape === "vinyl" || root.artShape === "circle") && root.isPlaying && !root.previewMode && root.visible && !Config.reducedMotion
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
                    sourceSize.width: Math.max(64, Math.min(320, Math.round(parent.width * 2)))
                    sourceSize.height: Math.max(64, Math.min(320, Math.round(parent.height * 2)))
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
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
            Item {
                id: prevIc
                anchors.centerIn: parent
                width: Math.round(12 * root.uiScale); height: width
                readonly property color ic: pM.containsMouse ? Theme.ink : Theme.white
                Rectangle { x: prevIc.width * 0.10; y: prevIc.height * 0.18; width: prevIc.width * 0.16; height: prevIc.height * 0.64; color: prevIc.ic }
                Shape {
                    anchors.fill: parent
                    ShapePath {
                        fillColor: prevIc.ic; strokeWidth: 0
                        startX: prevIc.width * 0.88; startY: prevIc.height * 0.16
                        PathLine { x: prevIc.width * 0.30; y: prevIc.height * 0.50 }
                        PathLine { x: prevIc.width * 0.88; y: prevIc.height * 0.84 }
                        PathLine { x: prevIc.width * 0.88; y: prevIc.height * 0.16 }
                    }
                }
            }
            MouseArea { id: pM; anchors.fill: parent; enabled: !root.previewMode; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Media.previous() }
        }
        Rectangle {
            width: Math.round(32 * root.uiScale); height: width; radius: width / 2
            color: tM.containsMouse ? Theme.gold : root.col1
            border.color: Theme.ink; border.width: 2
            Item {
                id: togIc
                anchors.centerIn: parent
                width: Math.round(13 * root.uiScale); height: width
                Rectangle { visible: root.isPlaying; x: togIc.width * 0.18; y: togIc.height * 0.14; width: togIc.width * 0.24; height: togIc.height * 0.72; color: Theme.ink }
                Rectangle { visible: root.isPlaying; x: togIc.width * 0.58; y: togIc.height * 0.14; width: togIc.width * 0.24; height: togIc.height * 0.72; color: Theme.ink }
                Shape {
                    visible: !root.isPlaying
                    anchors.fill: parent
                    ShapePath {
                        fillColor: Theme.ink; strokeWidth: 0
                        startX: togIc.width * 0.24; startY: togIc.height * 0.12
                        PathLine { x: togIc.width * 0.88; y: togIc.height * 0.50 }
                        PathLine { x: togIc.width * 0.24; y: togIc.height * 0.88 }
                        PathLine { x: togIc.width * 0.24; y: togIc.height * 0.12 }
                    }
                }
            }
            MouseArea { id: tM; anchors.fill: parent; enabled: !root.previewMode; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Media.toggle() }
        }
        Rectangle {
            width: Math.round(28 * root.uiScale); height: width; radius: width / 2
            color: nM.containsMouse ? root.col1 : Qt.alpha(Theme.ink, 0.72)
            border.color: root.col1; border.width: 1.5
            Item {
                id: nextIc
                anchors.centerIn: parent
                width: Math.round(12 * root.uiScale); height: width
                readonly property color ic: nM.containsMouse ? Theme.ink : Theme.white
                Rectangle { x: nextIc.width * 0.74; y: nextIc.height * 0.18; width: nextIc.width * 0.16; height: nextIc.height * 0.64; color: nextIc.ic }
                Shape {
                    anchors.fill: parent
                    ShapePath {
                        fillColor: nextIc.ic; strokeWidth: 0
                        startX: nextIc.width * 0.12; startY: nextIc.height * 0.16
                        PathLine { x: nextIc.width * 0.70; y: nextIc.height * 0.50 }
                        PathLine { x: nextIc.width * 0.12; y: nextIc.height * 0.84 }
                        PathLine { x: nextIc.width * 0.12; y: nextIc.height * 0.16 }
                    }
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

        // Smart fallback: flat single-Shape ragged wave line + LIVE / PAUSED / IDLE badge
        LiveWaveBar {
            visible: !root.hasTimeline
            anchors.fill: parent
            lineColor: root.col1
            uiScale: root.uiScale
            active: !root.hasTimeline && !root.previewMode
            playing: root.isPlaying
            hasPlayer: Media.hasPlayer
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
                font.family: Theme.uiMonoFamily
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
                        barGap: 4,
                        customWidth: 0,
                        customHeight: 0,
                        bgEnabled: false,
                        bgBlur: 0,
                        shadowEnabled: false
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
                    font.family: Theme.uiMonoFamily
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
                segments: Number(root.widget.segments) || 8,
                customWidth: 0,
                customHeight: 0,
                bgEnabled: false,
                bgBlur: 0,
                shadowEnabled: false
            })
        }
    }

    implicitWidth: wType === "music_minimal" ? minCol.implicitWidth : (wType === "music_deck" ? deckCol.implicitWidth : cardRow.implicitWidth)
    implicitHeight: wType === "music_minimal" ? minCol.implicitHeight : (wType === "music_deck" ? deckCol.implicitHeight : cardRow.implicitHeight)
    width: implicitWidth
    height: implicitHeight
}
