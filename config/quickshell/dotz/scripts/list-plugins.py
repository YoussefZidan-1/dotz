#!/usr/bin/env python3
"""Auto-discover dotz UI, Color, and Widget plugins from built-in and user dirs.

Layout:
  <root>/ui/<id>/manifest.json      -> Full swappable QML shell UI plugin
  <root>/colors/<id>/manifest.json  -> Color palette plugin (or *.json)
  <root>/widgets/<id>/manifest.json -> Depth/Desktop widget plugin

User plugins in ~/.config/dotz/plugins/ override built-in plugins with the same id.
Prints JSON: { "ui": [...], "colors": [...], "widgets": [...] }
"""
import json
import os
import sys


def load_manifest(path, kind, folder_id, source):
    try:
        with open(path, "r", encoding="utf-8") as f:
            d = json.load(f)
    except Exception:
        return None
    if not isinstance(d, dict):
        return None
    base_dir = os.path.dirname(path)
    pid = str(d.get("id") or folder_id).strip()
    if not pid:
        return None
    entry_rel = str(d.get("entry") or "").strip()
    theme_rel = str(d.get("theme") or "").strip()
    entry_abs = os.path.normpath(os.path.join(base_dir, entry_rel)) if entry_rel else ""
    theme_abs = os.path.normpath(os.path.join(base_dir, theme_rel)) if theme_rel else ""
    return {
        "id": pid,
        "kind": kind,
        "name": str(d.get("name") or pid.title()),
        "version": str(d.get("version") or "1.0.0"),
        "author": str(d.get("author") or "dotz"),
        "description": str(d.get("description") or ""),
        "barPosition": str(d.get("barPosition") or "top"),
        "reserveHeight": int(d["reserveHeight"]) if "reserveHeight" in d and d["reserveHeight"] is not None else None,
        "source": source,
        "dir": base_dir,
        "entry": entry_abs if (entry_abs and os.path.isfile(entry_abs)) else "",
        "theme": theme_abs if (theme_abs and os.path.isfile(theme_abs)) else "",
        "preview": d.get("preview") if isinstance(d.get("preview"), dict) else {},
        "capabilities": d.get("capabilities") if isinstance(d.get("capabilities"), dict) else {},
        "inspectorSections": d.get("inspectorSections") if isinstance(d.get("inspectorSections"), list) else [],
        "schema": d.get("schema") if isinstance(d.get("schema"), list) else [],
        "defaults": d.get("defaults") if isinstance(d.get("defaults"), dict) else {},
        "accentToken": str(d.get("accentToken") or ""),
        "shortLabel": str(d.get("shortLabel") or ""),
        "prefix": str(d.get("prefix") or ""),
        "settings": d.get("settings") if isinstance(d.get("settings"), list) else [],
        "layout": d.get("layout") if isinstance(d.get("layout"), dict) else {},
        "barStyle": d.get("barStyle") if isinstance(d.get("barStyle"), dict) else {},
        "surface": d.get("surface") if isinstance(d.get("surface"), dict) else {},
        "chrome": d.get("chrome") if isinstance(d.get("chrome"), dict) else {},
    }


def scan_kind(roots, kind):
    found = {}
    for source, root in roots:
        kdir = os.path.join(root, kind)
        if not os.path.isdir(kdir):
            continue
        for name in sorted(os.listdir(kdir)):
            pdir = os.path.join(kdir, name)
            manifest = os.path.join(pdir, "manifest.json")
            if os.path.isdir(pdir) and os.path.isfile(manifest):
                item = load_manifest(manifest, kind, name, source)
                if item:
                    found[item["id"]] = item
    return sorted(found.values(), key=lambda x: (0 if x["id"] == "mania" else 1, x["name"].lower()))


def main():
    builtin_root = sys.argv[1] if len(sys.argv) > 1 else ""
    user_root = sys.argv[2] if len(sys.argv) > 2 else os.path.join(
        os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"),
        "dotz",
        "plugins",
    )
    roots = []
    if builtin_root:
        roots.append(("builtin", builtin_root))
    roots.append(("user", user_root))

    out = {
        "ui": scan_kind(roots, "ui"),
        "colors": scan_kind(roots, "colors"),
        "widgets": scan_kind(roots, "widgets"),
    }
    print(json.dumps(out, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
