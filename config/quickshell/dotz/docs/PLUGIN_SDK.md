# dotz Plugin SDK & Developer Guide

Build **standalone UI skins**, **pure Color Themes (Schema v2)**, and **drop-in widgets** for `dotz` with zero core edits and zero cross-plugin dependencies.

## Architecture

```mermaid
flowchart LR
    Host["shell.qml (Core Host)"] --> PM["PluginManager + RecoveryShell"]
    Host --> Theme["Theme.qml (Pure Color Schema v2 + WCAG)"]
    PM --> Discover["dotz-discover (C11)"]
    Theme --> Discover
    PM --> Skin["Active UI Plugin (plugins/ui/&lt;id&gt;)"]
    Skin --> Kit["core/kit (Neutral Default Primitives)"]
    Skin --> Surfaces["core/surfaces (Shared Productivity Views)"]
    Theme --> C11Theme["dotz-theme (C11 OS Sync)"]
```

- **UI Plugin (`plugins/ui/<id>/`)** = geometry, chrome, fonts, optional `kit/` overrides, optional `surfaces/` overrides. **No hardcoded palette hexes.**
- **Color Theme (`colors/<id>.json`)** = pure colors + optional terminal ANSI 0–15 + `kind: "dark" | "light"`. **No `fonts`, `shape`, `chrome`, `motion`, `fx`, `barPosition`, or `layout`.**
- Switching UI skins **never** overwrites your active Color Theme (plugins may suggest `"recommendedColorTheme"`).

---

## Quick Start (Native C11 Scaffolder)

Use the built-in zero-dependency C11 tool `dotz-discover`:

```bash
BIN=./config/quickshell/dotz/scripts/dotz-discover/dotz-discover

# Scaffold starters under ~/.config/dotz/
$BIN scaffold ui my-skin
$BIN scaffold colors my-palette
$BIN scaffold widget my-widget
$BIN scaffold bar-widget my-pill

# Validate before sharing
$BIN validate-manifests ~/.config/dotz/plugins
$BIN audit-colors ~/.config/dotz/colors
$BIN audit-isolation ./config/quickshell/dotz
```

---

## Pure Color Theme Contract (`colors/<id>.json`, Schema v2)

| Canonical v2 Token | Legacy v1 Alias | Purpose |
| --- | --- | --- |
| `bg` | `canvas` | Primary background / desktop canvas |
| `bgAlt` | `night` | Alternate deep background |
| `surface` | `surfaceDark` | Card / panel / popup surface |
| `surfaceDeep` | `surfaceDeep` | Recessed input / slot / track surface |
| `border` | `gridLine` | Subtle divider / card border |
| `borderStrong` | `outline` | Strong outer frame border |
| `shadow` | `ink` | Hard shadow / strong ink |
| `scrim` | `dim` | Modal backdrop dim |
| `text` | `text` | Primary text on `surface` |
| `textOnBg` | `textOnCanvas` | Primary text on `bg` |
| `accent` / `accentDeep` | `blue` / `blueDeep` | Primary interactive accent |
| `secondary` / `secondaryDeep` | `gold` / `goldDeep` | Highlight / secondary accent |
| `danger` / `dangerDeep` | `red` / `redDeep` | Destructive / alert state |
| `success` / `successDeep` | `green` / `greenDeep` | Positive / active state |
| `info` / `infoDeep` | `cyan` / `cyanDeep` | Info / accent state |
| `warning` | `gold` | Warning state |

`Theme.qml` automatically computes WCAG 2.1 contrast-safe tokens (`onBg`, `onSurface`, `onAccent`, `onSecondary`, `onDanger`, `onSuccess`) and theme-reactive bevels (`bevelLight`, `bevelDark`, `insetLight`, `insetDark`, `textShadow`).

---

## Neutral Core Kit (`qs.core.kit`)

Use these primitives so every UI plugin automatically matches any Color Theme:

| Component | Key Properties / Signals |
| --- | --- |
| `DotzPanel` | `padding`, `showShadow`, `showDecor`, `animActive` |
| `DotzCard` | `padding`, `highlighted`, `accentColor` |
| `DotzButton` | `text`, `iconKind`, `variant` (`default`/`primary`/`danger`/`ghost`), `active`, `enabled`, `compact`, `clicked()` |
| `DotzSlider` | `value` (0..1), `text`, `valueText`, `iconKind`, `accentColor`, `wheelEnabled`, `moved(v)` |
| `DotzToggle` | `checked`, `enabled`, `toggled()` |
| `DotzHeader` | `text`, `subtitle`, `fontSize` |
| `DotzBadge` | `text`, `tone` (`neutral`/`accent`/`success`/`warning`/`danger`) |
| `DotzScrollBar` | `required property Flickable flick` |
| `DotzMeter` | `value` (0..1), `segments`, `color`, `charging`, `showText`, `centerText` |
| `DotzTooltip` | `text`, `subText` |
| `DotzIcon` | `kind`, `size`, `color` |

---

## Shared Core Surfaces (`qs.core.surfaces`)

Drop any of these straight into your UI plugin — zero re-implementation required:

- `HubSurface` (tabbed host combining all 5 views below)
- `CalendarView`, `NotesView`, `PomodoroView`, `ClockView`, `MediaView`
- `ThemePicker` (separated UI Skin × Color Theme live mix-and-match picker)
- `RecoveryShell` (built-in Safe Mode shell mounted automatically on plugin error or 2 consecutive startup crashes)

---

## Safe Mode & Recovery

`PluginManager.qml` tracks startup health in `~/.local/state/dotz/boot-guard.json`. Clean shutdowns and 4 seconds of healthy uptime reset the counter to `0`. If `plugins/ui/` is empty, the active entry fails to load, or startup crashes twice in a row, `shell.qml` automatically mounts `RecoveryShell`.

---

## Architecture & Strict Isolation Contract

```txt
utils/ (pure JS)  <--  services/ (22 singletons)  <--  core/ (kit, behaviors, surfaces)  <--  plugins/ui/* (equal skins)
```

Every UI plugin lives under `plugins/ui/<id>/` (built-in) or `~/.config/dotz/plugins/ui/<id>/` (user drop-in) and is loaded through the single `uiPluginLoader` slot in `shell.qml`.

### Hard Rules (Enforced by `dotz-discover audit-isolation`)
- **Zero cross-plugin references** across `.qml`, `.js`, `.json`, and `qmldir` files.
- **Zero relative path escapes** (`../` may never escape above the plugin root — guarantees standalone `~/.config/dotz/plugins/ui/<id>/` installs work identically).
- **Zero `import qs.modules`** in any UI plugin (all 3 built-in skins — `mania`, `minecraft`, `dotz-os` — own 100% of their bar, drawers, launcher, hub, control center, notifications, OSD, and power menu).
- **Zero `import qs.components`** in UI plugins (legacy `--allow-components=mania` remains temporarily only while the 7 shared host overlays in `shell.qml` still share `components/`).
- **Zero hardcoded plugin IDs** in `shell.qml`, `services/`, `theme/`, `core/`, or `utils/`.
- **Zero raw `#HEX` literals** in `core/`.
- **No `plugins/ui/<id>` references** from `services/`, `theme/`, `core/`, `modules/`, `components/`, or `shell.qml`.

### Pure Helper Facades (No `../../../utils/*.js` Needed!)
Standalone UI plugins call shared pure-JS helpers through `qs.services`:
- `PluginManager.workspaceFlags(style, iconUrl)`
- `PluginManager.mediaClickAction(isRight, isMiddle)`
- `Clipboard.decodeJwt(text)`, `parseEpoch(text)`, `parseQueryParams(text)`, `buildUrlWithoutParams(url, skipMap)`, `wcagBadges(colorInfo)`, `colorShades(colorInfo)`, `statsFor(text)`, `computeLineDiff(a, b)`, `relativeTime(ts, nowMs)`, `tokenEstimate(text)`, `formatBytes(bytes)`

### Manifest Contract v2 (`manifest.json`, Validated by `dotz-discover validate-manifests`)
| Field | Type / Rule | Purpose |
| --- | --- | --- |
| `apiVersion` | int `>= 1` | Contract version (`2` recommended) |
| `id`, `name` | required non-empty string | Unique ID within kind (`ui`/`colors`/`widgets`/`bar-widgets`) & display label |
| `entry` | relative path inside plugin dir | Root QML entry loaded by `uiPluginLoader` (traversal blocked) |
| `barPosition` | `"top" \| "bottom" \| "left" \| "right"` | Edge where host reserves space |
| `reserveHeight` | int `>= 0` | Exclusive zone height in logical px |
| `ownsReserveZone` | bool | When `true`, plugin owns its own `exclusiveZone` (no extra host surface!) |
| `recommendedColorTheme` | string | Suggested pure v2 palette (never overwrites user theme automatically) |
| `fontFiles` | `{ family: relPath }` | Bundled fonts loaded dynamically ONLY while this plugin is active |
| `kit`, `surfaces` | `{ slot: relPath }` | Optional per-plugin overrides validated inside plugin dir |
| `settings` | array of `{ key, label, type, ... }` | `type` in `bool\|int\|choice\|string\|color`; `choice` requires `options[]`; `int` enforces `min <= max` |

### Resilient Fallback
If the configured `plugins.ui` plugin is deleted or missing, `PluginManager` reconciles cleanly to the first stable remaining plugin (updating `activeUiId` and `plugins.cachedEntry` instead of reading/writing a ghost ID or tripping Safe Mode). `RecoveryShell` mounts only if zero valid UI plugins exist, the active plugin fails to load, or startup crashes twice in a row.

---

## Verification Before Committing

Run `./config/quickshell/dotz/scripts/dotz-check.sh` — it enforces:
1. Strict C11 `-Wall -Wextra -Werror` builds across all 8 native helpers.
2. Pure Color Theme Schema v2 + WCAG `>= 4.5:1` contrast gate (`dotz-discover audit-colors`).
3. Strict manifest v2 & path-traversal validation (`dotz-discover validate-manifests`).
4. Plugin isolation, zero `qs.modules`, zero path escapes, zero core leaks, and zero raw hexes in `core/` (`dotz-discover audit-isolation`).
5. **Solo UI plugin isolation smoke test** (copies each UI plugin alone into a temp dir and verifies it validates & discovers cleanly with zero errors).
6. JSON validation, helper syntax checks, 11 pure-JS unit test suites, and `qmllint` sweep across all layers including plugin subdirs.
