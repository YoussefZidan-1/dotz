# dotz

A **Sonic Mania**–inspired desktop shell for **Hyprland**, built with **Quickshell** (Qt 6 / QML).

Everything — top bar, expanding hub, Spotlight launcher, notification center, power menu, lock screen, media visualizer, and task manager — runs in one lightweight, JSON-themeable shell with crisp 16-bit pixel art, slanted 3D cutout typography, and expressive physics animations.

---

## Features

- **Top Bar & Expanding Mania Hub**
  - Fixed top-edge space reservation (`exclusiveZone`) with a seamless, flicker-free downward hub expansion.
  - Workspace switcher, true-centered clock (synced with custom 12h/24h & seconds settings), always-visible media chip, GPU-batched CPU/RAM/Battery block meters, system tray icons, expanding volume speaker, sun-eclipse brightness indicator, and notification bell.
  - Hub views with staggered slide transitions: **Main Menu**, **Calendar**, **Notes** (persistent countdown timers), **Pomodoro**, **Clocks & Alarms** (instant-stop `pw-play` alarms + persistent preferences), and **Sound Test** (live album art + real `cava` audio spectrum).
- **Smart Spotlight Launcher**
  - App search (default), full **Unicode emoji picker** (`:` or `emoji` — 1,397 emojis), safe recursive-descent **calculator** (`=`, `sqrt()`, `% of`), quick **commands** (`>` or `/`).
  - Persistent **all-days clipboard history** (`clip`, `cb`, `paste`) with crisp small circular link preview icons (supports `apple-touch-icon`, `og:image`, largest favicon, and high-res favicon fallbacks).
  - **Favorites & password-locked vault** (`fav`): pin sensitive entries forever behind a salted SHA-256 hash; auto-locks when Spotlight closes.
- **Notifications & Overlays**
  - Live toast stack with hover-pause, swipe-to-dismiss, and trailing parallax shadows.
  - Persistent **Notification Center** surviving reboots until manually cleared.
  - Centered **Power Menu** (`Lock`, `Suspend`, `Logout`, `Reboot`, `Power Off`) with double-tap confirm.
  - Compact **Media Popup**, custom-themed **Tray Menu**, **OSD** (volume/brightness), and **Alarm Ring** banner.
- **Native Wayland Lock Screen** (`WlSessionLock` + PAM `hyprlock`)
  - Big centered clock, midnight starfield, rotating rings, and animated `○ × □ △` typing glyphs.
- **Floating Task Manager**
  - Movable/resizable Windows 11–style task manager reading `/proc` directly (normalized CPU%, real GHz, disk active %, auto-scaled network graph).
  - Process list with desktop app icons, hover-stable `END` button, right-click menu, **Performance** graphs, **Startup apps** (XDG overrides), and **Services** (`systemctl` enable/disable/start/stop/restart).

---

## Architecture & Performance

Designed to stay lean compared to heavy full-desktop QML shells:

- **Single shared overlay surface** ([Drawers.qml](config/quickshell/dotz/modules/Drawers.qml)): All 8 overlays share **one** Wayland `PanelWindow` with dynamic `Region` click-through masking — **0** overlay GPU buffers when idle, **1** surface max when open.
- **Lazy loading & deferred GC**: `Drawers`, `Dashboard` (plus its secondary tabs), `LockScreen`, and `TaskManager` are all lazy-loaded and freed with a deferred `gc()` sweep after exit animations finish.
- **Scene-graph tuning** ([shell.qml](config/quickshell/dotz/shell.qml)): `DropExpensiveFonts`, `QML_FORCE_DISK_CACHE=1`, `QSG_TRANSIENT_IMAGES=1` (drops CPU-side `QImage` duplicates after GPU upload), and capped texture atlases (`1024×1024`, limit `256`).
- **jemalloc RSS reclamation** ([start-dotz.sh](config/quickshell/dotz/scripts/start-dotz.sh)): Launches `qs` with `MALLOC_CONF="dirty_decay_ms:0,muzzy_decay_ms:0,background_thread:true"` so freed memory returns straight to Linux instead of idling.
- **Lightweight primitives**: GPU-batched `Shape` block meters (no `Canvas` raster buffers in the bar), wall-clock-aligned 1s clock tick, single-`awk` `/proc` sampler, and integer-snapped 4-tone `PixelIcon` sprites.

---

## Dependencies

**Core**
- [Hyprland](https://hyprland.org/) (Lua config / `GlobalShortcut` support)
- [Quickshell](https://quickshell.org/) (Qt 6.7+ — tested on Qt 6.12)
- `python3` & `python-pillow` (for crisp Spotlight link preview icons)
- `wl-clipboard` (`wl-paste` / `wl-copy` for clipboard history)
- `pipewire` (`pw-play` for note timers & alarm sounds)
- `JetBrainsMono Nerd Font` (for search/code/table text)

**Optional**
- `cava` (live audio spectrum in Sound Test / Media Popup)
- `brightnessctl` (backlight level & OSD)
- `systemd` / `hyprlock` PAM profile (power actions, services tab, lock screen)

---

## Quick Start

```bash
git clone https://github.com/YoussefZidan-1/dotz.git ~/dotz
chmod +x ~/dotz/config/quickshell/dotz/scripts/start-dotz.sh
~/dotz/config/quickshell/dotz/scripts/start-dotz.sh
```

> **Note:** `start-dotz.sh` automatically resolves its own directory, so it works wherever you clone the repo.

### Hyprland autostart & keybinds (Lua)

Use `start-dotz.sh` for autostart, and bind directly to native `GlobalShortcut`s (zero subprocess spawn) or fall back to IPC:

```lua
-- Autostart
-- exec_once: ~/dotz/config/quickshell/dotz/scripts/start-dotz.sh

-- Native GlobalShortcuts (app id: "dotz")
-- global, dotz:toggleLauncher
-- global, dotz:toggleDashboard
-- global, dotz:toggleNotifications
-- global, dotz:toggleMedia
-- global, dotz:toggleTaskManager
-- global, dotz:togglePower
-- global, dotz:lock
-- global, dotz:closePanel
```

Available IPC commands (target `dotz`):

```bash
qs -p ~/dotz/config/quickshell/dotz ipc call dotz toggleLauncher
qs -p ~/dotz/config/quickshell/dotz ipc call dotz toggleDashboard
qs -p ~/dotz/config/quickshell/dotz ipc call dotz toggleNotifications
qs -p ~/dotz/config/quickshell/dotz ipc call dotz toggleMedia
qs -p ~/dotz/config/quickshell/dotz ipc call dotz toggleTaskManager
qs -p ~/dotz/config/quickshell/dotz ipc call dotz togglePower
qs -p ~/dotz/config/quickshell/dotz ipc call dotz lock
qs -p ~/dotz/config/quickshell/dotz ipc call dotz notifyTest
qs -p ~/dotz/config/quickshell/dotz ipc call dotz theme
```

---

## Customization

### Themes (`DOTZ_THEME`)

Every UI color (49 semantic tokens), font family, slant angle, outline width, shadow offset, and animation timing lives in JSON under `config/quickshell/dotz/theme/themes/`:

1. Copy `mania.json` to `mytheme.json`.
2. Edit any color, font, shape, or motion value (all 12 `PixelIcon` sprites automatically derive their 4-tone shading ramp from your theme tokens).
3. Launch with:

```bash
DOTZ_THEME=mytheme ~/dotz/config/quickshell/dotz/scripts/start-dotz.sh
```

Theme edits hot-reload automatically.

### Runtime config (`~/.config/dotz/config.json`)

Override layout dimensions, polling intervals, history caps, and animation hold timers without editing QML. Missing keys fall back to the defaults in [Config.qml](config/quickshell/dotz/theme/Config.qml):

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
    "maxVisibleRows": 6,
    "emojiResultLimit": 120,
    "linkBadgeSize": 26,
    "linkDecodeSize": 128
  },
  "clipboard": {
    "maxEntries": 500
  },
  "motion": {
    "overlayUnloadHoldMs": 460,
    "toastUnloadHoldMs": 260,
    "osdArmDelayMs": 1600,
    "idleGcDelayMs": 900
  }
}
```

---

## Repository Structure

```text
config/quickshell/dotz/
├── shell.qml                 # Entry point, pragmas, Drawers, GlobalShortcuts, IPC
├── components/               # Reusable Mania UI primitives & 16-bit PixelIcon sprites
├── modules/                  # Top bar, hub tabs, Drawers overlays, LockScreen, TaskManager
│   ├── bar/                  # Split Bar sub-components (workspaces, media, clock, dock)
│   └── launcher/             # Split Spotlight sub-components (password modal, chips)
├── services/                 # Singleton system & persistent-state services
├── theme/                    # Theme.qml, Config.qml, fonts/, and themes/mania.json
├── utils/                    # Pure JS helpers (SHA-256 crypto, safe math parser)
├── scripts/                  # start-dotz.sh, fetch-link-preview.py, taskmgr-probe.py
└── data/                     # Offline Unicode emoji database
```

### User data locations

All persistent data stays outside the repository:
- `~/.local/share/dotz/` — `notifications.json`, `notes.json`, `alarms.json`, `clock.json`, `clipboard.json`, `taskmgr.json`
- `~/.cache/dotz/link-previews/` — downscaled cached link icons

---

## Checking Memory Usage

The Quickshell process name is `qs`:

```bash
ps -eo pid,rss,comm,args | grep -E 'qs|quickshell'
cat /proc/<PID>/smaps_rollup
```

---

## License & Credits

- Shell source code is licensed under the [MIT License](LICENSE).
- Bundled display/UI fonts in `config/quickshell/dotz/theme/fonts/` are fan-made / third-party fonts inspired by *Sonic Mania* and remain the property of their respective authors. *Sonic Mania* is a trademark of SEGA.
