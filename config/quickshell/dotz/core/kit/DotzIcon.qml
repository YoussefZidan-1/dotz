import QtQuick
import qs.theme

// Neutral core Kit Icon — semantic glyph renderer (zero hardcoded pixel art ramps).
Text {
    id: root

    property string kind: "star"
    property real size: 16
    property real level: 1.0
    property bool eclipse: false

    color: Theme.uiText
    font.family: Theme.uiMonoFamily
    font.pixelSize: Math.max(10, Math.round(root.size))
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    width: root.size
    height: root.size
    textFormat: Text.PlainText

    text: {
        switch (root.kind) {
            case "menu":      return "≡"
            case "search":    return "⌕"
            case "settings":  return "⚙"
            case "gear":      return "⚙"
            case "wifi":      return "◔"
            case "bluetooth": return "ᛒ"
            case "volume":    return "♪"
            case "muted":     return "✕"
            case "mic":       return "◉"
            case "sun":       return "☀"
            case "moon":      return "☾"
            case "lock":      return "▣"
            case "unlock":    return "▢"
            case "power":     return "⏻"
            case "reboot":    return "↻"
            case "logout":    return "↪"
            case "bell":      return "◈"
            case "note":      return "✎"
            case "star":      return "★"
            case "ring":      return "○"
            case "control":   return "⊞"
            case "camera":    return "◎"
            case "trash":     return "⌫"
            case "close":     return "✕"
            case "check":     return "✓"
            case "warning":   return "!"
            default:          return "•"
        }
    }
}
