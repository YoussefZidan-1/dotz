<div align="center">

# dotz

**A Sonic Mania–inspired desktop shell for Hyprland, built with Quickshell (Qt 6 / QML).**

*Top Bar • Expanding Hub • Smart Spotlight • 3-Layer Depth Wallpaper Studio • Live CAVA & Music Widgets • KDE-Style Edit Mode • Wayland Lock Screen • Task Manager • Settings App*

[![Hyprland](https://img.shields.io/badge/Hyprland-Wayland-0028D8?style=for-the-badge)](https://hyprland.org/)
[![Quickshell](https://img.shields.io/badge/Quickshell-Qt_6_QML-F8D000?style=for-the-badge&labelColor=000000)](https://quickshell.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-00A838?style=for-the-badge)](LICENSE)

</div>

---

## Table of Contents

- [Why dotz?](#why-dotz)
- [Features Overview](#features-overview)
  - [Top Bar & Expanding Mania Hub](#top-bar--expanding-mania-hub)
  - [3-Layer Depth Wallpaper & Multi-Widget Studio](#3-layer-depth-wallpaper--multi-widget-studio)
  - [KDE Plasma 6–Style Edit Mode](#kde-plasma-6style-edit-mode)
  - [Smart Spotlight Launcher](#smart-spotlight-launcher)
  - [Notifications, Overlays & Power Menu](#notifications-overlays--power-menu)
  - [Native Wayland Lock Screen](#native-wayland-lock-screen)
  - [Floating Task Manager](#floating-task-manager)
  - [Settings Window](#settings-window)
- [Shortcuts & IPC Reference](#shortcuts--ipc-reference)
- [Dependencies](#dependencies)
- [Quick Start (Install & Uninstall)](#quick-start)
  - [One-Command Install](#one-command-install)
  - [Uninstall & Backup Restore](#uninstall--backup-restore)
- [Customization & Theming](#customization--theming)
- [Architecture & Performance](#architecture--performance)
- [Repository Structure](#repository-structure)
- [User Data Locations](#user-data-locations)
- [Troubleshooting & Memory Check](#troubleshooting--memory-check)
- [License & Credits](#license--credits)

---

## Why dotz?

Most Quickshell/QML desktops either look generic or eat **1–2 GB of RAM** at idle. **dotz** delivers an unmistakable **Sonic Mania 16-bit arcade aesthetic** — cobalt hexagonal ribbons, vivid golden-yellow fills, slanted parallelogram bars (`/`), hard crimson offset shadows, **20×20 hand-tuned pixel art icons**, and **3D cutout typography** — while staying genuinely lightweight (~250–350 MB RSS in typical use, **0 overlay GPU buffers when idle**).

Everything is designed to be intuitive from every point of view:
- **For daily users:** familiar shortcuts (`SUPER + V`, `SUPER + ;`, `SUPER + ALT + K`, `SUPER + SHIFT + E`, `CTRL + SHIFT + ESC`), persistent history across reboots, and a KDE-style zoomed-out desktop editor.
- **For customizers:** live `Settings` app, JSON themes (`DOTZ_THEME`), runtime overrides (`~/.config/dotz/config.json`), unlimited widget resizing, and wallpaper-aware color/placement suggestions.
- **For tinkerers & developers:** clean modular QML, single shared Wayland overlay surface, pure-JS helpers (zero `eval`), zero-idle-CPU services, and documented IPC/GlobalShortcuts.

---

## Features Overview

### Top Bar & Expanding Mania Hub
- Fixed top-edge reservation (`exclusiveZone`) with a seamless, flicker-free downward hub expansion.
- **Left:** slanted pure-black workspace chips with popping 3D cutout numbers.
- **Center:** true-centered cobalt clock pill (synced live with custom 12h/24h & seconds settings; click to open the Mania Hub).
- **Right:** GPU-batched `Shape` meters for **CPU** (cyan), **RAM** (gold), and **Battery** (green with live charging wave & lightning bolt animations), plus one unified utility dock containing system tray icons (`nm-applet` WiFi, USB, etc.), notification bell, sun-eclipse brightness icon, and expanding volume speaker/mute icon.
- **Always-visible Media chip** with quick mini-popup & morphing Play/Pause icon.
- **Hub Views** with staggered slide transitions:
  - **Main Menu** — quick controls & volume/brightness sliders (wheel-enabled!)
  - **Calendar** — monthly view
  - **Notes** — persistent notes with built-in countdown timers & animated add/remove
  - **Pomodoro** — focus & break countdown timer
  - **Clocks & Alarms** — custom 12h/24h format (persistent across reboots), stopwatch, and instant-stop `pw-play` alarms
  - **Sound Test** — full Media player with album art, seek bar, morphing Play/Pause shape, and live `cava` audio spectrum

### 3-Layer Depth Wallpaper & Multi-Widget Studio
Place **multiple live widgets *between* your wallpaper background and foreground subject cutout**:
- **Layer 1 (`z: 0`):** Wallpaper background image
- **Layer 2 (`z: 10`):** Unlimited independent draggable, freely resizable widgets
- **Layer 3 (`z: 20`):** Transparent foreground cutout PNG (`*.fg.png`)

**Automatic Cutout Pipeline ([gen-depth-mask.py](config/quickshell/dotz/scripts/gen-depth-mask.py)):**
- Default `--model auto`: fast NumPy ink-border flood-fill (`auto-edge`, `< 1s`) for illustrated/outlined wallpapers, falling back automatically to `birefnet-general-lite` (`rembg`) for photographs or outline-free artwork.
- Respects existing sidecar `<wallpaper>.fg.png` files so custom cutouts load instantaneously.

**Smart Wallpaper Analyzer ([extract-palette.py](config/quickshell/dotz/scripts/extract-palette.py)):**
- Works both **with** a foreground cutout mask and **without** one (via local edge-clutter energy maps!).
- Extracts **6 dominant/accent palette colors**, up to **4 spatially distinct optimal placement spots**, **4 contrast-aware style suggestions** (`AUTO BEST`, `ACCENT POP`, `FROST CARD`, `CLEAN SKY`), and a human-readable analysis summary.

**17 Built-in Widget Presets** (categorized with tabs: **`ALL` | `CLOCKS` | `CAVA` | `MUSIC` | `SAVED`**):
| Category | Count | Included Presets |
| --- | :---: | --- |
| **Clocks** | 7 | `Mania Full`, `Clean Time`, `Giant Hour`, `Stacked HH/MM`, `Arcade LED`, `Pill Badge`, `Outline Pro` |
| **CAVA Visualizers** | 6 | `Arcade EQ`, `Mirror Wave`, `Sonic Ring EQ` (360° halo + optional album art core), `Cyber Wave`, `Horizon Pulse`, `Matrix Blocks` |
| **Music Players** | 4 | `Now Playing`, `Spinning Vinyl`, `Track Banner` (giant 3D cutout title), `Mini Deck` (art + controls + live EQ strip) |

- **Hardware-accelerated Gaussian shadows:** `MorphingClockText` uses **Qt6 `QtQuick.Effects.MultiEffect`** for silky drop shadows at any digit size, blur radius, or offset — paired with smooth digit-by-digit morphing and Bar-style internal 3D auto-shading.
- **Per-Widget CAVA DSP + Live Engine Config:** One shared 48-bin raw `cava` stream powers every widget while **each widget runs its own independent DSP** (`SMOOTHING`, `GRAVITY`, `NOISE GATE`, `LOW FREQ CUT`, `HIGH FREQ CUT`, `WIDGET FPS`, `REVERSE`, `MIRROR X`, `MONSTERCAT`), plus live shared `/usr/bin/cava` engine controls (`AUTOSENS`, `MONO/STEREO`, `ENGINE FPS`, `ENGINE SENS`, `INTEGRAL`, `ENGINE GRAV`, `NOISE RED`, `SOURCE`).
- **Context-Aware Style Inspector (`CLOCK KNOB` / `CAVA KNOB` / `MUSIC KNOB`):**
  - Every color setting (**Primary**, **Accent 2**, **Outline**, **Shadow**, **BG Card**) shows extracted wallpaper swatches first + a **`CUSTOM`** picker (`#RRGGBB` input, live preview swatch, and `HUE` / `SATURATION` / `BRIGHTNESS` sliders).
  - All Inspector sliders disable wheel scrolling (`wheelEnabled: false`) so scrolling the panel never tweaks bars by mistake.
  - Save any tweaked widget as a reusable preset (`SAVE AS NEW`) and rename/delete anytime.

### KDE Plasma 6–Style Edit Mode
Inspired by **KDE Plasma 6 Desktop Edit Mode** and rendered on top of everything (`WlrLayer.Overlay`):
- Smoothly zooms the 3-layer desktop out to **84%** inside a gold-framed viewport with a crimson shadow over a deep navy blueprint canvas.
- **Top-center floating toolbar:** `EDIT MODE` badge, `ADD WIDGET`, `STYLE`, `AUTO`, `UNDO`, `REDO`, `RESET`, `DONE`, and `X`.
- **Left-side Widget Explorer drawer:** browse 2-column live previews while keeping your desktop visible.
- **Every widget** has an auto-flipping floating toolbar (flips below near the top edge!) with Name, live `W×H`, **original-ratio Lock/Unlock** (`lock`/`unlock` icon), **Gear** Style button, and a bold red **Delete `X`** button.
- **8-handle unlimited window resizing** (4 edges + 4 corners, opposite-edge anchored, **no upper size limit**). Locking proportions always respects and snaps back to the widget's **true original aspect ratio**.
- **Magnetic center/thirds snap guides** while dragging.
- **50-step `Ctrl+Z` Undo & `Ctrl+Shift+Z` / `Ctrl+Y` Redo** (drags/resizes/slider tweaks automatically coalesce into clean steps).
- Accessible via **`SUPER + SHIFT + E`**, the **Settings sidebar** (available on every tab), **triple-clicking a widget**, or IPC (`toggleEditMode`).

### Smart Spotlight Launcher
Single fast overlay combining everything you search for daily — powered by a lightweight pure-JS **Damerau-Levenshtein fuzzy matcher** ([fuzzy.js](config/quickshell/dotz/utils/fuzzy.js)) that catches typos (`lvoe` → `love`, `hapy` → `happy`, `shrg` → `shrug`, `tblflp` → `tableflip`, `anrgy` → `angry`) in **~2–6 ms** across **3,516 items**:
- **Apps** (default, no prefix) — fuzzy app & command launcher.
- **Unified Emoji + Kaomoji Picker** (`:` or `emoji`) — searches **1,934 Unicode/Gitmoji/Emoticon emojis + 1,582 Kaomojis together** in one ranked list!
- **Dedicated Kaomoji Picker** (`kao `, `kaomoji `, `k:`, `kmj `, `romaji `) — replaces `rofimoji` natively with instant copy-to-clipboard!
- **All-Days Clipboard History** (`clip`, `cb`, `v:`, `paste`) — persists across reboots with **resilient circular link preview icons** (tries `apple-touch-icon`, `og:image`, largest icon, `/favicon.ico`, Google `s2/favicons?sz=128`, DuckDuckGo `ip3`, Icon Horse, and apex domains so even 403/JS-blocked sites display crisp icons!).
- **Password-Locked Favorites Vault** (`fav`, `favs`, `star`, `saved`) — pin entries forever behind a salted **SHA-256** hash; secrets auto-lock whenever Spotlight closes.
- **Safe Calculator** (`=` or math expression like `25*4`, `sqrt(144)`, `15% of 200`) — recursive-descent parser (zero `eval`/`Function`).
- **Quick Commands** (`>` or `/`) — jump directly to Settings, Depth Wallpaper, Task Manager, Lock Screen, Power Menu, Hub tabs, and clear actions.

### Notifications, Overlays & Power Menu
- **Live toast stack** with hover-pause, mouse swipe-to-dismiss, trailing parallax shadows, and real notification images displayed inside crisp circular frames.
- **Persistent Notification Center** surviving reboots until manually cleared.
- **Centered Power Menu** (`Lock`, `Suspend`, `Logout`, `Reboot`, `Power Off`) mapped to `XF86PowerOff` with debounce against duplicate hardware power events.
- **Custom-themed Tray Menu** (works with *every* StatusNotifierItem tray icon — `nm-applet` Wi-Fi, Bluetooth, Discord, Steam, OBS — keeping parent `QsMenuOpener`s alive so nested submenus load reliably!), **Media Popup** with animated `LIVE` ragged waveform fallback when MPRIS timeline is missing, **OSD** (volume/brightness without flicker), and **Alarm Ring** banner.
- **Auto-expanding Sonic Mania Scrollbars** ([ManiaScrollBar.qml](config/quickshell/dotz/components/ManiaScrollBar.qml)) across all scrollable views: whisper-thin `5px` slanted cyan strip at rest, springing to a bold `14px` two-tone gold parallelogram with crimson offset shadow on hover/scroll/drag.

### Native Wayland Lock Screen
Built with `WlSessionLock` + PAM (`hyprlock`):
- Deep midnight starfield with twinkling pixel stars and counter-rotating Mania rings.
- Giant centered EggTV clock + cobalt hexagonal date ribbon.
- GPU-accelerated curved animations (`OutExpo`, `OutBack`, `InOutSine`) with delayed shadow parallax.
- Every typed character spawns an animated vector **`○ × □ △`** glyph with overshoot pop, shockwave ring, and trailing shadow; wrong password triggers a sine-damped shake & scatter; success triggers a **STAGE CLEAR!** golden ring burst.

### Floating Task Manager
Windows 11–style movable/resizable process & system monitor reading `/proc` directly:
- **Processes** with desktop app icons, **smart multi-process user-app grouping** with expand/collapse (excludes `sddm`/`systemd`/`Hyprland`/shell so system trees stay flat!), hover-stable `END` button, right-click menu, and scroll-position preservation across updates.
- **Performance** live graphs (normalized CPU %, real GHz, memory, disk active %, auto-scaled network).
- **App History**, **Startup Apps** (XDG autostart enable/disable), **Users**, **Details**, **Services** (`systemctl` enable/disable/start/stop/restart), and **Settings**.

### Settings Window
Floating, centered Mania Settings app (`1040×690`, **7 tabs**, live global search with **`Ctrl+F`**) saving straight to `~/.config/dotz/config.json`:
- **Themes Gallery:** visual **2/3-column live mini-UI swatch cards** across all **22 color-only palettes** (`ALL` / `DARK` / `LIGHT` filters, **`RANDOM`** picker, **`MANIA`** reset) with synchronized smooth **color-morph + ring-pulse + Zone-Warp ribbon sweep** animations (zero restart!).
- **Appearance & Bar:** active palette readout, **Reduced Motion** toggle (pauses ambient spinning rings, twinkling stars, bobbing & pulsing dots), and top-bar options.
- **Clock & Bar, Depth Wallpaper, Spotlight & Clipboard, Alerts & System, Performance & Reset:** configure everything live, plus an inline `AUTO-SAVE` → `SAVED!` pulse and a persistent **`EDIT MODE`** shortcut (`SUPER + SHIFT + E`) pinned to the sidebar footer.

---

## Shortcuts & IPC Reference

Recommended Hyprland Lua keybinds (bind via `ipc call dotz ...` or zero-spawn native `GlobalShortcut` `global, dotz:<name>`):

| Shortcut | Action | IPC / GlobalShortcut |
| --- | --- | --- |
| `Super` (release) | Start Menu / Spotlight | `toggleLauncher` |
| `SUPER + V` | Clipboard History | `toggleClipboard` |
| `SUPER + SHIFT + V` | Favorites & Locked Vault | `toggleFavorites` |
| `SUPER + ;` / `SUPER + :` | Unified Emoji + Kaomoji Picker | `toggleEmoji` |
| `SUPER + ALT + K` | Kaomoji Picker | `toggleKaomoji` |
| `SUPER + =` | Calculator | `toggleCalc` |
| `SUPER + SHIFT + P` | Quick Commands | `toggleCommands` |
| `SUPER + SHIFT + E` | KDE-Style Widget Edit Mode | `toggleEditMode` |
| `SUPER + L` | Wayland Lock Screen | `lock` |
| `CTRL + SHIFT + Esc` | Task Manager | `toggleTaskManager` |
| `XF86PowerOff` | Power Menu | `togglePower` |

**Additional IPC / GlobalShortcut actions:**
```bash
qs -p ~/dotz/config/quickshell/dotz ipc call dotz toggleDashboard
qs -p ~/dotz/config/quickshell/dotz ipc call dotz toggleNotifications
qs -p ~/dotz/config/quickshell/dotz ipc call dotz toggleMedia
qs -p ~/dotz/config/quickshell/dotz ipc call dotz toggleSettings
qs -p ~/dotz/config/quickshell/dotz ipc call dotz toggleDepth
qs -p ~/dotz/config/quickshell/dotz ipc call dotz setDepthWallpaper /path/to/image.png
qs -p ~/dotz/config/quickshell/dotz ipc call dotz setDepthLayers /path/bg.png /path/fg.png
qs -p ~/dotz/config/quickshell/dotz ipc call dotz regenerateDepth
qs -p ~/dotz/config/quickshell/dotz ipc call dotz notifyTest
qs -p ~/dotz/config/quickshell/dotz ipc call dotz clearNotifs
qs -p ~/dotz/config/quickshell/dotz ipc call dotz theme
```

**Inside Edit Mode:**
- `Drag widget` — move with magnetic center/thirds snap guides
- `Drag 8 borders/corners` — resize freely (unlimited!)
- `Lock icon` — toggle original aspect-ratio lock (snaps back cleanly when re-locked)
- `Ctrl + Z` / `Ctrl + Shift + Z` (`Ctrl + Y`) — Undo / Redo (50 steps)
- `Enter` — Apply & save layout
- `Esc` — Close open drawer or cancel Edit Mode

---

## Dependencies

**Core**
- [Hyprland](https://hyprland.org/) (Lua config / `GlobalShortcut` support)
- [Quickshell](https://quickshell.org/) (Qt 6.7+ — tested on Qt 6.12)
- `python3`, `python-pillow`, `python-numpy` (link preview icons, palette/placement analyzer, `auto-edge` depth cutouts)
- `wl-clipboard` (`wl-paste` / `wl-copy`)
- `pipewire` (`pw-play` for note timers & alarm sounds)
- `JetBrainsMono Nerd Font`

**Optional**
- `cava` (live audio spectrum in Sound Test, Media Popup, and Desktop CAVA/Music widgets)
- `brightnessctl` (backlight level & OSD)
- `network-manager-applet` (`nm-applet --indicator`, auto-started by `start-dotz.sh` for WiFi tray icon)
- `rembg[cpu,cli]` inside `~/.local/share/dotz/depth-venv` (AI `birefnet-general-lite` fallback for photographic/outline-free depth wallpapers)
- `systemd` / `hyprlock` PAM profile (power menu, services tab, lock screen)

---

## Quick Start

### One-Command Install

Works for **any user and any clone directory** (supports both Hyprland **Lua** `hyprland.lua` and classic **`hyprland.conf`**, creates automatic **timestamped backups** in `~/.local/share/dotz-backups/`, and floats detached windows like `Settings` and `Task Manager`):

```bash
git clone https://github.com/YoussefZidan-1/dotz.git ~/dotz
cd ~/dotz
./install.sh
```

Then reload Hyprland and launch:

```bash
hyprctl reload
~/.config/quickshell/dotz/scripts/start-dotz.sh
```

**Installer options:**

| Flag | Description |
| --- | --- |
| `--link` | Symlink `~/.config/quickshell/dotz` → repo *(default, update with `git pull`)* |
| `--copy` | Standalone copy install *(no symlink, strips `__pycache__`)* |
| `--theme <id>` | Pick starter palette (e.g. `--theme mania-enhanced`, `--theme tokyo-night`) |
| `--skip-deps` | Check dependencies without auto-installing missing packages |
| `--depth-ai` | Install optional `rembg` AI cutout venv into `~/.local/share/dotz/depth-venv` |
| `--no-hypr` | Skip modifying Hyprland config |
| `--launch` | Launch `dotz` immediately after installing |
| `--dry-run` | Preview every step without touching any file |
| `-y`, `--yes` | Non-interactive mode (accept defaults) |

### Uninstall & Backup Restore

Removes the installed shell, deletes the generated `dotz.lua` / `dotz.conf` drop-in, strips the fenced `>>> dotz >>>` loader block cleanly, and **restores your original backed-up Hyprland config** (preserving personal notes/alarms/clipboard unless `--purge-data` is passed):

```bash
./uninstall.sh                 # Remove dotz & restore your pre-dotz backup
./uninstall.sh --list-backups  # Inspect saved timestamped backups
./uninstall.sh --restore <dir> # Restore a specific backup folder
./uninstall.sh --purge-data    # Also delete notes, alarms, clipboard, config & AI venv
./uninstall.sh --dry-run       # Preview without changing anything
```

### Manual Hyprland Snippet (if using `--no-hypr`)

Add to `~/.config/hypr/hyprland.lua` (or see generated `dotz.conf` for classic syntax):

```lua
hl.layer_rule({
  name = "dotz-no-anim",
  match = { namespace = "^dotz-.*" },
  no_anim = true,
})

-- Float & center detached dotz windows (Settings, Task Manager, etc.)
hl.window_rule({
  name = "dotz-float-class",
  match = { class = "^(org\\.quickshell|quickshell|qs)$" },
  float = true,
  center = true,
})
hl.window_rule({
  name = "dotz-float-title",
  match = { title = "^(dotz Settings|Task Manager)$" },
  float = true,
  center = true,
})
```

---

## Customization & Theming

### 1. 22 Built-in Color-Only Themes (Live Animated Switching!)
All themes keep authentic Sonic Mania fonts, shapes, and animations — only colors change, with a single-driver **`440ms` global color morph**, **live ring pulse**, and **Zone-Warp ribbon sweep** (respects **Reduced Motion**):

- **Mania:** `mania`, `mania-enhanced` *(full Mania palette, zero eyestrain)*, `mania-night`
- **Tokyo:** `tokyo-night`, `tokyo-storm`
- **Catppuccin:** `catppuccin-mocha`, `catppuccin-macchiato`, `catppuccin-latte`
- **Gruvbox:** `gruvbox-dark`, `gruvbox-light`
- **Curated Dark & OLED:** `dracula`, `nord`, `kanagawa`, `rose-pine`, `everforest`, `one-dark`, `solarized-dark`, `vesper`, `oxocarbon`, `synthwave`, `ayu-mirage`, `material-ocean`

Switch live from **Settings → Themes** (or click the theme badge in the Main Menu — zero restart!), or create your own:

1. Copy any file in `config/quickshell/dotz/theme/themes/` (e.g. `mania-enhanced.json`) to `mytheme.json`.
2. Customize any of the **50 color tokens** (`textOnCanvas` & `textBody` keep contrast crisp on dark or light canvases!).
3. Launch with:

```bash
DOTZ_THEME=mytheme ~/.config/quickshell/dotz/scripts/start-dotz.sh
```

### 2. Runtime Config (`~/.config/dotz/config.json`)
Edit live from the **Settings Window** or directly in JSON. Missing keys fall back to [Config.qml](config/quickshell/dotz/theme/Config.qml):

```json
{
  "bar": {
    "reserveHeight": 74,
    "compactMediaWidth": 1140,
    "alwaysShowMedia": true
  },
  "stats": {
    "intervalMs": 2500
  },
  "spotlight": {
    "maxWidth": 760,
    "minWidth": 320,
    "maxVisibleRows": 6,
    "minVisibleRows": 3,
    "emojiResultLimit": 120,
    "linkBadgeSize": 26,
    "linkDecodeSize": 128
  },
  "clipboard": {
    "maxEntries": 500
  },
  "notifications": {
    "topMargin": 78,
    "rightMargin": 16,
    "width": 420
  },
  "alarm": {
    "topMargin": 84
  },
  "osd": {
    "bottomMargin": 54
  },
  "depth": {
    "model": "auto"
  },
  "motion": {
    "overlayUnloadHoldMs": 460,
    "toastUnloadHoldMs": 260,
    "osdArmDelayMs": 1600,
    "idleGcDelayMs": 900
  }
}
```

### 3. Adding Your Own Depth Wallpapers
1. Drop any image into `config/quickshell/dotz/wallpapers/` (or pick any path via IPC).
2. Open **Settings → Depth** (or run `ipc call dotz setDepthWallpaper /path/to/img.png`).
3. Outlined art splits in `< 1s` via `auto-edge`; photographs automatically use `birefnet-general-lite` if `rembg` is installed in `~/.local/share/dotz/depth-venv`.
4. To use a hand-edited cutout, save it beside your wallpaper as `<name>.fg.png`.

### 4. Built-in 20×20 Sonic Mania Pixel Icons
All **14** crisp integer-snapped `PixelIcon` sprites (`speaker`, `muted`, `sun`, `lock`, `unlock`, `gear`, `moon`, `logout`, `reboot`, `power`, `bell`, `ring`, `note`, `star`) live in [PixelIcon.qml](config/quickshell/dotz/components/PixelIcon.qml) with hand-tuned hue-shifted 16-bit palettes — including the authentic **Sonic 1/2/Mania HUD Golden Ring**.

---

## Architecture & Performance

```mermaid
flowchart LR
    Shell["shell.qml\n(Entry, IPC, Shortcuts)"]
    Bar["Bar.qml\n(WlrLayer.Top)"]
    Drawers["Drawers.qml\n(Single Overlay Surface)"]
    Depth["DepthWallpaper.qml\n(BG / Widgets / FG)"]
    Lazy["LazyLoader Panels\n(Settings, TaskMgr, LockScreen)"]
    Services["Singleton Services\n(Depth, Cava 48-bin, Media, Clipboard, Notifs, TaskMgr)"]

    Shell --> Bar
    Shell --> Drawers
    Shell --> Depth
    Shell --> Lazy
    Services --> Bar
    Services --> Drawers
    Services --> Depth
    Services --> Lazy
```

Key engineering choices keeping memory & CPU tiny:
- **Single unified overlay surface** ([Drawers.qml](config/quickshell/dotz/modules/Drawers.qml)): All 8 overlays share **one** Wayland `PanelWindow` with dynamic `Region` click-through masking — **0** overlay GPU buffers when idle.
- **Lazy loading + deferred `gc()`:** `Drawers`, `Dashboard` secondary tabs, `DepthWallpaper`, `SettingsWindow`, `TaskManager`, and `LockScreen` allocate only while open and sweep dead V4 wrappers after exit animations finish.
- **Single shared 48-bin `cava` engine** ([Cava.qml](config/quickshell/dotz/services/Cava.qml)): Runs **0% CPU** when no CAVA widget or Media view is active, while letting every desktop CAVA widget run its own independent smoothing/gravity/cutoff DSP.
- **Scene-graph tuning** ([shell.qml](config/quickshell/dotz/shell.qml)): `DropExpensiveFonts`, `QML_FORCE_DISK_CACHE=1`, `QSG_TRANSIENT_IMAGES=1`, and capped texture atlases (`1024×1024`, limit `256`).
- **jemalloc reclamation** ([start-dotz.sh](config/quickshell/dotz/scripts/start-dotz.sh)): `MALLOC_CONF="dirty_decay_ms:0,muzzy_decay_ms:0,background_thread:true"` returns freed pages straight to Linux.
- **Lightweight UI primitives:** Pure GPU `Shape` meters (zero `Canvas` buffers in the bar), wall-clock-aligned 1s clock tick, single-`awk` `/proc` reader, and zero-dependency pure-JS helpers (`crypto.js`, `math.js`, `fuzzy.js`, `depthPresets.js`).

---

## Repository Structure

```text
install.sh                      # Interactive Sonic Mania installer (backup, deps, Hyprland Lua/conf)
uninstall.sh                    # Reversible uninstaller & backup restorer (--purge-data optional)
config/quickshell/dotz/
├── shell.qml                   # Entry point, pragmas, LazyLoaders, GlobalShortcuts, IPC
├── components/                 # Mania UI primitives (Slant, CutoutText, ManiaButton,
│                               # ManiaSlider, ManiaScrollBar, MorphingClockText, 20x20 PixelIcon)
├── modules/                    # Bar, Dashboard, Drawers, Launcher, LockScreen, TaskManager,
│   │                           # SettingsWindow, DepthWallpaper, Calendar, Notes, Clock, Media
│   ├── bar/                    # Split Bar sub-components
│   ├── depth/                  # DepthWidgetItem, DepthCavaWidget, DepthMusicWidget,
│   │                           # DepthWidgetMenu (Explorer), DepthWidgetInspector (Style Knob)
│   └── launcher/               # Split Spotlight sub-components (password modal, chips)
├── services/                   # Singletons: Depth, Cava, Media, Clipboard, Notifs, Notes,
│                               # Alarms, Pomodoro, Audio, Brightness, SysStats, TaskMgr, Time
├── theme/                      # Theme.qml (animated morph), Config.qml, fonts/, themes/ (22 palettes)
├── utils/                      # Pure JS: crypto.js, math.js, fuzzy.js, depthPresets.js
├── scripts/                    # start-dotz.sh, gen-depth-mask.py, extract-palette.py,
│                               # fetch-link-preview.py, taskmgr-probe.py
├── data/                       # emojis.json (1,934) & kaomojis.json (1,582)
└── wallpapers/                 # Sample wallpapers + generated foreground cutout PNG
```

---

## User Data Locations

All personal/runtime state lives outside the git repository:
- `~/.config/dotz/config.json` — live runtime overrides
- `~/.local/share/dotz-backups/` — timestamped pre-dotz config backups (restorable via `./uninstall.sh`)
- `~/.local/share/dotz/` — `notifications.json`, `notes.json`, `alarms.json`, `clock.json`, `clipboard.json`, `taskmgr.json`, `depth.json`, `install-manifest.txt`
- `~/.local/share/dotz/depth-venv/` — optional `rembg` Python virtualenv
- `~/.cache/dotz/link-previews/` — downscaled cached circular link icons (`-v3.png`)

---

## Troubleshooting & Memory Check

**Check live RSS memory usage** (the Quickshell binary name is `qs`):
```bash
ps -eo pid,rss,comm,args | grep -E 'qs|quickshell'
cat /proc/<PID>/smaps_rollup
```

**Restart cleanly after edits or font updates:**
```bash
killall qs && ~/dotz/config/quickshell/dotz/scripts/start-dotz.sh
```

**Depth cutout reports `rembg_missing` on a photograph:**
```bash
python3 -m venv ~/.local/share/dotz/depth-venv
~/.local/share/dotz/depth-venv/bin/pip install "rembg[cpu,cli]"
```

**WiFi icon not showing in the top bar:**
Make sure `network-manager-applet` is installed (`start-dotz.sh` automatically launches `nm-applet --indicator`).

---

## License & Credits

- Shell source code is licensed under the [MIT License](LICENSE).
- Bundled display/UI fonts in `config/quickshell/dotz/theme/fonts/` are fan-made / third-party fonts inspired by *Sonic Mania* and remain the property of their respective authors. *Sonic Mania* is a trademark of SEGA.
