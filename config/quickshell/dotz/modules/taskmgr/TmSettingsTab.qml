import QtQuick
import qs.theme
import qs.components
import qs.services

Item {
    ManiaScrollBar { flick: tmSetFlick }
    Flickable {
        id: tmSetFlick
        anchors.fill: parent; contentHeight: setCol.implicitHeight + 28; clip: true
        Column {
            id: setCol; width: parent.width - 6; spacing: 14

            CutoutText {
                text: "SETTINGS"; color: Theme.gold; outlineColor: Theme.ink; shadowColor: Theme.ink
                outlineWidth: 2.6; shadowX: 2; shadowY: 2.5; shadowSteps: 2
                font.family: Theme.titleFamily; font.pixelSize: 28
            }

            Card {
                width: parent.width; height: spdCol.implicitHeight + 36; slant: 14; padding: 16; shadowVisible: true; shadowColor: Theme.crimson; shadowX: 4; shadowY: 4
                Column {
                    id: spdCol; width: parent.width; spacing: 10
                    Text { text: "Real time update speed"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 14; font.bold: true }
                    Flow {
                        width: parent.width; spacing: 10
                        Repeater {
                            model: [{ id: "high", lbl: "High (0.5s)" }, { id: "normal", lbl: "Normal (1s)" }, { id: "low", lbl: "Low (2s)" }, { id: "paused", lbl: "Paused" }]
                            ManiaButton { required property var modelData; text: modelData.lbl; accent: TaskMgr.updateSpeed === modelData.id; quiet: TaskMgr.updateSpeed !== modelData.id; fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: { TaskMgr.updateSpeed = modelData.id; TaskMgr.saveSettings() } }
                        }
                    }
                }
            }

            Card {
                width: parent.width; height: pgCol.implicitHeight + 36; slant: 14; padding: 16; shadowVisible: true; shadowColor: Theme.blue; shadowX: 4; shadowY: 4
                Column {
                    id: pgCol; width: parent.width; spacing: 10
                    Text { text: "Default start page"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 14; font.bold: true }
                    Flow {
                        width: parent.width; spacing: 8
                        Repeater {
                            model: ["processes", "performance", "history", "startup", "users", "details", "services"]
                            ManiaButton { required property string modelData; text: modelData.toUpperCase(); accent: TaskMgr.defaultPage === modelData; quiet: TaskMgr.defaultPage !== modelData; fontSize: 11; barHeight: 24; popRoom: 8; slant: 6; shadowSize: 2; onClicked: { TaskMgr.defaultPage = modelData; TaskMgr.saveSettings() } }
                        }
                    }
                }
            }

            Card {
                width: parent.width; height: memCol.implicitHeight + 36; slant: 14; padding: 16; shadowVisible: true; shadowColor: Theme.green; shadowX: 4; shadowY: 4
                Column {
                    id: memCol; width: parent.width; spacing: 10
                    Text { text: "Memory values display unit"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 14; font.bold: true }
                    Flow {
                        width: parent.width; spacing: 10
                        Repeater {
                            model: ["MB", "GB", "percent"]
                            ManiaButton { required property string modelData; text: modelData === "percent" ? "PERCENT %" : modelData; accent: TaskMgr.memoryUnit === modelData; quiet: TaskMgr.memoryUnit !== modelData; fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: { TaskMgr.memoryUnit = modelData; TaskMgr.saveSettings() } }
                        }
                    }
                }
            }

            Card {
                width: parent.width; height: wmCol.implicitHeight + 36; slant: 14; padding: 16; shadowVisible: true; shadowColor: Theme.gold; shadowX: 4; shadowY: 4
                Column {
                    id: wmCol; width: parent.width; spacing: 10
                    Text { text: "Window management & display"; color: Theme.gold; font.family: Theme.uiMonoFamily; font.pixelSize: 14; font.bold: true }
                    Flow {
                        width: parent.width; spacing: 12
                        ManiaButton { text: TaskMgr.showFullAccount ? "FULL ACCOUNT: ON" : "FULL ACCOUNT: OFF"; accent: TaskMgr.showFullAccount; quiet: !TaskMgr.showFullAccount; fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: { TaskMgr.showFullAccount = !TaskMgr.showFullAccount; TaskMgr.saveSettings() } }
                        ManiaButton { text: TaskMgr.minimizeOnUse ? "MINIMIZE ON USE: ON" : "MINIMIZE ON USE: OFF"; accent: TaskMgr.minimizeOnUse; quiet: !TaskMgr.minimizeOnUse; fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: { TaskMgr.minimizeOnUse = !TaskMgr.minimizeOnUse; TaskMgr.saveSettings() } }
                        ManiaButton { text: TaskMgr.alwaysOnTop ? "ALWAYS ON TOP: ON" : "ALWAYS ON TOP: OFF"; accent: TaskMgr.alwaysOnTop; quiet: !TaskMgr.alwaysOnTop; fontSize: 12; barHeight: 24; popRoom: 8; slant: 7; shadowSize: 2; onClicked: { TaskMgr.alwaysOnTop = !TaskMgr.alwaysOnTop; TaskMgr.saveSettings() } }
                    }
                }
            }
        }
    }
}
