# AGENTS.md — Guide for AI Agents & Contributors Working on `dotz`

> **Read this file first.** It captures the full architecture, native C11 helpers, contracts, verified performance baseline, Qt 6.12 / Quickshell 0.3.2 / Hyprland gotchas, security rules, and verification workflow for `dotz`. Everything here reflects the real, live repository state as of `e8b506e` (December 2026).

---

## 1. Project Identity & Standing Rules

- **What is `dotz`?** A high-efficiency, modular, multi-skin **Quickshell (`qs`) / Qt 6 / Wayland (Hyprland)** desktop shell with **8 native C11 helpers**, **26 WCAG-validated v2 color themes**, **3 interchangeable UI shell plugins** (`mania`, `minecraft`, `dotz-os`), a **two-pane Clipboard & Argon2id Vault Studio**, an **offline AI-feel Smart Spotlight**, a **3-layer Depth Wallpaper**, a **native Wi-Fi/BT/Audio/Capture/Power Control Center**, a **Task Manager**, and **OS-wide Theme Sync**.
- **Primary repo path:** `/home/zidan/dotz`
- **Shell root:** `/home/zidan/dotz/config/quickshell/dotz`
- **Host reference environment:** CachyOS Linux (`7.4.0`), Hyprland `0.57.2` (uses **Lua dispatch**, not legacy string dispatch!), Quickshell `0.3.2`, Ryzen 5 PRO 5650U + AMD Cezanne Vega (`512 MB` VRAM), `eDP-1` `1920×1080@60` at `scale: 1.5` (`1280×720` logical).

### Non-Negotiable Standing Rules
1. **Commit every single atomic change separately.** Never bundle unrelated edits or 5 features into 1 commit. Use conventional commit prefixes (`feat(...)`, `fix(...)`, `perf(...)`, `style(...)`, `test(...)`, `chore(...)`, `docs(...)`).
2. **Prefer native C11 over JS/Python** for heavy I/O, parsing, crypto, image processing, or recurring system probes. Compile cleanly with `-std=c11 -O2 -Wall -Wextra -Werror` (`-Wpedantic` where possible).
3. **Zero regressions in visuals, animations, or UX.**
   - **Never** flatten or strip Sonic Mania's expressive visuals (`ManiaHeader`, `Slant`, `CutoutText`, lagging offset shadow, spring kick-right, `OutBack` transitions) when adding features to `Launcher.qml` / `modules/launcher/` / `Bar.qml` / `Dashboard.qml`.
   - Honor `Config.reducedMotion` on animations.
4. **Keep `dotz-check.sh` 100% green** (exit `0`, zero warnings/errors across C11, JSON, plugin isolation, WCAG themes, JS unit tests, ASAN/UBSAN `dotz-discover`, and `qmllint`).
5. **Do NOT rebuild `quickshell`** for the known `Qt 6.12.0` vs `6.12.1` ABI mismatch warning unless explicitly asked. That single `WARN` line in `log.log` is expected on this host.
6. **Do NOT `git push`** unless the user explicitly asks.
7. **`KnownIssues.md` is gitignored** and tracks only **unmade/remaining** items. Whenever you fix and verify an item from it, remove that text cleanly and leave unmade future specs untouched.
8. **Zero silent UI regressions:** For visual changes, capture a live screenshot (e.g. `grim`) and inspect it when practical, and always inspect the latest Quickshell `log.log` after restarting `dotz.service`.

---

## 2. Repository Layout

```txt
/home/zidan/dotz/
├── AGENTS.md                         # This file
├── KnownIssues.md                    # Gitignored: remaining roadmap / unmade specs only
├── README.md                         # User-facing documentation
├── install.sh / uninstall.sh         # Installer & uninstaller
└── config/quickshell/dotz/
    ├── shell.qml                     # Core skin-agnostic ShellRoot host, IPC, shortcuts, GC
    ├── colors/                       # 26 pure v2 color theme JSONs (WCAG >= 4.5:1 audited)
    ├── components/                   # Legacy/Mania visual primitives (Slant, CutoutText, ManiaHeader, PixelIcon, ...)
    │   └── icons/                    # 20 crisp 40x40 PNG sprites (+ SVG sources) for PixelIcon (zero Canvas!)
    ├── core/                         # Skin-neutral shared building blocks (zero hardcoded hexes/plugin IDs)
    │   ├── behaviors/                # AutoHideController.qml
    │   ├── kit/                      # DotzButton, DotzCard, DotzEqBars, DotzHeader, DotzIcon, DotzMeter, ...
    │   └── surfaces/                 # CalendarView, ClockView, HubSurface, MediaView, NotesView, OverlayHost, PomodoroView, RecoveryShell, ThemePicker
    ├── data/                         # Lazy-loaded JSON datasets (emojis.json, kaomojis.json)
    ├── docs/PLUGIN_SDK.md            # UI & widget plugin SDK docs
    ├── modules/                      # Shell surfaces & feature views
    │   ├── Bar.qml, bar/             # Mania top bar + BarWorkspaces, BarMediaChip, BarClockChip, BarUtilityDock
    │   ├── ControlCenter.qml, controlcenter/  # Home, WiFi, BT, Audio, Capture, Display, Power pages
    │   ├── Dashboard.qml             # Expanding Hub (Home, Media, Calendar, Clock, Notes, Pomodoro)
    │   ├── DepthWallpaper.qml, depth/# 3-layer Depth parallax wallpaper & widgets (Cava, clock, music, etc.)
    │   ├── Drawers.qml               # Lazy overlay container (Launcher, ControlCenter, Notifs, PowerMenu, etc.)
    │   ├── Launcher.qml, launcher/   # Mode-adaptive Mania Spotlight, Two-Pane Clipboard Studio, Emoji Grid, QuickLook, ActionPanel
    │   ├── LockScreen.qml, lock/     # PAM lock screen
    │   ├── NotificationLayer.qml, NotificationCenter.qml
    │   ├── SettingsWindow.qml, settings/ # 4-group, 9-page responsive Settings app
    │   ├── TaskManager.qml, taskmgr/ # Live process/GPU/startup/services Task Manager
    │   └── WallpaperLayer.qml, WallpaperSelector.qml, ThemeSelector.qml, Osd.qml, PowerMenu.qml, TrayPopup.qml, AlarmRing.qml, MediaPopup.qml
    ├── plugins/
    │   ├── ui/                       # Equal interchangeable UI shell plugins
    │   │   ├── mania/                # Sonic Mania (default; ownsReserveZone: true; bundled fonts/)
    │   │   ├── minecraft/            # Minecraft Classic hotbar shell (McShell.qml)
    │   │   └── dotz-os/              # Neutral glass/modern OS shell (DotzShell.qml)
    │   └── widgets/
    │       └── system-badge/         # Example depth widget plugin
    ├── scripts/                      # 8 native C11 helpers + shell/Python utilities
    ├── services/                     # 22 QML singletons — ALL business logic & state lives here
    ├── theme/                        # Config.qml, Theme.qml (dynamic fontFiles Instantiator)
    ├── utils/                        # 13 pure-JS `.pragma library` modules (unit-tested in Node)
    └── wallpapers/                   # Bundled default wallpapers
```

### Runtime State & Config Locations on Host
- `~/.config/dotz/config.json` — User settings (`theme.active`, `plugins.ui`, `bar.*`, `motion.*`, `clipboard.*`, `spotlight.*`, `stats.*`, `settings.*`).
- `~/.config/dotz/low-vram` — Presence flag enabling `QSG_RENDER_LOOP=basic` (managed by Settings → Performance or `DOTZ_LOW_VRAM=1`).
- `~/.local/state/dotz/boot-guard.json` — Crash/Safe-Mode guard (`{"failures":0,"plugin":"mania","updatedAt":...}`). Resets to `0` ~4s after successful boot. Trips `dotz-recovery` (`RecoveryShell`) if `failures >= 2` or if the active UI plugin fails to load.
- `~/.local/share/dotz/` — Persistent user data (`clipboard.json`, `clipboard-blobs/*.txt` at `0600`, `notes.json`, `alarms.json`, `notifications.json`, `clock.json`, `depth.json`, `frecency.json`, `spotlight-history.json`, `snippets.json`).
  - Note: `~/.local/share/dotz/depth-venv` (`~794 MB`) may exist on legacy setups; `gen-depth-mask.py` prefers `~/.local/share/dotz-venv`.
- `~/.cache/dotz/` — Link previews (`link-previews/`), thumbs, QR PNGs.
- `~/.cache/quickshell/qmlcache/` — Active QML bytecode disk cache (`~732 KB`).
- `/run/user/1000/quickshell/by-id/<id>/log.log` — Plain-text live Quickshell log (`log.qslog` is binary).

---

## 3. Architecture & Isolation Boundaries

Strict dependency direction:
```txt
utils/ (pure JS)  <--  services/ (22 singletons)  <--  core/ (kit, behaviors, surfaces)  <--  plugins/ui/* (equal skins)
```
Enforced automatically by **`dotz-discover audit-isolation`** inside `dotz-check.sh`:
- **0** raw `#HEX` literals allowed in `core/`.
- **0** hardcoded plugin IDs (`"mania"`, `"minecraft"`, `"dotz-os"`) inside `core/` or `services/`.
- **0** `modules` imports inside `plugins/ui/dotz-os/` (it uses `core/surfaces/OverlayHost.qml`).
- **ALL business logic** belongs in `services/` and `utils/` so **every** UI plugin inherits every feature automatically.
- **Keep `plugins/ui/minecraft/Mc*.qml` free of hardcoded hexes** (uses semantic `Theme.*` tokens only; currently **0** remaining).

---

## 4. Services (`config/quickshell/dotz/services/` — 22 Singletons)

| Service | Responsibility | Key Performance / Design Notes |
|---|---|---|
| `Alarms.qml` | Persistent alarms (`alarms.json`) + snooze + chime | Exact **one-shot `Timer`** targeting `nextAlarmDueMs - Date.now()` (clamped ≤1h). `0` idle wakeups. |
| `Audio.qml` | PipeWire/WirePlumber volume, mute, mic, sinks/sources, boost | Drives Bar, Hub, OSD, Control Center, Spotlight. |
| `Brightness.qml` | Backlight query & control (`available` flag) | Guarded for desktop PCs without backlight. |
| `Cava.qml` | Raw ASCII FFT spectrum reader (`/usr/bin/cava`) | Pre-allocated in-place buffers; paused on `ShellState.locked` or `Compositor.focusedFullscreen && !ShellState.panel && !Depth.editMode`; skips `frameCounter++` when frame unchanged. |
| `Clipboard.qml` | Clipboard history, image capture, OCR, QR, Argon2id vault, Paste Stack, tags, inline edit, diff mark, snippets, `wtype` direct paste | `x-kde-passwordManagerHint` secret guard; `secretPolicy` (`warn`/`ephemeral`/`auto_lock`/`ignore`); `> 8 KB` text clips offloaded to `0600` files in `clipboard-blobs/<id>.txt` (`clipboard.json` shrunk `3.2 MB → 738 KB`!); `fullTextFor(id)` reads blobs synchronously; `copyProc` queue prevents races. |
| `Compositor.qml` | Hyprland adapter (`focusedMonitorName`, workspaces, toplevels, `activeWorkspaceId`, `focusedFullscreen`, `switchLayout`, `setNightLight`) | `focusedFullscreen` confirms `hyprctl -j activewindow` integer `fullscreen >= 2` (never freezes on maximized `1`). Exposes `focusToplevel`, `closeToplevel`, `moveToplevelToWorkspace`, `toggleToplevelFloating`, `toggleToplevelFullscreen`, `pinToplevel`, `killToplevelPid`. |
| `Depth.qml` | 3-layer Depth Wallpaper state, undo/redo, palette, cutout trigger | When `enabled === false`: skips startup `dotz-palette`, disables `Cava` `Connections`, clears `_undoStack`/`_redoStack`/`_editBackup`/`spots`/`suggestions`/`analysisText`/`palette`. |
| `Media.qml` | MPRIS playback, metadata, artwork, timeline | `timelineConsumers` demand-gating; 1s ticker runs only while playing AND visible (`mediaPopup`/`dashboard`/`controlCenter`/`timelineConsumers > 0`) or `_stuckTicks < 2`. |
| `Network.qml` | Wi-Fi (`net-ctl.sh`), BT, airplane mode (restores prior radio state), night light, `wifi-qr-payload` | Event-driven **`nmcli monitor`** (`0%` CPU idle; fallback 60s poll only if unavailable); clears `networks`/`btDevices` when Control Center closes. |
| `Notes.qml` | Persistent notes + countdown timers (`notes.json`) | Exact **one-shot `Timer`** while Notes tab hidden; 1s tick only while Hub Notes tab is visible. |
| `Notifs.qml` | NotificationServer, history (`notifications.json`), timed DND, app muting | Keep `NotificationServer` registered so DBus clients don't stall. |
| `PluginManager.qml` | Runs `dotz-discover`, manages `activeUi`, `activeOwnsReserveZone`, `fontFiles`, `safeMode`, `boot-guard.json` | URI-safe `fileUrl(path)` helper — **always** use this instead of `"file://" + rawPath`! |
| `Pomodoro.qml` | Focus/break timer & sessions | Shared across Hub and Spotlight. |
| `Power.qml` | Power profiles, suspend/reboot/shutdown/logout | Used by Control Center & Power Menu. |
| `Screenshot.qml` | Region/window/screen capture & recording (`dotz-shot.sh`) | FPS/audio options, live timer, countdown, delete/reveal. |
| `ShellState.qml` | Central panel router (`panel`, `dashboardTab`, `launcherPrefix`, `settingsOpen`, `settingsSection`, `locked`, pickers) | Single source of truth for which overlay is open. |
| `SpotlightEngine.qml` | Blended search, frecency (`frecency.json`), query history (`spotlight-history.json`), calc tape + `ans`, `@windows`, `fd` files, bangs, inline generators, deep providers (`n `, `al `, `nf `, `ssh `, `kill `, `pkg `, `svc `, `$ `), `Ctrl+K` `buildActions(item)` | Lazy-loads `emojis.json` (1,934) & `kaomojis.json` (1,582); **evicts them after 5m idle** when Launcher is closed! |
| `SysStats.qml` | CPU, RAM, uptime | **Zero-fork `/proc` `FileView` reads** (falls back to `awk` only if `/proc` reads empty); demand-gated via `consumers`, `showMeters`, `dashboard`, `settingsOpen`, `TaskMgr.open`, and paused during fullscreen occlusion! |
| `TaskMgr.qml` | Process list, GPU/VRAM, users, startup apps, systemd services (`taskmgr-probe`) | Releases `processes`, `users`, `startupApps`, `services`, `prevProcTicks`, and history arrays immediately on close (`onOpenChanged`). |
| `ThemeEngine.qml` | OS-wide theme sync (`dotz-theme`: GTK, Qt, Kitty, btop, Hyprland, cursors, icons) | Gated on `enabled` (skips media accent & preview when disabled); `releasePreviewCaches()` clears `cursors`, `icons`, `gtkThemes`, `doctor`, previews on Settings close. |
| `Time.qml` | Clock & date + `clock.json` (`use24h`, `showSec`, `styleIdx`) | Exposes `minuteKey`, `dayKey`, `secondConsumers`; aligns `clockTick` to **60s rollover** when `!showSec && secondConsumers === 0`. |
| `Workspaces.qml` | Workspace list + desktop icon resolver | O(1) `_iconPathCache` cleared on `appIconMapChanged`. |

---

## 5. Pure-JS Utilities (`config/quickshell/dotz/utils/` — 13 Libraries)

All use `.pragma library`, have **zero** QML dependencies, and are unit-tested in Node by `dotz-check.sh`:
- `math.js` — Safe recursive-descent math (zero `eval()`/`Function()`), constants (`pi`, `tau`, `phi`, `e`), `sqrt`/`cbrt`/`abs`/trig/inverse-trig/`log`/`log2`/`ln`/`exp`/`round`/`floor`/`ceil`, postfix `n!` & `%`, `0x`/`0b`, and units (length, mass, data, time, speed incl. `km/h`/`m/s`, volume, area, energy, pressure, angle, frequency, temperature).
- `nlpQuick.js` — Offline AI-feel engine (0 ms, 0 cloud): strips filler questions (`what is ...?`), word math (`half`/`double`/`square`/`cube`/`factorial`), stats (`avg`/`sum`/`median`/`min`/`max`/`stddev`), number theory (`is N prime`, `factors of N`, `gcd`, `lcm`), finance (`loan`, `mortgage`, `compound`, `salary`, `$/hr`, `tax`/`vat`, `margin`, `discount`, `tip`, `split`, `% change`), BMI, geometry (`circle`, `sphere`, `hypotenuse`), quadratic solver (`quad a b c`), download ETA (`download 50gb at 100mbps`), dev brain (`chmod`, `cidr`, `http`/`status`, `ascii`/`char`, `roman`, `WxH aspect/rgba`), durations, radix conversions, dates/world clocks, and `remind`/`timer`/`alarm` parsing.
- `clipUtils.js` — Expanded secret regexes, `decodeJwt`, `parseEpoch`, `parseQueryParams`, `buildUrlWithoutParams`, `sortLines`, `dedupeLines`, `stripMarkdown`, `computeLineDiff`, `colorShades`, `wcagBadges`, `tokenEstimate`, `relativeTime`, `formatBytes`, `detectType`.
- `snippets.js` — `makeUuid`, `expand` (`{{date}}`, `{{time}}`, `{{datetime}}`, `{{year}}`, `{{clipboard}}`, `{{uuid}}`).
- `fuzzy.js` — Zero-alloc bitmask matcher, `acronymScore`, `frecencyBoost`.
- `crypto.js` — Pure-JS FIPS 180-4 SHA-256 & crypto helpers.
- `colorMath.js` — HSL/OKLCH/WCAG luminance & contrast helpers.
- `calendar.js` — Pure calendar grid & year-progress helpers.
- `barWidgets.js` — Bar widget layout resolution.
- `chromeContract.js` — Chrome contract helpers for UI skins.
- `depthPresets.js` — Depth widget presets & `autoShadeHex`.
- `settingsRegistry.js` — Single source of truth for Settings navigation groups, pages, search index, and `perfPresets()`.
- `widgetRegistry.js` — Depth widget registry metadata.

---

## 6. Native C11 Helpers (`config/quickshell/dotz/scripts/`)

Rebuild all binaries with:
```bash
./config/quickshell/dotz/scripts/build-native.sh
```
Binaries are gitignored and compiled with `-std=c11 -O2 -Wall -Wextra -Werror` (`-Wpedantic` on all except `dotz-theme.c`).

| Binary | Source | Purpose |
|---|---|---|
| `taskmgr-probe` | `scripts/taskmgr-probe/taskmgr-probe.c` | Fast `/proc` + GPU snapshot JSON for Task Manager & Spotlight `kill ` |
| `dotz-theme` | `scripts/theme-engine/dotz-theme.c` | OS-wide theme sync, discovery, doctor, media accent; `write_atomic()` skips byte-identical files to avoid SSD writes & `inotify`/reload storms |
| `dotz-vault` | `scripts/dotz-vault/dotz-vault.c` | `libsodium` Argon2id + XChaCha20-Poly1305 vault encryption (stdin payloads only!) |
| `dotz-palette` | `scripts/extract-palette/dotz-palette.c` | Fast wallpaper palette extraction (`libpng`/`libjpeg`/`libwebp`) |
| `dotz-mask` | `scripts/depth-mask/dotz-mask.c` | Color-aware border flood-fill depth cutout + **tight alpha bounding-box crop** writing `<out>.rect.json` (`{x,y,w,h,srcW,srcH}`) when saving ≥10% area |
| `dotz-clip` | `scripts/dotz-clip/dotz-clip.c` | Native image hashing/thumbs/dominant color/QR helper |
| `dotz-discover` | `scripts/dotz-discover/dotz-discover.c` | Subcommands: `themes`, `plugins`, `audit-colors`, `validate-manifests`, `audit-isolation`, `scaffold`, `export-state`, `import-state`. Validates `fontFiles`, emits `ownsReserveZone`, ASAN/UBSAN tested with `\uXXXX` round-trip & bad-header guard |
| `dotz-link` | `scripts/dotz-link/dotz-link.c` | Native libcurl SSRF-guarded link preview/favicon/OG fetcher (optional if libcurl headers missing; Python fallback exists) |

**Other key scripts:**
- `scripts/start-dotz.sh` — Sets `umask 0077`, cleans orphaned `__DOTZ_CLIP__`/`cava`/`taskmgr-probe` (`PPID=1`), exports jemalloc & Qt tuning env, checks `DOTZ_LOW_VRAM=1` or `~/.config/dotz/low-vram` → `QSG_RENDER_LOOP=basic`, execs `qs -p "$SHELL_DIR"`.
- `scripts/launch-app.sh` — Detached launcher (`setsid`/cgroup-safe) so restarting `dotz.service` never kills launched apps/browsers (e.g., Zen Browser, Zed).
- `scripts/dotz-check.sh` — Master CI/local gate (C11 strict compiles, WCAG audit, manifest validation, isolation audit, JSON validation, shell/python syntax, ASAN/UBSAN `dotz-discover`, 11 JS unit test suites, `qmllint` sweep).
- `scripts/dotz-diag.sh` — Deep live diagnostics (`--save` writes `/tmp/dotz-diag-*.txt`): RSS/PSS/SwapPss/Private_Dirty/THP/JSGCHeap, DRM VRAM/GTT, Hyprland layers, qmlcache, thread-name histogram, `ctx/s`, health flags.
- `scripts/net-ctl.sh` — NetworkManager & BlueZ helper (`wifi-info`, UUID `wifi-forget`, stdin `wifi-connect-pw` & `wifi-hidden`, `wifi-qr-payload`, BT icon/battery/forget).
- `scripts/dotz-shot.sh` — Screenshot & screen-recording helper.

---

## 7. UI Plugin Contract (`plugins/ui/<id>/manifest.json`)

Every UI skin is an equal plugin loaded by `uiPluginLoader` in `shell.qml`:
- Required: `id`, `kind: "ui"`, `name`, `entry` (relative QML path inside plugin dir — path traversal rejected by `dotz-discover`).
- Important optional fields:
  - `"ownsReserveZone": true` — Plugin's own bar `PanelWindow` sets `exclusionMode: ExclusionMode.Normal` and `exclusiveZone` directly; `shell.qml` skips creating the extra invisible `dotz-bar-reserve` surface (`3 → 2` permanent Wayland surfaces, `-1` `QSGRenderThread`!). Currently enabled on `mania`.
  - `"fontFiles": { "Family Name": "fonts/file.otf" }` — Validated by `dotz-discover` and loaded dynamically via `Instantiator` in `Theme.qml` **only** while that plugin is active (Mania's 5 bundled fonts live in `plugins/ui/mania/fonts/`).
  - `"barPosition": "top" | "bottom"`, `"reserveHeight": 74`, `"layout"`, `"barStyle"`, `"chrome"`, `"fonts"`, `"settings"`, `"preview"`.
- **Safe Mode:** `uiPluginLoader.onStatusChanged` calls `Qt.callLater(() => PluginManager.enterSafeMode(...))` on `Loader.Error` (must be deferred to avoid `Loader.source`/`active` & `activeUiId` binding loops!). If `hyprctl layers` shows `dotz-recovery`, a plugin failed to load or `boot-guard.json` hit `failures >= 2`.
- **Testing all 3 plugins:** Whenever modifying `core/kit/*`, `core/surfaces/*`, `services/*`, or `shell.qml`, verify **all three** (`mania`, `minecraft`, `dotz-os`) boot without `dotz-recovery`!

---

## 8. Key Subsystems Quick Reference

### Smart Spotlight & Clipboard Studio (`Launcher.qml`, `modules/launcher/`)
- **Mode A — Smart Spotlight** (`SUPER` / `toggleLauncher`): Expressive Mania chrome (`Theme.canvas` + `4px` `Theme.ink` border, lagging offset shadow, `ManiaHeader`, `Slant` count pill + `CutoutText`, `Slant` search bar + rows with spring kick-right, `OutBack` `ListView` transitions, silent scroll stagger via `_initialRevealDone` after 350ms). Widens for **`Ctrl+Y` Quick Look** (`SpotlightQuickLook.qml`).
- **Mode B — Two-Pane Clipboard & Vault Studio** (`SUPER+V` / `clip ` / `fav `): Grouped `ClipboardListPane.qml` (`PASTE STACK`, `PINNED & VAULT`, `TODAY`, `YESTERDAY`, `EARLIER`, animated whip-out delete) + lazy-loaded `Loader` wrapping `ClipboardPreviewPane.qml` (Secret Shield `LOCK NOW`, Inline Edit `Ctrl+E`, Tag Picker `Ctrl+T`, Line Diff `Ctrl+M`, Image/OCR, Color WCAG+shades, JWT decoder, Epoch converter, Link query-param cleaner, transforms, `NOTE`, `COPY FULL`).
- **Mode C — Emoji & Kaomoji Grid** (`:` / `kao `): `EmojiGridPane.qml` with spring pop-shadow cells & Recent row.
- **Universal Action Panel** (`Ctrl+K`): Searchable `SpotlightActionPanel.qml` driven by `SpotlightEngine.buildActions(item)`.
- **Prefixes:** `@` windows, `f ` / `~/` / `/` files (`fd`), `?` / `!bang` web, `s ` / `;` snippets, `n ` notes, `al ` alarms, `nf ` notifs, `ssh `, `kill `, `pkg `, `svc `, `$ `, `:`, `kao `, `clip `, `fav `, `>`, `=`.
- **Empty State:** All 3 stage views are gated with `&& win.results.length > 0` so `CLIPBOARD EMPTY` / `NO MATCH` never overlaps underlying panes.
- **Icons:** `clipboard` uses its own 16-bit golden-clamp Mania sprite (`components/icons/clipboard.png`), NOT `note` (which is reserved strictly for Music / Sound Test & Notes!).

### Bar & Auto-Hide (`modules/Bar.qml`, `core/behaviors/AutoHideController.qml`)
- Owns `exclusiveZone` (`ownsReserveZone: true` → no separate `dotz-bar-reserve` surface).
- Optional sections (`BarWorkspaces`, `BarMediaChip`, `meters`) use lazy **`Loader`s WITHOUT explicit `width`/`height` bindings** (see Gotcha #2 below!).
- Auto-hide uses a single persistent `Region { id: barMask; item: topAutoHide.revealed ? collapsedInputMask : topEdgeTrigger }`, a `z: 200` `MouseArea` (`acceptedButtons: Qt.NoButton`, `edgeTriggerPx: 8`, `revealDelayMs: 90`) on `topEdgeTrigger`, and a **passive `HoverHandler` directly on `Item { id: bar }`** (plus full-width `topZoneHover` on `collapsedInputMask`) so it never hides while hovering interactive bar children.

### Settings (`modules/SettingsWindow.qml`, `modules/settings/`)
- 4 sidebar groups / 9 pages driven by `utils/settingsRegistry.js`.
- `PerformanceTab.qml` includes **Performance Presets**, **One-Click Eco Profile**, and **Ultra-Low VRAM Mode (`QSG_RENDER_LOOP=basic`)** with explicit honest trade-offs/downfalls.
- `SpotlightTab.qml` manages default web bang, frecency reset, enter-pastes, `secretPolicy`, and snippets.
- `SettingRow.qml` uses explicit numeric `width`/`x` bindings + `Text.WordWrap` + `_ctrlRev` recomputation (never sibling anchors) so descriptions never collide with controls.

---

## 9. Verified Performance Baseline & A/B Tuning Matrix

### Cumulative Optimization Result (`6183347` → `4b8df35`, idle on `mania`)
| Metric | Before | After | Delta |
|---|---:|---:|---:|
| **`Rss`** | `274.1 MB` | **`232.1 MB`** | **`-42.0 MB`** |
| **`Pss + SwapPss`** | `223.7 MB` | **`184.5 MB`** | **`-39.2 MB`** |
| **`Private_Dirty`** | `132.6 MB` | **`103.1 MB`** | **`-29.5 MB`** |
| **`[anon]`** | `95.2 MB` | **`68.5 MB`** | **`-26.7 MB`** |
| **`VRAM / GTT` (GPU total)** | `58.8 / 49.8` (`108.6 MB`) | **`51.3 / 43.6` (`94.9 MB`)** | **`-13.7 MB`** |
| **`clipboard.json`** | `3.2 MB` | **`738 KB`** | **`-77%`** (`44` blobs offloaded) |
| **Permanent Wayland surfaces** | `3` | **`2`** (`dotz-wallpaper`, `dotz-bar`) | **`-1` EGL surface** |
| **Idle forks / hr** | `~1,584` (`awk` + `nmcli`) | **`0`** | **`-1,584/hr`** |
| **Idle `vol ctx/s`** | `~41.1 / s` | **`~20 / s`** | **`-51%`** |
| **`Canvas` FBOs** | `PixelIcon` per-instance | **`0`** | **100% eliminated** |

### Live `start-dotz.sh` A/B Matrix (Do NOT blindly change defaults!)
| Flag | `RSS` | `PSS` | `PD` | `THP` | `VRAM` | `GTT` | Verdict |
|---|---:|---:|---:|---:|---:|---:|---|
| **`BASE` (current default)** | **`230.1M`** | **`174.6M`** | **`101.0M`** | **`8.0M`** | `48.8M` | `48.1M` | **Keep! Best overall balance** |
| `QS_DISABLE_FILE_WATCHER=1` | `237.5M` | `188.0M` | `104.5M` | `10.0M` | `55.3M` | `45.5M` | Worse — rejected |
| `QSG_ATLAS_WIDTH/HEIGHT=512` | `234.1M` | `186.5M` | `105.3M` | `12.0M` | `57.3M` | `37.6M` | Worse — rejected |
| `QSG_RENDER_LOOP=basic` | `244.2M` | `197.6M` | `116.6M` | `10.0M` | **`26.0M`** | `62.4M` | **Opt-in only** (`DOTZ_LOW_VRAM=1` / `~/.config/dotz/low-vram`) |
| `narenas:1,tcache_max:2048` | `228.9M` | `181.2M` | `99.7M` | `8.0M` | `46.1M` | `56.8M` | Mixed (`+6.6M` PSS, `+8.7M` GTT) — rejected |

- **NEVER** disable `USE_JEMALLOC=ON` (glibc spiked THP `8 MB → 74 MB` and `Private_Dirty` to `336 MB`!).
- **NEVER** drop `QSG_TRANSIENT_IMAGES=1` or `QML_FORCE_DISK_CACHE=1`.
- **NEVER** set `mipmap: true` on pre-sized images (`sourceSize` already matches display size; mipmaps waste `+33%` VRAM).
- **NEVER** add `layer.enabled: true` broadly (allocates offscreen GPU FBOs!).

---

## 10. Hard-Won Gotchas (Read Carefully — Saves Hours!)

1. **`QSG_TRANSIENT_IMAGES=1` + `cache: true` = BLACK SQUARES across windows!**
   - `QSG_TRANSIENT_IMAGES=1` discards CPU `QImage` pixels after the first GL upload. When a *second* `QSGRenderThread` window (Bar vs Hub vs Settings) tries to upload the same cached icon URL, it gets blank/black squares!
   - **Rule:** Keep `cache: false` on `PixelIcon.qml` (uses crisp `40×40` PNG sprites, ~7 KB total, avoiding `QtSvg` overhead too).
2. **`Loader { width: item ? item.width : 0 }` collapses children to `0`!**
   - In Qt Quick, setting an explicit `width`/`height` on a `Loader` forces the loaded `item` to resize *to the `Loader`* (initially `0`!), collapsing `BarMediaChip` and letting trays overlap meters!
   - **Rule:** Omit `width`/`height` on `Loader` inside positioners; expose `implicitWidth`/`implicitHeight` on the loaded root (e.g. `BarMediaChip.qml`) and call `row.forceLayout()` in `onLoaded`.
3. **Qt 6.12 forbids `implicitWidth`/`implicitHeight` assignment on `Row`/`Column`/`Grid`/`Flow`!**
   - Fails with `Invalid property assignment: "implicitHeight" is a read-only property`. Always wrap positioners in an `Item` if you need writable `implicitWidth`/`implicitHeight` (fixed in `CcSignalBars.qml` and `DotzEqBars.qml`).
4. **Never shadow `Rectangle.color` with `property color color:`!**
   - Assigning `color: Theme.track` in the same file triggers `Property value set multiple times` and breaks plugin loading (`DotzMeter.qml` bug that crashed `minecraft`!). Wrap the `Rectangle` inside an `Item`.
5. **Defer `PluginManager.enterSafeMode()` inside `Loader.onStatusChanged` with `Qt.callLater(...)`!**
   - Calling it synchronously triggers binding loops on `Loader.source`/`active` and `PluginManager.activeUiId`.
6. **Auto-hide `HoverHandler` must live ON `bar` itself, NOT only on a sibling mask `Item`!**
   - Sibling hover handlers lose hover whenever a higher-z `MouseArea` inside `bar` owns the pointer. Use a passive `HoverHandler` directly on `bar` AND a `MouseArea { acceptedButtons: Qt.NoButton }` on `topEdgeTrigger` with a single persistent `Region`.
7. **`SettingRow` uses explicit numeric `width`/`x` bindings + `Text.WordWrap`, NOT sibling anchors or `\n` in `desc`.**
   - Avoids descriptions running under buttons (`APPLY ECO PROFILE`) and out of cards.
8. **Quickshell `Process` has NO `errorOccurred` signal.**
   - Use a `_didStart` boolean + `onRunningChanged` / `onExited` to detect spawn failures.
9. **Always guard optional `modelData` properties on mode-switching delegates!**
   - During `ListView.model` swaps between Spotlight & Clipboard rows, use `items: win.isClipMode ? win.results : []`, `!!modelData.isImage`, `String(modelData.emoji || "")`, and null-guard `root.item` (`root.item ? root.item.id : -1`).
10. **Qt V4 JS `fullLen.toLocaleString()` can emit decimals (`12,345.00`)!**
    - Format integers with `String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ",")`.
11. **`log2(x)` implicit-multiplication regex trap in `math.js`.**
    - Don't let `(\d)\s*\(` rewrite `log2(1024)` into `log2*(1024)`!
12. **Hyprland on this machine uses Lua dispatch.**
    - Legacy `hyprctl dispatch global ...` or `movecursor` fails; use `hl.dsp.*` (`hl.dsp.focus(...)`, `hl.dsp.exit()`). `hl.dsp.movecursor` is not exposed in this Lua API.
13. **Never put `MouseArea { anchors.fill: parent }` inside a `Row`/`Column`!**
    - Causes `Cannot specify ... anchors for items inside Row. Row will not function.` Place it as a sibling outside.
14. **Calling `Launcher.qml` `SpotlightPasswordModal`:** It is a horizontal `Slant` bar (`height: 54`, full inner width), NOT a square centered box.

---

## 11. Security & Privacy Invariants

- **Detached launches only:** Every URL, file open, app, and web bang goes through `scripts/launch-app.sh` (never raw `Qt.openUrlExternally` or `sh -c`).
- **Secrets strictly via `stdin`:** Never pass passwords, vault keys, clipboard secrets, QR payloads, or Wi-Fi passphrases in argv or environment variables.
- **Owner-only files:** `start-dotz.sh` sets `umask 0077`; `clipboard-blobs/*.txt` and state JSONs are `0600`.
- **Password managers respected:** Honor `x-kde-passwordManagerHint` (`secret`) so copies from KeePassXC/Bitwarden/1Password aren't persisted in plaintext. Generated `pass [len]` values copy transiently (`isSecretGen: true`, never saved).
- **No `eval()` / `Function()`**, full `textFormat: Text.PlainText` on all untrusted clipboard/window/filename/notification strings.
- **URI-encode all `file://` image URLs** via `PluginManager.fileUrl(path)` (never `"file://" + rawPath`, breaks on spaces/`#`/`%`/`?`).
- **Zero unsolicited network calls:** Quick Look, Emoji, Spotlight NLP, JWT, Epoch, WCAG, Diff, and Calc are 100% offline.

---

## 12. Verification & Dev Commands

```bash
# 1. Build all 8 native C11 helpers (after editing any *.c)
./config/quickshell/dotz/scripts/build-native.sh

# 2. Full validation gate (MUST exit 0 before committing!)
./config/quickshell/dotz/scripts/dotz-check.sh

# 3. Restart live shell service
systemctl --user restart dotz.service

# 4. Check Hyprland layers & Safe Mode status (MUST NOT show dotz-recovery!)
hyprctl layers
cat ~/.local/state/dotz/boot-guard.json   # expect {"failures":0,...} after ~4s

# 5. Live IPC smoke tests (list all endpoints with `ipc show`)
qs -p /home/zidan/dotz/config/quickshell/dotz ipc show
qs -p /home/zidan/dotz/config/quickshell/dotz ipc call dotz toggleLauncher
qs -p /home/zidan/dotz/config/quickshell/dotz ipc call dotz toggleClipboard
qs -p /home/zidan/dotz/config/quickshell/dotz ipc call dotz toggleEmoji
qs -p /home/zidan/dotz/config/quickshell/dotz ipc call dotz toggleCalc
qs -p /home/zidan/dotz/config/quickshell/dotz ipc call dotz openSettings performance
qs -p /home/zidan/dotz/config/quickshell/dotz ipc call dotz closePanel

# 6. Check live plain-text log for QML errors/warnings/loops
latest=$(ls -t /run/user/1000/quickshell/by-id/*/log.log | head -n 1)
grep -iE "warn|error|unable to assign|typeerror|referenceerror|binding loop|invalid property|unavailable|multiple times" "$latest"

# 7. Deep RAM / VRAM / GTT / thread / ctx-switch report
./config/quickshell/dotz/scripts/dotz-diag.sh
./config/quickshell/dotz/scripts/dotz-diag.sh --save   # writes /tmp/dotz-diag-*.txt

# 8. Check exact IPC / live window screenshot when debugging visual issues
# (Example: grab a FloatingWindow rect via hyprctl clients -j + grim -g)
```

---

## 13. Git Workflow

- **Atomic commits:** One logical change (usually 1 file, or tightly coupled C+QML pair) per commit.
- **No pushing unless requested.**
- **Sandbox note (for Antigravity agents):** Commands touching `.git/`, `systemctl --user`, `hyprctl`, `qs ... ipc`, `grim`, or `/run/user/1000/quickshell/` require host access (`BypassSandbox: true`). Run `build-native.sh`, `dotz-check.sh`, `rg`, file edits, and Python scripts sandboxed (`BypassSandbox: false`).
- **Commit style examples from recent history:**
  - `fix(core-kit): wrap DotzMeter in Item to stop shadowing Rectangle.color`
  - `perf(clipboard): offload text clips >8KB to 0600 disk blobs (3.2MB->~350KB)`
  - `feat(nlp): add word math, stats, primes, finance, BMI, geometry, quad solver & dev brain`
  - `style(launcher): restore expressive Mania chrome, Slant rows, CutoutText & springs`

---

## 14. Remaining Roadmap (See `KnownIssues.md`)

Everything major (Batches 1–5, Control Center Redesign, Smart Spotlight & Two-Pane Clipboard Studio, Mania UI restoration, AI-feel Calc, Zero-Visual-Change Optimization, Eco/Low-VRAM Settings, 16-bit clipboard icon, auto-hide fix, `PixelIcon` black-square fix, and `minecraft`/`dotz-os` plugin fixes) is **done and verified**.

Remaining unmade future items tracked in [KnownIssues.md](file:///home/zidan/dotz/KnownIssues.md):
- **`dotz-qs` custom Quickshell fork** + pure-C11 **`dotz-supervisor`** fullscreen hibernate daemon (isolated signed pacman package for `Memory.trim("deep"|"hibernate")`, `releaseOnHide`, and `0.0 MB` VRAM/RAM during true fullscreen games).
- **Optional layout cleanup:** Move remaining Mania visual QML files in `modules/` into `plugins/ui/mania/` (Mania fonts are already moved).
- **User data cleanup:** Move legacy `~/.local/share/dotz/depth-venv` (`~794 MB`) to `~/.local/share/dotz-venv`.
- **Full-OS roadmap:** Theme Editor GUI, additional UI skins, standalone `qs` apps (File Manager, libvterm Terminal, detached Task Manager), DDC/CI multi-monitor brightness, `fprintd` unlock UI, alarm weekday repeat pills, and Theme Engine v2 single target registry + self-contained Kvantum template.
- **External desktop leftovers:** Qt `6.12.0` vs `6.12.1` ABI mismatch warning, missing Waydroid/Millida external `.desktop` icons, HyDE leftover watchers.
