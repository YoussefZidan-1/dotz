.pragma library

// Single data-driven registry for the dotz Settings application.
// Drives sidebar groups, section aliases, unified Ctrl+F search (with keywords,
// rowId jump targets, and auto-expand flags), shortcut cheat sheet, and option
// metadata (cutout models, palette schemes, performance presets).

function navGroups() {
    return [
        {
            id: "overview",
            label: "OVERVIEW",
            items: [
                { id: "home", label: "Home", icon: "star", subtitle: "Quick summary of your desktop and common toggles." }
            ]
        },
        {
            id: "personalize",
            label: "PERSONALIZE",
            items: [
                { id: "themes", label: "Look & Themes", icon: "ring", subtitle: "Pick a color palette or generate one from your wallpaper." },
                { id: "desktop_bar", label: "Desktop & Bar", icon: "control", subtitle: "Choose your shell skin, bar widgets, workspaces, and clock." },
                { id: "wallpaper", label: "Wallpaper", icon: "moon", subtitle: "Pick a wallpaper and configure 3-layer depth pop-out." },
                { id: "system_apps", label: "System Apps", icon: "gear", subtitle: "Sync your dotz theme to GTK, Qt, terminals, cursors, and windows." }
            ]
        },
        {
            id: "experience",
            label: "EXPERIENCE",
            items: [
                { id: "launcher", label: "Launcher & Clip", icon: "clipboard", subtitle: "Configure Smart Spotlight, clipboard history, images, and OCR." },
                { id: "notifications", label: "Notifications", icon: "bell", subtitle: "Manage Do Not Disturb, muted apps, sizing, and history." }
            ]
        },
        {
            id: "system",
            label: "SYSTEM",
            items: [
                { id: "performance", label: "Performance", icon: "power", subtitle: "Balance smoothness, battery life, motion, and memory cleanup." },
                { id: "shortcuts", label: "Shortcuts", icon: "lock", subtitle: "Reference all global shortcuts, Spotlight prefixes, and gestures." }
            ]
        }
    ]
}

function navItems() {
    var groups = navGroups()
    var out = []
    for (var i = 0; i < groups.length; i++) {
        var items = groups[i].items
        for (var j = 0; j < items.length; j++) out.push(items[j])
    }
    return out
}

function sectionMeta(id) {
    var items = navItems()
    var target = resolveSection(id)
    for (var i = 0; i < items.length; i++) {
        if (items[i].id === target) return items[i]
    }
    return items[0]
}

var SECTION_ALIASES = {
    home: "home",
    themes: "themes",
    themeengine: "system_apps",
    system_apps: "system_apps",
    plugins: "desktop_bar",
    appearance: "desktop_bar",
    clock: "desktop_bar",
    desktop_bar: "desktop_bar",
    depth: "wallpaper",
    wallpaper: "wallpaper",
    spotlight: "launcher",
    launcher: "launcher",
    alerts: "notifications",
    notifications: "notifications",
    performance: "performance",
    shortcuts: "shortcuts"
}

var ALIAS_ROW_TARGETS = {
    plugins: "skin_picker",
    clock: "clock_section",
    appearance: "bar_section"
}

function resolveSection(id) {
    var key = String(id || "").toLowerCase()
    return SECTION_ALIASES[key] || "home"
}

function resolveTargetRow(id) {
    var key = String(id || "").toLowerCase()
    return ALIAS_ROW_TARGETS[key] || ""
}

function cutoutModels() {
    return [
        { id: "auto", label: "Smart Auto", desc: "Fast crisp edge cut; falls back to AI for photos." },
        { id: "birefnet-general-lite", label: "AI Balanced", desc: "Best all-round subject separation for real photos." },
        { id: "isnet-anime", label: "Anime & Art", desc: "Tuned for illustrations, characters, and sharp lines." },
        { id: "u2netp", label: "Fast Lite", desc: "Lightweight AI model for quick cuts on low power." }
    ]
}

function paletteSchemes() {
    return [
        { id: "tonal", label: "Balanced", desc: "Natural tonal harmony inspired by Material You." },
        { id: "vibrant", label: "Vibrant", desc: "Punchy accents pulled from the boldest colors." },
        { id: "pastel", label: "Soft Pastel", desc: "Calm, gentle saturation for softer contrast." },
        { id: "monochrome", label: "Monochrome", desc: "Minimal grayscale tones with subtle tint." },
        { id: "fidelity", label: "True Colors", desc: "Stays closest to the exact wallpaper hues." }
    ]
}

function perfPresets() {
    return [
        {
            id: "smooth",
            label: "Smooth",
            desc: "Balanced refresh rates, full animations, and responsive overlays.",
            values: {
                "stats.intervalMs": 2000,
                "motion.reduced": false,
                "motion.ambientRings": true,
                "motion.overlayUnloadHoldMs": 320,
                "motion.idleGcDelayMs": 2500
            }
        },
        {
            id: "battery",
            label: "Battery Saver",
            desc: "Slower meter polling, reduced motion, and faster memory cleanup.",
            values: {
                "stats.intervalMs": 5000,
                "motion.reduced": true,
                "motion.ambientRings": false,
                "motion.overlayUnloadHoldMs": 120,
                "motion.idleGcDelayMs": 1000
            }
        },
        {
            id: "snappy",
            label: "Snappy",
            desc: "Fast live meters and longer overlay cache for instant reopen.",
            values: {
                "stats.intervalMs": 1500,
                "motion.reduced": false,
                "motion.ambientRings": true,
                "motion.overlayUnloadHoldMs": 700,
                "motion.idleGcDelayMs": 4000
            }
        }
    ]
}

function shortcutsData() {
    return [
        {
            group: "Shell Hotkeys",
            items: [
                { keys: "dotz:toggleDashboard", title: "Main Hub", desc: "Open Home, Calendar, Notes, Pomodoro, Clocks & Sound Test." },
                { keys: "dotz:toggleLauncher", title: "Smart Spotlight", desc: "Search apps, files, math, emoji, clipboard & commands." },
                { keys: "dotz:toggleClipboard", title: "Clipboard History", desc: "Jump straight to copied text, images, colors & links." },
                { keys: "dotz:toggleFavorites", title: "Favorites Vault", desc: "Open pinned & encrypted password-locked clipboard items." },
                { keys: "dotz:toggleEmoji", title: "Emoji Picker", desc: "Search 1,900+ emojis and kaomojis instantly." },
                { keys: "dotz:toggleKaomoji", title: "Kaomoji Picker", desc: "Search 1,500+ text faces." },
                { keys: "dotz:toggleCalc", title: "Calculator", desc: "Instant math & unit conversions (e.g. 100 km to mi)." },
                { keys: "dotz:toggleCommands", title: "Command Palette", desc: "Run shell actions directly from Spotlight." },
                { keys: "dotz:toggleControlCenter", title: "Control Center", desc: "Wi-Fi, Bluetooth, Brightness, Audio, Mixer & Capture." },
                { keys: "dotz:toggleNotifications", title: "Notification Center", desc: "View history, search, mute apps, or toggle DND." },
                { keys: "dotz:toggleWallpaperPicker", title: "Wallpaper Picker", desc: "Browse wallpapers, pair moods & toggle depth." },
                { keys: "dotz:toggleThemePicker", title: "Theme Picker", desc: "Live-preview & switch color themes." },
                { keys: "dotz:toggleEditMode", title: "Depth Widget Edit Mode", desc: "Drag, resize, add & restyle desktop widgets." },
                { keys: "dotz:toggleDepth", title: "Toggle Depth Effect", desc: "Enable or disable the 3-layer foreground cutout." },
                { keys: "dotz:toggleSettings", title: "Settings Window", desc: "Open or focus this Settings window." },
                { keys: "dotz:toggleTaskManager", title: "Task Manager", desc: "Processes, graphs, startup apps & systemd services." },
                { keys: "dotz:captureRegion", title: "Screenshot Region", desc: "Capture a selected area (PNG to clipboard & file)." },
                { keys: "dotz:captureScreen", title: "Screenshot Screen", desc: "Capture the full active monitor." },
                { keys: "dotz:captureWindow", title: "Screenshot Window", desc: "Capture the currently focused window." },
                { keys: "dotz:toggleRecording", title: "Screen Record", desc: "Start or stop 60fps screen recording." },
                { keys: "dotz:toggleMicMute", title: "Mute Microphone", desc: "Toggle default mic mute with live OSD." },
                { keys: "dotz:lock", title: "Lock Screen", desc: "Native Wayland PAM lock screen." },
                { keys: "dotz:togglePower", title: "Power Menu", desc: "Suspend, Reboot, Log Out, or Power Off." }
            ]
        },
        {
            group: "Spotlight Smart Prefixes & Keys",
            items: [
                { keys: "@", title: "Open Windows", desc: "Switch, float, fullscreen, pin, or close running windows." },
                { keys: "f  / ~/ / /", title: "File Search", desc: "Fast offline file search via fd (fallback: find)." },
                { keys: "? / !g !gh !yt !arch !w !ddg", title: "Web Bangs", desc: "Open detached browser search using your default or chosen bang." },
                { keys: "s  / ;", title: "Snippets", desc: "Expand {{date}}, {{time}}, {{datetime}}, {{uuid}}, {{clipboard}}." },
                { keys: "n  / al  / nf ", title: "Notes, Alarms & Alerts", desc: "Jump to notes, toggle alarms, or copy saved notifications." },
                { keys: "ssh  / kill  / pkg  / svc  / $ ", title: "System Providers", desc: "SSH hosts, kill processes, pacman info, systemd user units, run shell." },
                { keys: ":", title: "Emoji Mode", desc: "Type :fire, :heart, :star, etc." },
                { keys: "kao ", title: "Kaomoji Mode", desc: "Search expressive text faces." },
                { keys: "clip ", title: "Clipboard Mode", desc: "Supports #img, #link, #color, #code, #jwt, #epoch, #tag:, #fav, #secret." },
                { keys: "fav ", title: "Vault Mode", desc: "Pinned and Argon2id-encrypted favorites only." },
                { keys: "=", title: "Calculator, NLP & Units", desc: "Tape, ans, loan, quad, prime, chmod, bmi, stats, 100 km to mi." },
                { keys: ">", title: "Commands Mode", desc: "Quick actions, >note, >theme, >skin, toggles & screenshots." },
                { keys: "Tab / Shift+Tab", title: "Cycle Modes", desc: "Step through Spotlight modes without leaving the keyboard." },
                { keys: "Ctrl+K / Ctrl+Y", title: "Actions & Quick Look", desc: "Open universal action panel or side preview pane." },
                { keys: "Ctrl+Space / Ctrl+M / Ctrl+E / Ctrl+T", title: "Clipboard Studio", desc: "Paste Stack, mark/compare diff, inline edit, or edit tags." },
                { keys: "Ctrl+D / Ctrl+S / Ctrl+O / Ctrl+R", title: "Clipboard Actions", desc: "Delete unlocked item, toggle favorite, open URL, or reset." },
                { keys: "Alt+Up / Alt+Down", title: "Query History", desc: "Step backward and forward through previous Spotlight queries." },
                { keys: "Ctrl+1..8", title: "Clipboard Filters", desc: "Switch All, Img, Link, Code, Color, JWT, Secrets, or Fav." }
            ]
        },
        {
            group: "Mouse & Gestures",
            items: [
                { keys: "Wheel on Workspaces", title: "Switch Workspace", desc: "Scroll up/down on bar workspace chips." },
                { keys: "Click / Mid / Right Bell", title: "Alerts & DND", desc: "Left opens history, middle toggles DND, right marks read." },
                { keys: "Click / Mid / Right Media", title: "Media Chip", desc: "Left opens mini popup, middle plays/pauses, right opens Sound Test." },
                { keys: "Wheel on Speaker", title: "Adjust Volume", desc: "Scroll directly on the dock speaker icon." },
                { keys: "Triple-Click Widget", title: "Edit Desktop", desc: "Jump straight into Depth Edit Mode on any desktop widget." },
                { keys: "Swipe Card Right", title: "Dismiss Alert", desc: "Swipe a notification card horizontally to delete it." },
                { keys: "Wheel on Calendar", title: "Change Month", desc: "Scroll on the month grid to step backward or forward." }
            ]
        }
    ]
}

function searchIndex(themeCount, pluginSettings) {
    var base = [
        // Home
        { section: "home", rowId: "home_hero", advanced: false, title: "Desktop Overview", desc: "See active skin, theme, wallpaper, and quick toggles.", keywords: ["overview", "summary", "home", "dashboard", "quick"] },
        // Look & Themes
        { section: "themes", rowId: "theme_gallery", advanced: false, title: "Color Themes Gallery", desc: "Browse " + themeCount + " palettes with Dark, Light, and Custom filters.", keywords: ["palette", "colors", "dark", "light", "custom", "skin", "catppuccin", "tokyo", "gruvbox", "retro"] },
        { section: "themes", rowId: "wallpaper_extract", advanced: false, title: "Create Theme from Wallpaper", desc: "Generate an adaptive color palette from your wallpaper.", keywords: ["extract", "generate", "material", "oklch", "wallpaper", "adaptive", "auto"] },
        // Desktop & Bar
        { section: "desktop_bar", rowId: "skin_picker", advanced: false, title: "Desktop Shell Style (UI Skins)", desc: "Switch full shell look live between installed UI skins and user plugins.", keywords: ["skin", "plugin", "ui", "shell", "style", "layout", "glass", "pixel"] },
        { section: "desktop_bar", rowId: "bar_autohide", advanced: false, title: "Auto-Hide Bar / Hotbar", desc: "Slide the bar away when idle and reveal on edge hover.", keywords: ["hide", "autohide", "dock", "taskbar", "hotbar", "bar", "edge"] },
        { section: "desktop_bar", rowId: "bar_media", advanced: false, title: "Show Music Player Chip", desc: "Keep the compact Now Playing chip visible on the bar.", keywords: ["music", "media", "mpris", "player", "song", "bar", "chip"] },
        { section: "desktop_bar", rowId: "bar_layout", advanced: false, title: "Bar & Dock Widget Layout", desc: "Toggle, reorder, and move widgets across Left, Center, and Right sections.", keywords: ["layout", "order", "reorder", "widgets", "dock", "bar", "left", "center", "right"] },
        { section: "desktop_bar", rowId: "bar_reserve", advanced: true, title: "Bar Height (Reserve Zone)", desc: "Space reserved so maximized windows do not slide behind the bar.", keywords: ["height", "reserve", "exclusive", "margin", "gap", "size"] },
        { section: "desktop_bar", rowId: "bar_compact_media", advanced: true, title: "Compact Media Width", desc: "Collapse bar media title below this width.", keywords: ["compact", "narrow", "width", "collapse", "media"] },
        { section: "desktop_bar", rowId: "workspace_style", advanced: false, title: "Workspace Chip Style", desc: "Choose Number, Icon, Split half-icon, or Both.", keywords: ["workspaces", "virtual", "desktop", "icons", "numbers", "split", "half"] },
        { section: "desktop_bar", rowId: "workspace_title", advanced: false, title: "Expand Active Window Title", desc: "Grow the focused workspace chip to show the active window title.", keywords: ["title", "window", "workspace", "active", "expand"] },
        { section: "desktop_bar", rowId: "workspace_title_w", advanced: false, title: "Max Title Width", desc: "Maximum extra width allocated to the active window title.", keywords: ["title", "width", "workspace", "max"] },
        { section: "desktop_bar", rowId: "clock_section", advanced: false, title: "24-Hour Clock Format", desc: "Switch between 24-hour and 12-hour AM/PM time everywhere.", keywords: ["24h", "12h", "am", "pm", "time", "clock", "hour", "format"] },
        { section: "desktop_bar", rowId: "clock_seconds", advanced: false, title: "Show Seconds", desc: "Display ticking seconds beside the clock.", keywords: ["seconds", "tick", "clock", "time"] },
        { section: "desktop_bar", rowId: "clock_style", advanced: false, title: "Clock Color Style", desc: "Pick Gold, Cyan, or Retro clock gradient.", keywords: ["clock", "color", "gold", "cyan", "retro", "gradient"] },
        { section: "desktop_bar", rowId: "clock_alarms", advanced: false, title: "Alarms & Stopwatch", desc: "Manage persistent alarms inside the Hub.", keywords: ["alarm", "stopwatch", "timer", "wake", "clock"] },
        { section: "desktop_bar", rowId: "extensions_drawer", advanced: true, title: "Manage Extensions & Plugins", desc: "View installed color/widget plugins and rescan user folder.", keywords: ["extension", "plugin", "color", "widget", "rescan", "manifest"] },
        // Wallpaper
        { section: "wallpaper", rowId: "wall_grid", advanced: false, title: "Wallpaper Gallery", desc: "Pick from bundled and ~/Wallpapers thumbnails.", keywords: ["wallpaper", "background", "image", "picture", "gallery"] },
        { section: "wallpaper", rowId: "depth_enable", advanced: false, title: "3-Layer Depth Effect", desc: "Place clocks and widgets cleanly behind the wallpaper subject.", keywords: ["depth", "cutout", "3d", "layer", "foreground", "subject"] },
        { section: "wallpaper", rowId: "depth_model", advanced: false, title: "Cutout Quality Model", desc: "Smart Auto, AI Balanced, Anime & Art, or Fast Lite.", keywords: ["model", "cutout", "rembg", "birefnet", "anime", "u2net", "ai", "quality"] },
        { section: "wallpaper", rowId: "depth_clock_quick", advanced: true, title: "Quick Clock Widget Controls", desc: "Adjust clock style, visibility, scale, opacity, or reset position.", keywords: ["clock", "position", "scale", "opacity", "reset", "widget", "depth"] },
        // System Apps
        { section: "system_apps", rowId: "sys_sync", advanced: false, title: "Sync Theme to Other Apps", desc: "Master switch to apply dotz themes across GTK, Qt, terminals, and Hyprland.", keywords: ["sync", "os", "gtk", "qt", "kitty", "terminal", "hyprland", "dark mode", "apps", "theme engine"] },
        { section: "system_apps", rowId: "sys_accent", advanced: false, title: "Accent Color Override", desc: "Pick a custom accent swatch or #HEX color.", keywords: ["accent", "hex", "color", "override", "tint"] },
        { section: "system_apps", rowId: "sys_cursor", advanced: false, title: "Cursor Theme & Size", desc: "Choose and preview installed cursor packs and pointer size.", keywords: ["cursor", "mouse", "pointer", "hyprcursor", "xcursor", "size"] },
        { section: "system_apps", rowId: "sys_icons", advanced: false, title: "Icon Pack", desc: "Pick the system icon theme for apps and folders.", keywords: ["icon", "pack", "folder", "papirus", "breeze", "adwaita"] },
        { section: "system_apps", rowId: "sys_gtk", advanced: false, title: "App Theme (GTK)", desc: "Choose the GTK 3/4 app theme.", keywords: ["gtk", "app", "theme", "window", "colloid", "adwaita"] },
        { section: "system_apps", rowId: "sys_font", advanced: false, title: "Font Size", desc: "Global UI font size synced to desktop toolkits.", keywords: ["font", "text", "size", "typography"] },
        { section: "system_apps", rowId: "sys_windows", advanced: false, title: "Window Corners, Borders & Gaps", desc: "Customize rounding, border thickness, and inner/outer gaps.", keywords: ["rounding", "corner", "radius", "border", "gaps", "inner", "outer", "hyprland"] },
        { section: "system_apps", rowId: "sys_blur", advanced: false, title: "Window Blur & Shadows", desc: "Toggle compositor blur and drop shadows.", keywords: ["blur", "shadow", "glass", "hyprland", "effects"] },
        { section: "system_apps", rowId: "sys_term_dark", advanced: false, title: "Keep Terminals Dark", desc: "Use a dark terminal palette even on light desktop themes.", keywords: ["terminal", "dark", "kitty", "foot", "alacritty", "opacity"] },
        { section: "system_apps", rowId: "sys_term_opacity", advanced: false, title: "Terminal Transparency", desc: "Set terminal background opacity percentage.", keywords: ["terminal", "opacity", "transparent", "alpha", "kitty"] },
        { section: "system_apps", rowId: "sys_media_accent", advanced: false, title: "Match Accent to Album Art", desc: "Dynamically tint desktop accent from the playing song cover.", keywords: ["album", "cover", "art", "music", "media", "accent", "dynamic"] },
        { section: "system_apps", rowId: "sys_schedule", advanced: false, title: "Auto Day / Night Schedule", desc: "Automatically swap light and dark themes on a schedule.", keywords: ["schedule", "day", "night", "auto", "sun", "hour"] },
        { section: "system_apps", rowId: "sys_targets", advanced: true, title: "App Targets (Advanced)", desc: "Choose which apps receive theme sync updates.", keywords: ["target", "kvantum", "kde", "discord", "vesktop", "zed", "browser", "flatpak", "editor", "neovim", "tmux"] },
        { section: "system_apps", rowId: "sys_doctor", advanced: true, title: "Health Check & Diagnostics", desc: "Inspect installed tools, synced files, and app wiring.", keywords: ["doctor", "health", "check", "diagnostic", "missing", "wiring", "fix"] },
        // Launcher & Clipboard
        { section: "launcher", rowId: "spot_width", advanced: false, title: "Spotlight Panel Width", desc: "Maximum width of the Smart Spotlight launcher.", keywords: ["launcher", "spotlight", "width", "size", "panel"] },
        { section: "launcher", rowId: "spot_bang", advanced: false, title: "Default Web Search Bang", desc: "Choose default engine for ? and fallback web searches.", keywords: ["web", "bang", "search", "google", "ddg", "github", "spotlight", "default"] },
        { section: "launcher", rowId: "clip_enter_paste", advanced: false, title: "Enter Pastes Directly", desc: "Type Ctrl+V automatically via wtype after activating a clip.", keywords: ["paste", "enter", "wtype", "direct", "clipboard"] },
        { section: "launcher", rowId: "clip_secret_policy", advanced: false, title: "Secret Shield Policy", desc: "Warn, expire ephemerally (60s), prompt lock, or ignore detected secrets.", keywords: ["secret", "password", "token", "shield", "policy", "ephemeral", "vault"] },
        { section: "launcher", rowId: "spot_rows", advanced: false, title: "Visible Rows", desc: "How many results show before scrolling.", keywords: ["rows", "results", "height", "launcher", "spotlight"] },
        { section: "launcher", rowId: "spot_emoji", advanced: false, title: "Emoji Result Cap", desc: "Maximum emoji matches per search query.", keywords: ["emoji", "kaomoji", "limit", "cap"] },
        { section: "launcher", rowId: "spot_link_sz", advanced: false, title: "Website Icon Size", desc: "Diameter of website favicons in Clipboard history.", keywords: ["favicon", "icon", "link", "website", "url", "size"] },
        { section: "launcher", rowId: "clip_limit", advanced: false, title: "Clipboard History Limit", desc: "Max non-favorite items saved across reboots.", keywords: ["clipboard", "history", "limit", "max", "entries"] },
        { section: "launcher", rowId: "clip_preview", advanced: false, title: "Show Preview Pane", desc: "Show side preview for images, links, colors, QR, and code.", keywords: ["preview", "pane", "side", "clipboard", "qr", "image"] },
        { section: "launcher", rowId: "clip_images", advanced: false, title: "Save Copied Images", desc: "Store Wayland clipboard screenshots and images locally.", keywords: ["image", "picture", "screenshot", "png", "clipboard", "save"] },
        { section: "launcher", rowId: "clip_max_img", advanced: false, title: "Max Saved Images", desc: "Cap how many copied images are kept on disk.", keywords: ["image", "cap", "max", "limit", "disk", "clipboard"] },
        { section: "launcher", rowId: "clip_ocr", advanced: false, title: "Auto-Read Text in Images (OCR)", desc: "Extract searchable text from copied images with Tesseract.", keywords: ["ocr", "tesseract", "text", "image", "read", "scan", "search"] },
        { section: "launcher", rowId: "clip_clear", advanced: false, title: "Clear Clipboard History", desc: "Remove non-favorite entries while keeping Favorites Vault safe.", keywords: ["clear", "delete", "clean", "wipe", "clipboard", "vault", "privacy"] },
        // Notifications
        { section: "notifications", rowId: "notif_dnd", advanced: false, title: "Do Not Disturb (DND)", desc: "Mute popup toasts while still saving notifications to history.", keywords: ["dnd", "mute", "silent", "quiet", "focus", "notifications"] },
        { section: "notifications", rowId: "notif_timeout", advanced: false, title: "Notification Timer", desc: "Auto-dismiss delay for popup notification toasts (2–30 seconds).", keywords: ["timer", "timeout", "duration", "expire", "auto-dismiss", "dismiss", "seconds", "toast", "notifications"] },
        { section: "notifications", rowId: "notif_muted_apps", advanced: false, title: "Muted Apps", desc: "View and unmute apps you muted from Notification Center.", keywords: ["muted", "app", "block", "silence", "unmute", "notifications"] },
        { section: "notifications", rowId: "notif_size", advanced: false, title: "Toast Width & Margins", desc: "Control notification width, top offset, and OSD bottom offset.", keywords: ["toast", "width", "margin", "top", "bottom", "osd", "position", "size"] },
        { section: "notifications", rowId: "notif_clear", advanced: false, title: "Clear Notification History", desc: "Delete all saved alerts from history.", keywords: ["clear", "delete", "history", "alerts", "notifications"] },
        // Performance
        { section: "performance", rowId: "perf_presets", advanced: false, title: "Performance Mode Presets", desc: "Switch between Smooth, Battery Saver, and Snappy.", keywords: ["preset", "battery", "saver", "smooth", "snappy", "power", "performance", "lag", "fps"] },
        { section: "performance", rowId: "perf_low_end", advanced: false, title: "Eco Profile & Ultra-Low VRAM Mode", desc: "One-click low-RAM Eco profile and QSG_RENDER_LOOP=basic toggle.", keywords: ["eco", "low", "vram", "basic", "ram", "old", "laptop", "memory", "gpu"] },
        { section: "performance", rowId: "perf_motion", advanced: false, title: "Reduce Motion & Ambient Rings", desc: "Turn off spinning rings, pulsing dots, and heavy transitions.", keywords: ["motion", "reduced", "animation", "rings", "battery", "lag", "fps", "slow"] },
        { section: "performance", rowId: "perf_timings", advanced: true, title: "Advanced Timings", desc: "Tune meter refresh interval, overlay memory hold, and idle cleanup delay.", keywords: ["interval", "poll", "gc", "memory", "ram", "unload", "hold", "cpu", "advanced"] },
        { section: "performance", rowId: "perf_reset", advanced: false, title: "Reset All dotz Settings", desc: "Restore config overrides without deleting Notes, Alarms, or Vault.", keywords: ["reset", "default", "restore", "factory", "config"] },
        // Shortcuts
        { section: "shortcuts", rowId: "shortcuts_list", advanced: false, title: "Keyboard Shortcuts & Prefixes", desc: "Search all hotkeys, Spotlight prefixes, and mouse tricks.", keywords: ["shortcut", "hotkey", "keybind", "super", "mouse", "gesture", "prefix", "help"] }
    ]

    if (Array.isArray(pluginSettings)) {
        for (var i = 0; i < pluginSettings.length; i++) {
            var ps = pluginSettings[i]
            if (!ps || !ps.key) continue
            base.push({
                section: "desktop_bar",
                rowId: "skin_settings",
                advanced: false,
                title: String(ps.label || ps.key),
                desc: String(ps.desc || "Active shell skin setting."),
                keywords: ["skin", "plugin", String(ps.key).toLowerCase(), String(ps.label || "").toLowerCase()]
            })
        }
    }

    // Also index shortcut titles so Ctrl+F finds hotkeys directly
    var scGroups = shortcutsData()
    for (var g = 0; g < scGroups.length; g++) {
        var scItems = scGroups[g].items
        for (var s = 0; s < scItems.length; s++) {
            var si = scItems[s]
            base.push({
                section: "shortcuts",
                rowId: "shortcuts_list",
                advanced: false,
                title: si.title + " (" + si.keys + ")",
                desc: si.desc,
                keywords: ["shortcut", "hotkey", "key", String(si.keys).toLowerCase(), String(si.title).toLowerCase()]
            })
        }
    }

    return base
}
