import QtQuick
import qs.theme
import qs.components
import qs.services

// Lazy-loaded CAVA Visualizer + Per-Widget DSP + Live Engine settings for DepthWidgetInspector.
Column {
    id: root
    required property var insp
    width: parent ? parent.width : 300
    spacing: 14

    component ManiaSection: Slant {
        default property alias inner: secCol.data
        width: root.width
        height: secCol.implicitHeight + 32
        slant: 6
        fill: Theme.ink
        borderColor: Theme.ink
        borderWidth: 2
        shadowVisible: true
        shadowColor: Theme.crimson
        shadowX: 4
        shadowY: 4
        padLeft: 16
        padRight: 16
        padTop: 14
        padBottom: 14

        Column {
            id: secCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 12
        }
    }

    component SecTitle: CutoutText {
        color: Theme.gold
        outlineColor: Theme.ink
        shadowColor: Theme.ink
        outlineWidth: 1.8
        shadowX: 1.5
        shadowY: 2
        shadowSteps: 1
        font.family: Theme.displayFamily
        font.pixelSize: 13
    }

    component MiniToggle: ManiaButton {
        property bool checked: false
        accent: checked
        quiet: !checked
        fontSize: 10
        barHeight: 24
        popRoom: 6
        minWidth: 74
        slant: 6
        shadowSize: 2
    }

    ManiaSection {
        SecTitle { text: "CAVA VISUALIZER" }
        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: [
                    { id: "mania",   l: "MANIA" },
                    { id: "rainbow", l: "RAINBOW" },
                    { id: "dual",    l: "DUAL" },
                    { id: "solid",   l: "SOLID" }
                ]
                ManiaButton {
                    required property var modelData
                    text: modelData.l
                    accent: !!(root.insp.w && root.insp.w.cavaColorMode === modelData.id)
                    quiet: !(root.insp.w && root.insp.w.cavaColorMode === modelData.id)
                    fontSize: 10; barHeight: 22; popRoom: 5; minWidth: 74; slant: 5; shadowSize: 1
                    onClicked: root.insp.patch({ cavaColorMode: modelData.id })
                }
            }
        }
        Flow {
            width: parent.width
            spacing: 8
            MiniToggle { text: "PEAKS"; checked: !!(root.insp.w && root.insp.w.showPeaks !== false); onClicked: root.insp.patch({ showPeaks: !(root.insp.w && root.insp.w.showPeaks !== false) }) }
            MiniToggle { text: "MIRROR"; checked: !!(root.insp.w && root.insp.w.mirrorY); onClicked: root.insp.patch({ mirrorY: !(root.insp.w && root.insp.w.mirrorY) }) }
            MiniToggle { text: "ROUNDED"; checked: !!(root.insp.w && root.insp.w.roundedBars); onClicked: root.insp.patch({ roundedBars: !(root.insp.w && root.insp.w.roundedBars) }) }
            MiniToggle { text: "GLOW"; checked: !!(root.insp.w && root.insp.w.glowBars); onClicked: root.insp.patch({ glowBars: !(root.insp.w && root.insp.w.glowBars) }) }
            MiniToggle {
                visible: !!(root.insp.w && root.insp.w.type === "cava_wave")
                text: "FILL"; checked: !!(root.insp.w && root.insp.w.waveFill !== false)
                onClicked: root.insp.patch({ waveFill: !(root.insp.w && root.insp.w.waveFill !== false) })
            }
            MiniToggle {
                visible: !!(root.insp.w && root.insp.w.type === "cava_radial")
                text: "CORE ART"; checked: !!(root.insp.w && root.insp.w.radialArt)
                onClicked: root.insp.patch({ radialArt: !(root.insp.w && root.insp.w.radialArt) })
            }
        }
        ManiaSlider {
            width: parent.width; wheelEnabled: false
            text: "BAR COUNT"; accent: Theme.gold; accentDeep: Theme.goldDeep
            value: root.insp.w ? ((Number(root.insp.w.barCount || 24) - 4) / 44) : 0.45
            valueText: Math.round(root.insp.w ? (Number(root.insp.w.barCount) || 24) : 24)
            onMoved: (v) => root.insp.patch({ barCount: Math.round(4 + v * 44) })
        }
        ManiaSlider {
            width: parent.width; wheelEnabled: false
            text: "SEGMENTS"; accent: Theme.green; accentDeep: Theme.greenDeep
            value: root.insp.w ? ((Number(root.insp.w.segments || 12) - 3) / 29) : 0.31
            valueText: Math.round(root.insp.w ? (Number(root.insp.w.segments) || 12) : 12)
            onMoved: (v) => root.insp.patch({ segments: Math.round(3 + v * 29) })
        }
        ManiaSlider {
            width: parent.width; wheelEnabled: false
            text: "BAR GAP"; accent: Theme.gold; accentDeep: Theme.goldDeep
            value: root.insp.w ? (Number(root.insp.w.barGap !== undefined ? root.insp.w.barGap : 4) / 20) : 0.2
            valueText: Math.round(root.insp.w && root.insp.w.barGap !== undefined ? Number(root.insp.w.barGap) : 4) + "px"
            onMoved: (v) => root.insp.patch({ barGap: Math.round(v * 20) })
        }
        ManiaSlider {
            width: parent.width; wheelEnabled: false
            text: "SENSITIVITY"; accent: Theme.red; accentDeep: Theme.crimson
            value: root.insp.w ? ((Number(root.insp.w.sensitivity || 1.0) - 0.2) / 3.8) : 0.21
            valueText: (root.insp.w ? (Number(root.insp.w.sensitivity) || 1.0) : 1.0).toFixed(2) + "x"
            onMoved: (v) => root.insp.patch({ sensitivity: Math.round((0.2 + v * 3.8) * 100) / 100 })
        }
        ManiaSlider {
            visible: !!(root.insp.w && root.insp.w.type === "cava_radial")
            width: parent.width; wheelEnabled: false
            text: "INNER RADIUS"; accent: Theme.cyan; accentDeep: Theme.blue
            value: root.insp.w ? ((Number(root.insp.w.innerRadius || 64) - 16) / 164) : 0.29
            valueText: Math.round(root.insp.w ? (Number(root.insp.w.innerRadius) || 64) : 64) + "px"
            onMoved: (v) => root.insp.patch({ innerRadius: Math.round(16 + v * 164) })
        }
    }

    ManiaSection {
        SecTitle { text: "CAVA DSP (THIS WIDGET)" }
        Flow {
            width: parent.width
            spacing: 8
            MiniToggle { text: "REVERSE"; checked: !!(root.insp.w && root.insp.w.cavaReverse); onClicked: root.insp.patch({ cavaReverse: !(root.insp.w && root.insp.w.cavaReverse) }) }
            MiniToggle { text: "MIRROR X"; checked: !!(root.insp.w && root.insp.w.cavaMirrorX); onClicked: root.insp.patch({ cavaMirrorX: !(root.insp.w && root.insp.w.cavaMirrorX) }) }
            MiniToggle { text: "MONSTERCAT"; checked: !!(root.insp.w && root.insp.w.cavaMonstercat); onClicked: root.insp.patch({ cavaMonstercat: !(root.insp.w && root.insp.w.cavaMonstercat) }) }
        }
        ManiaSlider {
            width: parent.width; wheelEnabled: false
            text: "SMOOTHING"; accent: Theme.cyan; accentDeep: Theme.cyanDeep
            value: root.insp.w ? (Number(root.insp.w.cavaSmooth !== undefined ? root.insp.w.cavaSmooth : 0.35) / 0.94) : 0.37
            valueText: Math.round((root.insp.w && root.insp.w.cavaSmooth !== undefined ? Number(root.insp.w.cavaSmooth) : 0.35) * 100) + "%"
            onMoved: (v) => root.insp.patch({ cavaSmooth: Math.round(v * 94) / 100 })
        }
        ManiaSlider {
            width: parent.width; wheelEnabled: false
            text: "GRAVITY"; accent: Theme.gold; accentDeep: Theme.goldDeep
            value: root.insp.w ? ((Number(root.insp.w.cavaGravity !== undefined ? root.insp.w.cavaGravity : 0.032) - 0.004) / 0.146) : 0.19
            valueText: (root.insp.w && root.insp.w.cavaGravity !== undefined ? Number(root.insp.w.cavaGravity) : 0.032).toFixed(3)
            onMoved: (v) => root.insp.patch({ cavaGravity: Math.round((0.004 + v * 0.146) * 1000) / 1000 })
        }
        ManiaSlider {
            width: parent.width; wheelEnabled: false
            text: "NOISE GATE"; accent: Theme.red; accentDeep: Theme.crimson
            value: root.insp.w ? (Number(root.insp.w.cavaNoiseGate || 0) / 0.30) : 0
            valueText: Math.round((root.insp.w ? Number(root.insp.w.cavaNoiseGate || 0) : 0) * 100) + "%"
            onMoved: (v) => root.insp.patch({ cavaNoiseGate: Math.round(v * 30) / 100 })
        }
        ManiaSlider {
            width: parent.width; wheelEnabled: false
            text: "LOW FREQ CUT"; accent: Theme.green; accentDeep: Theme.greenDeep
            value: root.insp.w ? (Number(root.insp.w.cavaLowCut || 0) / 0.45) : 0
            valueText: Math.round((root.insp.w ? Number(root.insp.w.cavaLowCut || 0) : 0) * 100) + "%"
            onMoved: (v) => root.insp.patch({ cavaLowCut: Math.round(v * 45) / 100 })
        }
        ManiaSlider {
            width: parent.width; wheelEnabled: false
            text: "HIGH FREQ CUT"; accent: Theme.green; accentDeep: Theme.greenDeep
            value: root.insp.w ? ((Number(root.insp.w.cavaHighCut !== undefined ? root.insp.w.cavaHighCut : 1.0) - 0.55) / 0.45) : 1.0
            valueText: Math.round((root.insp.w && root.insp.w.cavaHighCut !== undefined ? Number(root.insp.w.cavaHighCut) : 1.0) * 100) + "%"
            onMoved: (v) => root.insp.patch({ cavaHighCut: Math.round((0.55 + v * 0.45) * 100) / 100 })
        }
        ManiaSlider {
            width: parent.width; wheelEnabled: false
            text: "WIDGET FPS"; accent: Theme.cyan; accentDeep: Theme.blue
            value: root.insp.w ? ((Number(root.insp.w.cavaFramerate || 60) - 10) / 110) : 0.45
            valueText: Math.round(root.insp.w ? (Number(root.insp.w.cavaFramerate) || 60) : 60) + " fps"
            onMoved: (v) => root.insp.patch({ cavaFramerate: Math.round(10 + v * 110) })
        }

        Rectangle { width: parent.width; height: 1; color: Theme.gridLine }
        Item {
            width: parent.width
            height: 24
            Row {
                anchors.fill: parent
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.insp.engineExpanded ? "[-]" : "[+]"
                    color: Theme.gold; font.family: Theme.monoFamily; font.pixelSize: 11; font.bold: true
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "CAVA ENGINE CONFIG (LIVE)"
                    color: root.insp.engineExpanded ? Theme.gold : Theme.textSub
                    font.family: Theme.monoFamily; font.pixelSize: 11; font.bold: true
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.insp.engineExpanded = !root.insp.engineExpanded
            }
        }
        Column {
            visible: root.insp.engineExpanded
            width: parent.width
            spacing: 12
            Flow {
                width: parent.width
                spacing: 8
                MiniToggle {
                    text: "AUTOSENS"; checked: Cava.engineAutosens
                    onClicked: Cava.applyEngineSettings({ autosens: !Cava.engineAutosens })
                }
                MiniToggle {
                    text: Cava.engineChannels === "mono" ? "MONO" : "STEREO"
                    checked: Cava.engineChannels === "stereo"
                    onClicked: Cava.applyEngineSettings({ channels: Cava.engineChannels === "mono" ? "stereo" : "mono" })
                }
            }
            ManiaSlider {
                width: parent.width; wheelEnabled: false
                text: "ENGINE FPS"; accent: Theme.gold; accentDeep: Theme.goldDeep
                value: (Cava.engineFramerate - 15) / 105
                valueText: Cava.engineFramerate + " fps"
                onMoved: (v) => Cava.applyEngineSettings({ framerate: Math.round(15 + v * 105) })
            }
            ManiaSlider {
                width: parent.width; wheelEnabled: false
                text: "ENGINE SENS"; accent: Theme.red; accentDeep: Theme.crimson
                value: (Cava.engineSensitivity - 10) / 390
                valueText: Cava.engineSensitivity + "%"
                onMoved: (v) => Cava.applyEngineSettings({ sensitivity: Math.round(10 + v * 390) })
            }
            ManiaSlider {
                width: parent.width; wheelEnabled: false
                text: "INTEGRAL"; accent: Theme.cyan; accentDeep: Theme.cyanDeep
                value: Cava.engineIntegral / 95
                valueText: Cava.engineIntegral + "%"
                onMoved: (v) => Cava.applyEngineSettings({ integral: Math.round(v * 95) })
            }
            ManiaSlider {
                width: parent.width; wheelEnabled: false
                text: "ENGINE GRAV"; accent: Theme.gold; accentDeep: Theme.goldDeep
                value: (Cava.engineGravity - 20) / 380
                valueText: Cava.engineGravity + "%"
                onMoved: (v) => Cava.applyEngineSettings({ gravity: Math.round(20 + v * 380) })
            }
            ManiaSlider {
                width: parent.width; wheelEnabled: false
                text: "NOISE RED"; accent: Theme.green; accentDeep: Theme.greenDeep
                value: Cava.engineNoiseReduction / 100
                valueText: Cava.engineNoiseReduction + "%"
                onMoved: (v) => Cava.applyEngineSettings({ noiseReduction: Math.round(v * 100) })
            }
            Row {
                width: parent.width
                spacing: 8
                Rectangle {
                    width: Math.max(120, parent.width - 102)
                    height: 28
                    color: Theme.surfaceDeep
                    border.color: srcInput.activeFocus ? Theme.gold : Theme.blue
                    border.width: 1.5
                    TextInput {
                        id: srcInput
                        anchors.fill: parent
                        anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: Text.AlignVCenter
                        color: Theme.gold
                        font.family: Theme.uiMonoFamily
                        font.pixelSize: 11
                        clip: true
                        text: Cava.engineSource
                        onAccepted: Cava.applyEngineSettings({ source: text.trim() || "auto" })
                        Connections {
                            target: Cava
                            function onEngineSourceChanged() {
                                if (!srcInput.activeFocus) srcInput.text = Cava.engineSource
                            }
                        }
                    }
                }
                ManiaButton {
                    text: "APPLY"; accent: true
                    fontSize: 10; barHeight: 24; popRoom: 4; minWidth: 86; slant: 5; shadowSize: 1
                    onClicked: Cava.applyEngineSettings({ source: srcInput.text.trim() || "auto" })
                }
            }
        }
    }
}
