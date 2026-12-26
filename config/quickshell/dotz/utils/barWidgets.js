.pragma library

// Shared declarative Bar / Dock Widget Registry for ALL dotz UI skin plugins.
// Every UI skin (`mania`, `minecraft`, `winxp`, `nier`, `macos`, etc.) declares
// its default `layout: { left: [...], center: [...], right: [...] }` inside its
// `manifest.json`, and user overrides live in `config.json -> plugins.settings.<ui>.layout`.
// No skin needs to hardcode which widgets exist or what order they render in!

var DEFAULT_LAYOUT = {
    left: ["hub", "launcher", "workspaces"],
    center: ["clock"],
    right: ["media", "volume", "control", "notifications"]
}

var WIDGETS = {
    hub: {
        id: "hub",
        label: "Main Menu / Hub",
        icon: "menu",
        action: "toggleDashboard",
        description: "Opens the shell Hub (Home, Calendar, Notes, Pomodoro, Clocks, Sound Test)."
    },
    launcher: {
        id: "launcher",
        label: "Smart Spotlight",
        icon: "star",
        action: "toggleLauncher",
        description: "Opens the unified Spotlight (Apps, Emoji, Kaomoji, Clipboard, Vault, Calc, Commands)."
    },
    settings: {
        id: "settings",
        label: "Settings",
        icon: "gear",
        action: "openSettings",
        description: "Opens dotz Settings."
    },
    workspaces: {
        id: "workspaces",
        label: "Workspaces",
        icon: "grid",
        action: "focusWorkspace",
        description: "Dynamic workspace switcher following bar.workspaceStyle."
    },
    media: {
        id: "media",
        label: "Now Playing",
        icon: "note",
        action: "toggleMediaPopup",
        description: "Compact MPRIS music widget with EQ bars, title, popup controls, and Sound Test link."
    },
    volume: {
        id: "volume",
        label: "Volume",
        icon: "speaker",
        action: "toggleMute",
        description: "Audio volume/mute quick button."
    },
    control: {
        id: "control",
        label: "Control Center",
        icon: "control",
        action: "toggleControlCenter",
        description: "Wi-Fi, Bluetooth, Brightness, Volume, Night Light, DND."
    },
    notifications: {
        id: "notifications",
        label: "Notifications",
        icon: "bell",
        action: "toggleNotifications",
        description: "Notification history & unread counter."
    },
    clock: {
        id: "clock",
        label: "Clock & Date",
        icon: "clock",
        action: "openClock",
        description: "Time & date synchronized with Time.use24h and Time.showSec."
    },
    power: {
        id: "power",
        label: "Power Menu",
        icon: "power",
        action: "togglePower",
        description: "Lock, Suspend, Reboot, Log Out, Power Off."
    },
    separator: {
        id: "separator",
        label: "Divider",
        icon: "",
        action: "",
        description: "Visual divider between dock groups."
    }
}

function resolveLayout(pluginLayout, userOverride) {
    var src = (userOverride && typeof userOverride === "object")
        ? userOverride
        : ((pluginLayout && typeof pluginLayout === "object") ? pluginLayout : DEFAULT_LAYOUT)
    return {
        left: Array.isArray(src.left) ? src.left : DEFAULT_LAYOUT.left,
        center: Array.isArray(src.center) ? src.center : DEFAULT_LAYOUT.center,
        right: Array.isArray(src.right) ? src.right : DEFAULT_LAYOUT.right
    }
}

function meta(widgetId) {
    return WIDGETS[String(widgetId || "")] || null
}

function allIds() {
    var out = []
    for (var k in WIDGETS) out.push(k)
    return out
}

// Shared workspace display rule used by BarWorkspaces, McShell, and future skins.
function workspaceFlags(style, iconUrl) {
    var s = String(style || "halfIcon")
    var hasIcon = !!(iconUrl && String(iconUrl).length > 0)
    var showIcon = hasIcon && (s === "icon" || s === "halfIcon" || s === "numberIcon")
    var showNum = !showIcon || s === "number" || s === "halfIcon" || s === "numberIcon"
    return { showIcon: showIcon, showNum: showNum }
}

// Shared click dispatch for the dock/bar Media widget (L=popup, R=Sound Test, M=play/pause).
function mediaClickAction(isRight, isMiddle) {
    if (isRight) return "soundTest"
    if (isMiddle) return "toggle"
    return "popup"
}
