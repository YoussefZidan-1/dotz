# dotz Plugin Guide

Drop plugins into `~/.config/dotz/plugins/` (or built-in `config/quickshell/dotz/plugins/`):

- **UI Shell Plugin:** `plugins/ui/<id>/manifest.json` + `<entry>.qml` + optional `theme.json`
- **Color Palette Plugin:** `plugins/colors/<id>/manifest.json` + `<theme>.json`
- **Widget Plugin:** `plugins/widgets/<id>/manifest.json` + `<entry>.qml`

## Declarative `manifest.json` Settings Schema

Any UI plugin can declare customizable settings with **zero QML settings code**:

```json
{
  "id": "my-shell",
  "kind": "ui",
  "name": "My Shell",
  "version": "1.0.0",
  "barPosition": "bottom",
  "entry": "MyShell.qml",
  "theme": "theme.json",
  "settings": [
    { "key": "autoHide", "type": "bool", "label": "Auto-Hide Bar", "default": false },
    { "key": "barScale", "type": "int", "label": "Scale", "min": 80, "max": 125, "step": 5, "suffix": "%", "default": 100 },
    { "key": "mode", "type": "choice", "label": "Mode", "options": ["compact", "full"], "default": "compact" }
  ]
}
```

Read & persist inside your QML shell with:

```qml
readonly property bool autoHide: !!PluginManager.getSetting("my-shell", "autoHide", false)
```

When a custom UI plugin is active, **Mania `Drawers.qml` is completely unloaded** — your shell owns the bar, launcher, OSD, notifications, control center, and power menu cleanly.
