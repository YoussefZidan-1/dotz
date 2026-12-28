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

## Verification Before Committing

Run `./config/quickshell/dotz/scripts/dotz-check.sh` — it enforces:
1. Strict C11 `-Wall -Wextra -Werror` builds across all 8 native helpers.
2. Pure Color Theme Schema v2 + WCAG `>= 4.5:1` contrast gate (`dotz-discover audit-colors`).
3. Manifest & path-traversal validation (`dotz-discover validate-manifests`).
4. Plugin isolation, zero core leaks, and zero raw hexes in `core/` (`dotz-discover audit-isolation`).
5. JSON validation, helper syntax checks, 9 pure-JS unit test suites, and `qmllint` sweep.
