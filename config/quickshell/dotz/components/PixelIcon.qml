import QtQuick
import qs.theme

// Enhanced 16-bit Sonic Mania pixel-art icons with:
// - Edge-to-edge integer pixel snapping (zero blurry overlaps or uneven cells)
// - Rich 4-tone shading ramp (H highlight, C body, A mid-shade, D deep bevel)
//   derived automatically from `color` / `accentColor` / Theme tokens so every
//   custom JSON theme recolors every icon harmoniously!
// - Supported kinds: speaker, muted, sun, lock, moon, logout, reboot, power,
//   bell, ring, note, star.
Item {
    id: root

    property string kind: "ring"
    property real size: 24
    property color color: Theme.gold
    property color accentColor: Theme.goldDeep
    property color outlineColor: Theme.ink
    property color biteColor: Theme.ink     // color used to "eat" the sun (matches bar bg)
    property real level: 1.0                // for "speaker": 0..1 controls expanding waves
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
    onDisplayEclipseChanged: canvas.requestPaint()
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

            const grid = 16
            const p = Math.min(width, height) / grid
            const ox = (width - p * grid) / 2
            const oy = (height - p * grid) / 2

            // Exact edge-to-edge integer pixel snapping: zero mushy overlaps, zero seams!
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

            // Dynamic 4-tone retro shading ramp (adapts to every Theme automatically!)
            const O = root.outlineColor
            const C = root.color
            const A = root.accentColor
            const H = Qt.lighter(C, 1.38)
            const D = Qt.darker(A, 1.48)
            const W = Theme.white
            const R = Theme.red
            const r = Theme.crimson
            const M = Theme.iconMetalShade
            const MS = Qt.darker(M, 1.35)

            const pal = { "O": O, "W": W, "H": H, "C": C, "A": A, "D": D, "R": R, "r": r, "M": M, "m": MS }

            if (root.kind === "speaker") {
                const w1 = root.level > 0.02
                const w2 = root.level >= 0.35
                const w3 = root.level >= 0.70
                // Layered speaker cone with specular rim + crisp cyan/gold wave arcs
                drawMap([
                    "................",
                    "......OO........",
                    ".....OHO...." + (w3 ? "O..." : "...."),
                    "....OHCO..." + (w2 ? "O." : "..") + (w3 ? "HO." : "..."),
                    ".OOOCHCO.." + (w1 ? "O." : "..") + (w2 ? "HO" : "..") + (w3 ? "CO" : ".."),
                    "OHWHCCCO." + (w1 ? "HO" : "..") + (w2 ? "CO" : "..") + (w3 ? ".CO" : "..."),
                    "OCWHCCCO." + (w1 ? "CO" : "..") + (w2 ? "CO" : "..") + (w3 ? ".CO" : "..."),
                    "OCCCCCCO." + (w1 ? "CO" : "..") + (w2 ? "CO" : "..") + (w3 ? ".CO" : "..."),
                    "OCCCAACO." + (w1 ? "AO" : "..") + (w2 ? "AO" : "..") + (w3 ? ".AO" : "..."),
                    "OAAADAAO." + (w1 ? "AO" : "..") + (w2 ? "AO" : "..") + (w3 ? ".AO" : "..."),
                    ".OOODAAO.." + (w1 ? "O." : "..") + (w2 ? "AO" : "..") + (w3 ? "AO" : ".."),
                    "....ODAO..." + (w2 ? "O." : "..") + (w3 ? "DO." : "..."),
                    ".....ODO...." + (w3 ? "O..." : "...."),
                    "......OO........",
                    "................",
                    "................"
                ], pal)
            } else if (root.kind === "muted") {
                // Cool silver speaker cone + bold crimson X badge
                drawMap([
                    "................",
                    "......OO........",
                    ".....OWO........",
                    "....OWMO........",
                    ".OOOWMMO..OO..OO",
                    "OWWWMMMO.ORROrRO",
                    "OWMMMMMO..ORrRO.",
                    "OMMMMMMO...ORO..",
                    "OMMMMmmO..ORrRO.",
                    "OmmmmmMO.ORrORrO",
                    ".OOOmDDO..OO..OO",
                    "....ODDO........",
                    ".....ODO........",
                    "......OO........",
                    "................",
                    "................"
                ], pal)
            } else if (root.kind === "sun") {
                // Balanced radiant sun with crisp top-left glint and warm shaded rim
                drawMap([
                    ".......OO.......",
                    "..O...OHHO...O..",
                    ".OHO..OCCO..OAO.",
                    "..OO..OOOO..OO..",
                    "....OOHHHHOO....",
                    "...OHWWHCCCAO...",
                    "OO.OHWCCCCCCAO.O",
                    "OHO.OCCCCCCCCO.A",
                    "OAO.OCCCCCCAAO.D",
                    "OO..OAAAAADAAO.O",
                    "...OOADDDDDDOO..",
                    "..O...OOOO...O..",
                    ".OAO..OAAO..ODO.",
                    "..O...ODDO...O..",
                    ".......OO.......",
                    "................"
                ], pal)

                // Smooth eclipse bite disc eating the sun as brightness drops
                const eat = root.displayEclipse
                if (eat > 0.02) {
                    const rad = width * 0.33
                    const cy = height * 0.46
                    const cx = width * (0.97 - eat * 0.49)
                    ctx.save()
                    ctx.beginPath()
                    ctx.arc(cx, cy, rad, 0, Math.PI * 2)
                    ctx.fillStyle = root.biteColor
                    ctx.fill()
                    ctx.lineWidth = Math.max(1.5, p * 0.65)
                    ctx.strokeStyle = root.outlineColor
                    ctx.stroke()
                    ctx.restore()
                }
            } else if (root.kind === "lock") {
                // Metallic arched shackle + beveled padlock body + recessed keyhole
                drawMap([
                    ".....OOOOOO.....",
                    "....OHMMMMHO....",
                    "...OHMO..OMmO...",
                    "...OMMO..OmmO...",
                    "...OMMO..OmmO...",
                    "..OOOOOOOOOOOO..",
                    ".OHHHHHHHHHHHHO.",
                    ".OHWWCCCCCCCCAO.",
                    ".OHCCCOOCCAAADO.",
                    ".OCCCCOCCAAAADO.",
                    ".OCCCCCOOCAAADO.",
                    ".OCCCCCOOCAAADO.",
                    ".OAAAAADDDAAADO.",
                    ".ODDDDDDDDDDDDO.",
                    "..OOOOOOOOOOOO..",
                    "................"
                ], pal)
            } else if (root.kind === "moon") {
                // Smooth shaded crescent moon + tiny twinkling pixel star
                drawMap([
                    "......OOOOOO....",
                    "....OOHHHHHHOO..",
                    "...OHWWHCCCAOO..",
                    "..OHWWCCOO..O...",
                    "..OHCCOO........",
                    ".OHCCO......O...",
                    ".OCCCO.....OHO..",
                    ".OCCCO......O...",
                    ".OCAAO..........",
                    ".OAAAO....O.....",
                    "..OAAAO..OAO....",
                    "..OAAAAOOAAO....",
                    "...OADDDAAO.....",
                    "....OOODDOO.....",
                    "......OOOO......",
                    "................"
                ], pal)
            } else if (root.kind === "logout") {
                // Recessed door frame + crisp beveled exit arrow
                drawMap([
                    ".OOOOOOOOO......",
                    ".OHHHHHHHO......",
                    ".OHWCCCCAO..OO..",
                    ".OHCCCCAAO..OHO.",
                    ".OCCCCOO.OOOOHCO",
                    ".OCCCO...OHWWCCO",
                    ".OCCCO...OHWWCCO",
                    ".OCAAO...OCAAAAO",
                    ".OAAAOOO.OOODADO",
                    ".OAAAAAAAO..ODO.",
                    ".OADDDDDDO..OO..",
                    ".ODDDDDDDO......",
                    ".ODDDDDDDO......",
                    ".OOOOOOOOO......",
                    "................",
                    "................"
                ], pal)
            } else if (root.kind === "reboot") {
                // Circular reload arrow with highlight arc and crisp arrowhead
                drawMap([
                    ".....OOOOOO..O..",
                    "...OOHHHHHHOOO..",
                    "..OHWWHCCCCCCO..",
                    ".OHWCCOOCCAAAO..",
                    ".OHCCO..OOOOOO..",
                    "OHCCO...........",
                    "OCCCO...........",
                    "OAAAO.....OOOOO.",
                    ".OAAAO...OAAAAO.",
                    ".OADAAOOOAAAADO.",
                    "..OADDDDDDDDDO..",
                    "...OODDDDDDDOO..",
                    ".....OOOOOOO....",
                    "................",
                    "................",
                    "................"
                ], pal)
            } else if (root.kind === "power") {
                // Crisp power glyph with bevel highlight and vertical stem accent
                drawMap([
                    "......OOOO......",
                    "......OHHO......",
                    "...O..OWWO..O...",
                    "..OHHOOCCOOHAO..",
                    ".OHWOOOCCOOCCAO.",
                    ".OHCO.OCCO.OCAO.",
                    "OHCCO.OAAO.OCCAO",
                    "OCCCO.ODDO.OCAAO",
                    "OCAAO..OO..OAAAO",
                    ".OAAO......OADO.",
                    ".OADAO....ODADO.",
                    "..OADDOOOODDAO..",
                    "...OODDDDDDOO...",
                    ".....OOOOOO.....",
                    "................",
                    "................"
                ], pal)
            } else if (root.kind === "bell") {
                // Glossy golden bell dome with flared rim & clapper shadow
                drawMap([
                    ".......OO.......",
                    "......OHHO......",
                    "....OOHHHHOO....",
                    "...OHWWCCCCOO...",
                    "...OHWCCCCCCAO..",
                    "..OHWCCCCCCAAO..",
                    "..OHCCCCCCAAAO..",
                    "..OCCCCCCCAAAO..",
                    "..OCCCCCCAAAADO.",
                    ".OHCCCCCCAAAADO.",
                    ".OAAADDDDDDDDAO.",
                    "OODDDDDDDDDDDDOO",
                    ".OOOOOOOOOOOOOO.",
                    "......OAAO......",
                    ".......OO.......",
                    "................"
                ], pal)
            } else if (root.kind === "ring") {
                // Iconic Sonic Mania golden ring with crisp diagonal specular gleam
                drawMap([
                    ".....OOOOOO.....",
                    "...OOHHHHHHOO...",
                    "..OHWWHCCCCAAO..",
                    ".OHWCOOOOCCAAAO.",
                    ".OHWO....OCAAAO.",
                    "OHWCO....OCCAAAO",
                    "OCCCO....OCCAAAO",
                    "OCCCO....OCAAAAO",
                    "OCAAO....OCAAADO",
                    "OAAAO....OAAAADO",
                    ".OAAOO..OOAADDO.",
                    ".OAAAOOOOAADDO..",
                    "..OADDDDDDDDO...",
                    "...OODDDDDDOO...",
                    ".....OOOOOO.....",
                    "................"
                ], pal)
            } else if (root.kind === "note") {
                // Shaded double eighth note with bright top beam
                drawMap([
                    "......OOOOOOOOO.",
                    ".....OHHHHHHHHO.",
                    ".....OHWWCCCCAO.",
                    ".....OCCCCAAAAO.",
                    ".....OCCOOOOADO.",
                    ".....OCCO..OAAO.",
                    ".....OCAO..OAAO.",
                    ".....OAAO..ODAO.",
                    "...OOOAAO.OODAO.",
                    "..OHWWCAOOHWCAO.",
                    "..OHCCAAOOHCAAO.",
                    "..OADDDDO.ODDDO.",
                    "...OOOOO...OOO..",
                    "................",
                    "................",
                    "................"
                ], pal)
            } else {
                // Crisp beveled 5-point pixel star
                drawMap([
                    ".......OO.......",
                    "......OHHO......",
                    "......OHCO......",
                    ".....OHWWCO.....",
                    ".OOOOHWWCCCOOOO.",
                    "OHHHHHHHHHHAAAO.",
                    ".OHWWCCCCCCAAO..",
                    "..OCCCCCCCCADO..",
                    "...OCCCCCCADO...",
                    "...OAAAACAAADO..",
                    "..OAAAO..OADAO..",
                    "..OADO....ODDO..",
                    ".OADO......ODDO.",
                    ".OOO........OOO.",
                    "................",
                    "................"
                ], pal)
            }
        }
    }
}
