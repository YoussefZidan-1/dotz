import QtQuick
import qs.theme

// Authentic 20x20 16-bit Sonic Mania pixel-art icons with:
// - Purpose-built hue-shifted material ramps (gold, steel, cyan, crimson, emerald)
//   so every sprite stays vivid and readable on BOTH dark navy and golden yellow!
// - Exact edge-to-edge integer pixel snapping (zero blurry seams or mud).
// - Supported kinds: speaker, muted, sun, lock, unlock, gear, moon, logout,
//   reboot, power, bell, ring, note, star, control, wifi, bluetooth.
Item {
    id: root

    property string kind: "ring"
    property real size: 24
    property color color: Theme.gold
    property color accentColor: Theme.goldDeep
    property color outlineColor: Theme.ink
    property color biteColor: Theme.ink     // color used to "eat" the sun (matches bar bg)
    property real level: 1.0                // for "speaker": 0..1 controls wave arcs
    property real eclipse: 0.0              // for "sun": 0 = full sun, 1 = completely eaten

    implicitWidth: size
    implicitHeight: size

    property real displayEclipse: Math.max(0, Math.min(1, eclipse))
    Behavior on displayEclipse {
        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
    }

    onKindChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()
    onAccentColorChanged: canvas.requestPaint()
    onOutlineColorChanged: canvas.requestPaint()
    onBiteColorChanged: canvas.requestPaint()
    onLevelChanged: canvas.requestPaint()
    onSizeChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            if (width <= 0 || height <= 0) return

            ctx.imageSmoothingEnabled = false

            const grid = 20
            const p = Math.min(width, height) / grid
            const ox = (width - p * grid) / 2
            const oy = (height - p * grid) / 2

            function drawMap(rows, palette) {
                for (let y = 0; y < rows.length; y++) {
                    const row = rows[y]
                    const y0 = Math.round(oy + y * p)
                    const y1 = Math.round(oy + (y + 1) * p)
                    const rh = Math.max(1, y1 - y0)
                    for (let x = 0; x < row.length; x++) {
                        const col = palette[row[x]]
                        if (!col) continue
                        const x0 = Math.round(ox + x * p)
                        const x1 = Math.round(ox + (x + 1) * p)
                        ctx.fillStyle = col
                        ctx.fillRect(x0, y0, Math.max(1, x1 - x0), rh)
                    }
                }
            }

            // Authentic 16-bit Sonic Mania hue-shifted material ramps
            const pal = {
                "O": "#080A16",   // deep blue-black ink outline (richer than dead black)
                "W": "#FFFFFF",   // pure specular glint
                // Gold / Ring / Star / Bell / Sun ramp
                "Y": "#FFFAB0",   // warm cream-gold highlight
                "G": "#F8D810",   // vivid Sonic Mania gold
                "g": "#E89408",   // rich amber mid-shade
                "y": "#B84E08",   // burnt-orange bevel shadow
                // Brushed Silver / Steel ramp (speaker, gear, shackle)
                "S": "#E4F0FC",   // crisp ice highlight
                "s": "#A2BAD8",   // cool silver-blue body
                "M": "#667C9E",   // slate mid-shade
                "m": "#3A486C",   // deep indigo-gray shadow
                // Electric Cyan / Sky / Cobalt ramp
                "C": "#A8F8FF",   // bright ice-cyan highlight
                "c": "#28D8FF",   // vivid electric cyan
                "B": "#0C7CF0",   // cobalt sky blue
                "b": "#0838A8",   // Sonic royal blue shadow
                // Signal Red / Crimson ramp
                "P": "#FF8E78",   // warm coral highlight
                "R": "#E82218",   // vivid signal red
                "r": "#B00E18",   // Mania crimson
                "d": "#6C081C",   // deep ruby shadow
                // Emerald / Green ramp
                "L": "#A2FFB2",   // mint highlight
                "E": "#14C854",   // vivid emerald green
                "e": "#087C38",   // deep kelly shadow
                // Classic Sonic Ring deep bronze inner bevel
                "Q": "#842808"
            }

            if (root.kind === "speaker") {
                const w1 = root.level > 0.02
                const w2 = root.level >= 0.45
                drawMap([
                    "....................",
                    "........OO..........",
                    ".......OSO..........",
                    "......OSSO....." + (w2 ? "OO..." : "....."),
                    ".....OSSsO.." + (w1 ? "O.." : "...") + (w2 ? "OCO.." : "....."),
                    "..OOOSSssO." + (w1 ? "OCO." : "....") + (w2 ? ".OcO." : "....."),
                    ".OSSWSSssO." + (w1 ? ".OcO" : "....") + (w2 ? "..OcO" : "....."),
                    ".OSWSSsssO." + (w1 ? "O.cO" : "....") + (w2 ? "..OcO" : "....."),
                    ".OSSSSsssO." + (w1 ? "OcO." : "....") + (w2 ? ".O.cO" : "....."),
                    ".OssssMMMO." + (w1 ? "OcO." : "....") + (w2 ? ".O.BO" : "....."),
                    ".OssssMMMO." + (w1 ? "OcO." : "....") + (w2 ? ".O.BO" : "....."),
                    ".OMMMMMmmO." + (w1 ? "OBO." : "....") + (w2 ? ".O.BO" : "....."),
                    ".OMMMMmmmO." + (w1 ? "O.bO" : "....") + (w2 ? "..ObO" : "....."),
                    "..OOOMmmmO." + (w1 ? ".ObO" : "....") + (w2 ? "..ObO" : "....."),
                    ".....OMmmO." + (w1 ? "ObO." : "....") + (w2 ? ".ObO." : "....."),
                    "......OMmO.." + (w1 ? "O.." : "...") + (w2 ? "ObO.." : "....."),
                    ".......OmO....." + (w2 ? "OO..." : "....."),
                    "........OO..........",
                    "....................",
                    "...................."
                ], pal)
            } else if (root.kind === "muted") {
                drawMap([
                    "....................",
                    "........OO..........",
                    ".......OSO..........",
                    "......OSSO..........",
                    ".....OSSsO..........",
                    "..OOOSSssO..OO...OO.",
                    ".OSSWSSssO.OPRO.ORRO",
                    ".OSWSSsssO.ORrROORrO",
                    ".OSSSSsssO..ORrRrRO.",
                    ".OssssMMMO...ORrRO..",
                    ".OssssMMMO...ORdrO..",
                    ".OMMMMMmmO..ORdOdrO.",
                    ".OMMMMmmmO.ORdO.OdrO",
                    "..OOOMmmmO.OddO.OddO",
                    ".....OMmmO..OO...OO.",
                    "......OMmO..........",
                    ".......OmO..........",
                    "........OO..........",
                    "....................",
                    "...................."
                ], pal)
            } else if (root.kind === "sun") {
                drawMap([
                    ".........OO.........",
                    "........OYYO........",
                    "..OO....OGGO....OO..",
                    "..OYO...OggO...OgO..",
                    "...OO..OOOOOO..OO...",
                    ".....OOYYGGGGgOO....",
                    "....OYWWYGGGGGggO...",
                    ".OO.OYWGGGGGGGGgO.OO",
                    "OYYOOGGGGGGGGGggOOgO",
                    "OGGOOGGGGGGGGGggOOgO",
                    "OggOOGGGGGGGGGyyOOyO",
                    ".OO.OgggggggggyyO.OO",
                    "....OgggggggggyyO...",
                    ".....OOggyyyyyOO....",
                    "...OO..OOOOOO..OO...",
                    "..OgO...OggO...OyO..",
                    "..OO....OyyO....OO..",
                    "........OyyO........",
                    ".........OO.........",
                    "...................."
                ], pal)


            } else if (root.kind === "lock") {
                drawMap([
                    "......OOOOOOOO......",
                    ".....OSSSSSSSSO.....",
                    "....OSSMMOOMMMmO....",
                    "....OSMO....OMmO....",
                    "....OSMO....OMmO....",
                    "....OSMO....OMmO....",
                    "....OSMO....OMmO....",
                    "...OOOOOOOOOOOOOO...",
                    "..OYYYYYYYYYYYYYYO..",
                    "..OYWGGGGGGGGGGggO..",
                    "..OGGGGGGOOGGGGGgO..",
                    "..OGGGGGORROGGGGgO..",
                    "..OGGGGGORrOGGGGgO..",
                    "..OGGGGGGOOGGGGggO..",
                    "..OggggggOOGggyyyO..",
                    "..OggggggOOGggyyyO..",
                    "..OyyyyyyyyyyyyyyO..",
                    "...OOOOOOOOOOOOOO...",
                    "....................",
                    "...................."
                ], pal)
            } else if (root.kind === "unlock") {
                drawMap([
                    "..........OOOOOO....",
                    ".........OSSSSSsO...",
                    "........OSSMMOMMmO..",
                    "........OSMO..OMmO..",
                    "........OSMO..OMmO..",
                    "........OSMO..OMmO..",
                    "........OSMO...OO...",
                    "...OOOOOOOOOO.......",
                    "..OYYYYYYYYYYYYYYO..",
                    "..OYWGGGGGGGGGGggO..",
                    "..OGGGGGGOOGGGGGgO..",
                    "..OGGGGGOLeOGGGGgO..",
                    "..OGGGGGOLeOGGGGgO..",
                    "..OGGGGGGOOGGGGggO..",
                    "..OggggggOOGggyyyO..",
                    "..OggggggOOGggyyyO..",
                    "..OyyyyyyyyyyyyyyO..",
                    "...OOOOOOOOOOOOOO...",
                    "....................",
                    "...................."
                ], pal)
            } else if (root.kind === "gear") {
                drawMap([
                    "........OOOO........",
                    "...OO..OSSssO..OO...",
                    "..OSSO.OSssMO.OssO..",
                    ".OSSsOOOSSsMOOOsMOO.",
                    ".OSssSSSSssMMMMMmmO.",
                    "..OSSSGGYYYYGGMMmO..",
                    "...OSGYYWGGGYGgMO...",
                    ".OOOSGYGOOOOGYgMOOO.",
                    "OSSSSGYO....OYgMMmmO",
                    "OssssGgO....OgyMMmmO",
                    "OMMMMGgO....OgyMmmmO",
                    ".OOOMGgOOOOOOgyMOOO.",
                    "...OMMggYYYYgyyMO...",
                    "..OmmMMggyyyggmmmO..",
                    ".OmmMMMMMmmmMMmmmmO.",
                    ".OmmMOOOMmmMOOOMmmO.",
                    "..OO...OMmmO...OO...",
                    ".......OmmMO........",
                    "........OOO.........",
                    "...................."
                ], pal)
            } else if (root.kind === "moon") {
                drawMap([
                    ".......OOOOOOO......",
                    ".....OOCCWWCCcOO....",
                    "....OCWWCCCCcBBO....",
                    "...OCWWCCcOOOOO..O..",
                    "..OCWCCCBO......OYO.",
                    "..OCCcCBO.......OGO.",
                    ".OCcCBBO..O......O..",
                    ".OCcBBO..OYO........",
                    ".OcBBbO..OGO........",
                    ".OBBbbO...O.........",
                    "..OBbbbO........O...",
                    "..ObbbbOO......OYO..",
                    "...ObbbbbOO....OGO..",
                    "....OObbbbbOO...O...",
                    "......OOOOOOO.......",
                    "....................",
                    "....................",
                    "....................",
                    "....................",
                    "...................."
                ], pal)
            } else if (root.kind === "logout") {
                drawMap([
                    ".OOOOOOOOOOO........",
                    ".OBBBBBBBBBBO.......",
                    ".OBCCccBBBBbO..OO...",
                    ".OBccBBBBBBbO.OPRO..",
                    ".OBBBBBBBbbO..OPRRO.",
                    ".OBBBBBbOOOOOOORrRRO",
                    ".OBBBBBbOPRRRRRRRRrO",
                    ".OBBBBBbOPWWPPPPPRrO",
                    ".OBBBBBbORRRRRRRRRrO",
                    ".OBBBBBbORRRRRRRrrRO",
                    ".OBBBBBbOrrddddddrO.",
                    ".OBBBBBbOOOOOOOdrO..",
                    ".OBbbbbOO.....OdrO..",
                    ".ObbbbbbbbbbO.OOO...",
                    ".ObbbbbbbbbO........",
                    ".OOOOOOOOOO.........",
                    "....................",
                    "....................",
                    "....................",
                    "...................."
                ], pal)
            } else if (root.kind === "reboot") {
                drawMap([
                    ".......OOOOOO..OO...",
                    "....OOCCLLLLOOLLOO..",
                    "...OCWWCCLLLLLEEEO..",
                    "..OCWCCOOOOLLEEEEO..",
                    ".OCcCCO....OOEEEEO..",
                    ".OcBBO......OeeeOO..",
                    ".OBBbO.......OOOO...",
                    "..OOO...............",
                    "...............OOO..",
                    "...OOOO.......OEEeO.",
                    "..OeeeeOO....OEEEeO.",
                    ".OEEEELLLOOOOEEEeeO.",
                    ".OEEEELEEEEEEEeeeO..",
                    "..OOEELLLEEEEEeeO...",
                    "...OO..OOOOOOOOO....",
                    "....................",
                    "....................",
                    "....................",
                    "....................",
                    "...................."
                ], pal)
            } else if (root.kind === "power") {
                drawMap([
                    "........OOOO........",
                    "........OWPO........",
                    "....OO..OPRO..OO....",
                    "...OPRO.OPRO.OPRO...",
                    "..OPWRO.ORrO.OPRRO..",
                    ".OPRRO..ORrO..ORRrO.",
                    ".ORRO...ORrO...ORrO.",
                    "OPRRO...OrrO...ORrO.",
                    "ORRrO...OOOO...ORrO.",
                    "ORrrO..........ORrO.",
                    "ORrrO..........OrrO.",
                    ".ORrO..........OrrO.",
                    ".OrrRO........OrrrO.",
                    "..OrrrOO....OOrrrO..",
                    "...OOrrrrOOrrrrOO...",
                    ".....OOOOOOOOOO.....",
                    "....................",
                    "....................",
                    "....................",
                    "...................."
                ], pal)
            } else if (root.kind === "bell") {
                drawMap([
                    ".........OO.........",
                    "........OYYO........",
                    "......OOOYYOOO......",
                    ".....OYYYYYYYYO.....",
                    "....OYWWGGGGGGgO....",
                    "....OYWGGGGGGGgO....",
                    "...OYWGGGGGGGGggO...",
                    "...OGGGGGGGGGGggO...",
                    "...OGGGGGGGGGggyO...",
                    "...OGGGGGGGGGgyyO...",
                    "..OOGGGGGGGGGgyyOO..",
                    "..OYYYYYYYYYYyyyGO..",
                    ".OYYYYGGggggggyyyO..",
                    ".OyyggggggggyyyyyO..",
                    "..OOOOOOOOOOOOOOO...",
                    "........OGgO........",
                    "........OyyO........",
                    ".........OO.........",
                    "....................",
                    "...................."
                ], pal)
            } else if (root.kind === "ring") {
                // Iconic Sonic the Hedgehog / Sonic Mania HUD Golden Ring
                drawMap([
                    "....................",
                    "......OOOOOOOO......",
                    "....OOYYYYYYYYOO....",
                    "...OYWWWWGGGGGGgO...",
                    "..OYWWGGQQQQGGGGgO..",
                    "..OYWGQOOOOOOQGGgO..",
                    ".OYGGQO......OQGGgO.",
                    ".OYGGQO......OQGggO.",
                    ".OGGGQO......OQGgyO.",
                    ".OGGgQO......OQGyyO.",
                    ".OGggQO......OQgyyO.",
                    ".OGggQO......OQgyyO.",
                    ".OggyQO......OQyyyO.",
                    "..OggyQO....OQyyyO..",
                    "..OggyyOOOOOOQyyO...",
                    "...OgyyyyGGyyyyO....",
                    "....OOyyyQQyyOO.....",
                    "......OOOOOOOO......",
                    "....................",
                    "...................."
                ], pal)
            } else if (root.kind === "note") {
                drawMap([
                    "........OOOOOOOOOOO.",
                    ".......OCCCCCCCCCCcO",
                    ".......OCWWCCCCCCcBO",
                    ".......OCCcCCCCCCBBO",
                    ".......OCcBBBBBBBBbO",
                    ".......OCcBOOOOOBBbO",
                    ".......OCcBO...OBBbO",
                    ".......OCcBO...OBBbO",
                    ".......OCcBO...OBBbO",
                    ".......OCcBO...OBBbO",
                    "....OOOCcBBO..OOBBbO",
                    "...OYYYYGBBO.OYYGGbO",
                    "..OYWWGGggBOOYWWGggO",
                    "..OGGGGGggbOOGGGGggO",
                    "..OggggyyyyOOggggyyO",
                    "...OyyyyyyO..OyyyyO.",
                    "....OOOOOO....OOOO..",
                    "....................",
                    "....................",
                    "...................."
                ], pal)
            } else {
                // Iconic beveled 5-point Sonic Mania Super Star
                drawMap([
                    ".........OO.........",
                    "........OYYO........",
                    "........OYGO........",
                    ".......OYWWgO.......",
                    ".......OYGGgO.......",
                    ".OOOOOOYWGGGgOOOOOO.",
                    "OYYYYYYYWWWWGGGGGggO",
                    ".OYWWGGGGGGGGGGgggO.",
                    "..OYYGGGGGGGGGGyyO..",
                    "...OGGGGGGGGGGyyO...",
                    "....OGGGGGGGyyyO....",
                    "....OGGGGGGyyyyO....",
                    "...OGGGGOOOgyyyyO...",
                    "...OGggO...OgyyyO...",
                    "..OGggO.....OyyyO...",
                    "..OggO.......OyyO...",
                    "..OOO.........OOO...",
                    "....................",
                    "....................",
                    "...................."
                ], pal)
            }
            if (root.kind === "control") {
                drawMap([
                    "....................",
                    "....................",
                    "....OOOO............",
                    "..OOWYGOOOOOOOOOOO..",
                    ".OOSOGgOsssssssssMO.",
                    "..OOSGGOOOOOOOOOOO..",
                    "....OOOO............",
                    "....................",
                    "............OOOO....",
                    "..OOOOOOOOOOWCBOOO..",
                    ".OSSssssssMOOcBOmO..",
                    "..OOOOOOOOOOCBBOOO..",
                    "............OOOO....",
                    "....................",
                    "......OOOO..........",
                    "..OOOOWLEOOOOOOOOO..",
                    ".OSSsOOeEOssssssmO..",
                    "..OOOOLEEOOOOOOOOO..",
                    "......OOOO..........",
                    "...................."
                ], pal)
            }
            if (root.kind === "wifi") {
                drawMap([
                    "....................",
                    "....................",
                    "......OOOOOOOO......",
                    "....OOCccCCccCOO....",
                    "..OOCcOOOBBOOOCcO...",
                    ".OOCcO..OOOO..OcCO..",
                    ".OOBO..OCCCCO..OBO..",
                    "..OO..OCcOOCcO..OO..",
                    ".....OCBO..OBCO.....",
                    ".....OBO.OO.OBO.....",
                    "......O.OWcO.O......",
                    ".......OCcBBO.......",
                    "........OBBO........",
                    ".........OO.........",
                    "........OWGO........",
                    ".......OGggO........",
                    "........OggO........",
                    ".........OO.........",
                    "....................",
                    "...................."
                ], pal)
            }
            if (root.kind === "bluetooth") {
                drawMap([
                    "....................",
                    ".........OOO........",
                    ".........OWCO.......",
                    ".........OCcCO......",
                    ".........OCOcCO.....",
                    "....OO...OCOOcCO....",
                    "...OCCO..OCOOCcO....",
                    "....OCCO.OCOCcO.....",
                    ".....OCCOOCOcO......",
                    "......OCCOCcO.......",
                    ".......OCCcBO.......",
                    "......OBCOCBO.......",
                    ".....OBCOOBOcO......",
                    "....OBBO.OBOBCO.....",
                    "...OBBO..OBOOBCO....",
                    "....OO...OBOOBBO....",
                    ".........OBOBBO.....",
                    ".........OBBBO......",
                    ".........OOOO.......",
                    "...................."
                ], pal)
            }
        }
    }

    // Smooth GPU eclipse disc for "sun" (0 Canvas repaints during brightness drags)
    Item {
        anchors.fill: parent
        clip: true
        visible: root.kind === "sun" && root.displayEclipse > 0.02

        Rectangle {
            readonly property real p: Math.min(parent.width, parent.height) / 20
            readonly property real rad: parent.width * 0.30
            x: parent.width * (0.97 - root.displayEclipse * 0.49) - rad
            y: parent.height * 0.46 - rad
            width: rad * 2
            height: rad * 2
            radius: rad
            color: root.biteColor
            border.color: "#080A16"
            border.width: Math.max(1.5, p * 0.75)
        }
    }
}
