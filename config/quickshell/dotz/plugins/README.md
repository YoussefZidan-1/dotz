# dotz Plugin Architecture

**dotz** is a skin-agnostic **core renderer & engine** for Hyprland (Quickshell / Qt 6 / QML).
Everything visual — **Sonic Mania**, **Minecraft Classic**, or any user skin — is an equal first-class plugin!

## Core vs Plugins

```
dotz/
├── shell.qml                   # Pure Core Host (wallpaper, depth, active UI plugin Loader, IPC, shortcuts)
├── services/                   # Shared headless engines (100% reused by every skin — zero duplication!)
│   ├── SpotlightEngine.qml     #   Apps, Emoji (1,934), Kaomoji (1,582), Clipboard, Vault, Calc, Commands
│   ├── Workspaces.qml          #   Active workspace, window presence, title, DesktopEntries icon lookup
│   ├── PluginManager.qml       #   Discovers ui/colors/widgets plugins & resolves layout/surface/settings
│   ├── Media.qml, Audio.qml, Brightness.qml, Network.qml, Notifs.qml, Cava.qml
│   ├── Clipboard.qml, Notes.qml, Pomodoro.qml, Alarms.qml, Time.qml, SysStats.qml
│   └── ThemeEngine.qml, Depth.qml, TaskMgr.qml, Compositor.qml, ShellState.qml
├── utils/
│   ├── barWidgets.js           # Shared Bar/Dock widget registry & layout resolver
│   ├── chromeContract.js       # Theme chrome contract (slant/radius/shadow/button/header style)
│   └── widgetRegistry.js       # Desktop/depth widget manifest registry
└── plugins/
    ├── ui/<id>/                # Full swappable UI shell plugins (both Mania & Minecraft live here!)
    │   ├── manifest.json       #   Declarative metadata, layout, barStyle, surface, chrome, settings
    │   ├── <Entry>.qml         #   Thin renderer consuming dotz core services
    │   └── theme.json          #   Optional bundled color palette
    ├── colors/<id>/            # Color palette plugins (auto-discovered by Settings -> Themes & Plugins)
    └── widgets/<id>/           # Drop-in desktop/depth widget plugins
```

User plugins in `~/.config/dotz/plugins/{ui,colors,widgets}/<id>/` override built-ins with the same `id`.

## Full `manifest.json` Schema (UI Shell Plugin)

```json
{
  "id": "my-shell",
  "kind": "ui",
  "name": "My Shell",
  "version": "1.0.0",
  "author": "you",
  "description": "Custom desktop shell plugin.",
  "barPosition": "bottom",
  "entry": "MyShell.qml",
  "theme": "theme.json",
  "layout": {
    "left": ["hub", "launcher", "settings", "separator"],
    "center": ["workspaces"],
    "right": ["separator", "media", "volume", "control", "notifications", "clock"]
  },
  "barStyle": {
    "shape": "bevel",
    "showXpBar": true,
    "showActiveTitle": true
  },
  "surface": {
    "panelFace": "#C6C6C6",
    "slotFill": "#8B8B8B",
    "lightBevel": "#FFFFFF",
    "darkBevel": "#555555",
    "outline": "#1E1E1E",
    "tooltipBg": "#E0100010",
    "tooltipBorder": "#5000FF"
  },
  "chrome": {
    "style": "pixel",
    "buttonStyle": "bevel",
    "headerStyle": "titlebar",
    "usePixelIcons": true,
    "useCutoutText": false,
    "showRings": false
  },
  "settings": [
    { "key": "autoHide", "type": "bool", "label": "Auto-Hide Bar", "default": false },
    { "key": "barScale", "type": "int", "label": "Scale", "min": 80, "max": 125, "step": 5, "suffix": "%", "default": 100 },
    { "key": "mode", "type": "choice", "label": "Mode", "options": ["compact", "full"], "default": "compact" }
  ]
}
```

## Available Built-in Bar/Dock Widget IDs (`utils/barWidgets.js`)

`hub`, `launcher`, `settings`, `workspaces`, `media`, `volume`, `control`, `notifications`, `clock`, `power`, `separator`

Users can toggle widgets live in **Settings → PLUGINS → Dock / Bar Widget Layout**, stored under `config.json -> plugins.settings.<uiId>.layout`.
