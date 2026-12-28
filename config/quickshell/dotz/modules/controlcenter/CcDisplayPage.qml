import QtQuick
import qs.theme
import qs.components
import qs.services

// Drill-in Display & Night Light page:
//   - Brightness slider (wheelEnabled: false) + 25/50/75/100% quick presets
//   - Live Night Light warmth temperature slider (2500K-6500K) + gradient bar + presets
Column {
    id: pg

    property var host: null
    width: parent ? parent.width : 420
    spacing: 10

    // Brightness Card
    CcSectionCard {
        visible: Brightness.available
        title: "BRIGHTNESS"
        titleColor: Theme.gold

        ManiaSlider {
            width: parent.width
            text: "BACKLIGHT"
            iconKind: "sun"
            value: Brightness.percent
            accent: Theme.gold
            accentDeep: Theme.goldDeep
            wheelEnabled: false
            onMoved: (v) => Brightness.setPercent(v)
        }

        Row {
            width: parent.width; spacing: 6
            readonly property real bw: Math.floor((width - 18) / 4)
            Repeater {
                model: [0.25, 0.50, 0.75, 1.00]
                CcActionBtn {
                    required property real modelData
                    width: parent.bw; height: 26; fontSize: 9
                    active: Math.abs(Brightness.percent - modelData) < 0.04
                    label: Math.round(modelData * 100) + "%"
                    onClicked: Brightness.setPercent(modelData)
                }
            }
        }
    }

    // Night Light Card
    CcSectionCard {
        title: "NIGHT LIGHT (COLOR TEMPERATURE)"
        titleColor: Theme.secondary

        CcActionBtn {
            width: parent.width; height: 30; fontSize: 10
            active: Network.nightLightOn
            label: Network.nightLightOn ? ("NIGHT LIGHT: ON · " + Network.nightLightTemp + "K") : "NIGHT LIGHT: OFF"
            onClicked: Network.toggleNightLight()
        }

        ManiaSlider {
            width: parent.width
            text: "WARMTH"
            glyph: "☾"
            value: (Network.nightLightTemp - 2500) / 4000.0
            valueText: Network.nightLightTemp + "K"
            accent: Theme.secondary
            accentDeep: Theme.secondaryDeep
            wheelEnabled: false
            onMoved: (v) => {
                const k = Math.round((2500 + v * 4000) / 100) * 100
                Network.setNightLightTemp(k)
            }
        }

        // Visual warmth gradient bar (candle warm -> neutral daylight)
        Rectangle {
            width: parent.width
            height: 8
            border.color: Theme.ink
            border.width: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Theme.danger }
                GradientStop { position: 0.35; color: Theme.secondary }
                GradientStop { position: 0.70; color: Theme.white }
                GradientStop { position: 1.0; color: Theme.info }
            }
        }

        Row {
            width: parent.width; spacing: 6
            readonly property real bw: Math.floor((width - 18) / 4)
            Repeater {
                model: [
                    { l: "3200K", k: 3200 },
                    { l: "4200K", k: 4200 },
                    { l: "5000K", k: 5000 },
                    { l: "6500K", k: 6500 }
                ]
                CcActionBtn {
                    required property var modelData
                    width: parent.bw; height: 26; fontSize: 9
                    active: Network.nightLightTemp === modelData.k
                    label: modelData.l
                    onClicked: {
                        if (!Network.nightLightOn) Network.toggleNightLight()
                        Network.setNightLightTemp(modelData.k)
                    }
                }
            }
        }
    }
}
