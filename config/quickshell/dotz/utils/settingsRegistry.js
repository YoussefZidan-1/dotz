.pragma library

// Data-driven Settings navigation & search registry.
// Plugins can later append entries here without editing SettingsWindow.qml.

function navItems() {
    return [
        { id: "themes",      label: "THEMES",      icon: "star" },
        { id: "themeengine", label: "OS THEME",    icon: "gear" },
        { id: "plugins",     label: "PLUGINS",     icon: "control" },
        { id: "appearance",  label: "APPEARANCE",  icon: "gear" },
        { id: "clock",       label: "CLOCK & BAR", icon: "bell" },
        { id: "depth",       label: "DEPTH WALL",  icon: "moon" },
        { id: "spotlight",   label: "SPOTLIGHT",   icon: "ring" },
        { id: "alerts",      label: "ALERTS",      icon: "note" },
        { id: "performance", label: "PERFORMANCE", icon: "power" }
    ]
}

function searchIndex(themeCount) {
    return [
        { section: "themes",      title: "Color Themes Gallery",     desc: "Browse " + themeCount + " color-only palettes (Mania Enhanced, Tokyo Night, Catppuccin, Gruvbox...)" },
        { section: "themeengine", title: "System Theme Engine",      desc: "Native C engine syncing Hyprland, GTK, Qt, Kvantum, cursors, terminals, browsers & Electron." },
        { section: "themeengine", title: "Cursor Theme & Size",      desc: "Sync HyprCursor, XCursor, GTK, Qt, xsettingsd, .Xresources & Flatpak." },
        { section: "plugins",     title: "UI, Color & Widget Plugins", desc: "Switch full QML UI shells live (Sonic Mania, Minecraft Classic) and inspect plugins." },
        { section: "appearance",  title: "Reduced Motion",           desc: "Pause ambient spinning rings, twinkling stars, header bob & pulsing dots." },
        { section: "appearance",  title: "Always Show Media Chip",   desc: "Keep Sound Test bar chip visible even when no player is running." },
        { section: "appearance",  title: "Bar Reserve Height",       desc: "Top-edge exclusive zone reserved for tiled windows (px)." },
        { section: "appearance",  title: "Compact Media Threshold",  desc: "Collapse bar media title to bars-only below this width." },
        { section: "clock",       title: "24-Hour Format",           desc: "Synced live across Bar, Hub Clock, and Depth Wallpaper." },
        { section: "clock",       title: "Show Seconds",             desc: "Display ticking seconds inside the pill beside the clock." },
        { section: "clock",       title: "Clock Color Style",        desc: "Cycle between GOLD, CYAN, and RETRO clock gradients." },
        { section: "clock",       title: "Alarms & Stopwatch",       desc: "Manage persistent alarms directly inside the Mania Hub." },
        { section: "clock",       title: "Workspace Style",          desc: "Choose cutout numbers, icons, half-icon peek, or both." },
        { section: "clock",       title: "Show Active Window Title", desc: "Smoothly grows the focused workspace chip without overlapping the clock." },
        { section: "depth",       title: "Enable Depth Wallpaper",   desc: "Layer 1 (BG) -> Layer 2 (Clock/Widgets) -> Layer 3 (FG cutout)." },
        { section: "depth",       title: "Edit Mode (Widgets)",      desc: "Open KDE-style Edit Mode to add Clocks, CAVA & Music widgets." },
        { section: "depth",       title: "Layer 2 Clock Widget",     desc: "Choose Full Clock, Time Only, or Giant Hour Only." },
        { section: "depth",       title: "Cutout Model",             desc: "auto, birefnet-general-lite, isnet-anime, or u2netp." },
        { section: "depth",       title: "Available Wallpapers",     desc: "Switch wallpaper image & regenerate foreground cutout." },
        { section: "spotlight",   title: "Spotlight Max Width",      desc: "Maximum horizontal width of the Smart Spotlight bar." },
        { section: "spotlight",   title: "Max Visible Rows",         desc: "Rows displayed before scrolling." },
        { section: "spotlight",   title: "Emoji Result Cap",         desc: "Maximum emojis shown per query." },
        { section: "spotlight",   title: "Link Preview Circle Size", desc: "Diameter of circular website icons in Clipboard mode." },
        { section: "spotlight",   title: "Clipboard History Limit",  desc: "Max non-favorite entries saved across reboots." },
        { section: "alerts",      title: "Toast Width & Margins",    desc: "Width and top/bottom offset of notification toasts and OSD." },
        { section: "alerts",      title: "Test Alert & Task Manager",desc: "Preview notifications, clear history, or open Task Manager." },
        { section: "performance", title: "Bar Stats Poll Interval",  desc: "CPU/RAM /proc sampling interval (higher = lower CPU)." },
        { section: "performance", title: "Overlay Unload Hold",      desc: "Grace period before destroying closed Drawers GPU buffers." },
        { section: "performance", title: "Idle GC Sweep Delay",      desc: "Wait time after closing overlays before running V4 gc()." },
        { section: "performance", title: "Reset Config Overrides",   desc: "Restore ~/.config/dotz/config.json to built-in defaults." }
    ]
}
