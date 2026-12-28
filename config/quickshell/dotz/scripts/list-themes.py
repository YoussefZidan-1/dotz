#!/usr/bin/env python3
"""Auto-discover dotz color/chrome theme JSON files from built-in and user dirs.

Prints a JSON array ordered cleanly (Mania themes first, then alphabetical):
  [{id, name, kind, desc, source, path, chrome, c, s, b, g, a, y, t}, ...]
User themes in ~/.config/dotz/themes/ override built-in themes with the same id.
"""
import json
import os
import sys


def luminance(hex_col: str) -> float:
    s = str(hex_col or "").strip().lstrip("#")
    if len(s) == 3:
        s = "".join(ch * 2 for ch in s)
    if len(s) != 6:
        return 0.0
    try:
        r = int(s[0:2], 16) / 255.0
        g = int(s[2:4], 16) / 255.0
        b = int(s[4:6], 16) / 255.0
    except ValueError:
        return 0.0
    return r * 0.299 + g * 0.587 + b * 0.114


def load_theme(path: str, tid: str, source: str):
    try:
        with open(path, "r", encoding="utf-8") as f:
            d = json.load(f)
    except Exception:
        return None
    if not isinstance(d, dict):
        return None
    cols = d.get("colors") if isinstance(d.get("colors"), dict) else {}
    canvas = str(cols.get("canvas", "#161D3A"))
    surf = str(cols.get("surfaceDark", cols.get("panelTop", canvas)))
    name_low = str(d.get("name", tid)).lower()
    kind = str(d.get("kind", "")).strip().lower()
    if kind not in ("dark", "light"):
        if "light" in name_low or "latte" in name_low or "day" in name_low:
            kind = "light"
        else:
            kind = "light" if luminance(surf) >= 0.48 else "dark"
    chrome = d.get("chrome") if isinstance(d.get("chrome"), dict) else {}
    return {
        "id": tid,
        "name": str(d.get("name", tid)),
        "kind": kind,
        "desc": str(d.get("description", d.get("desc", f"{source.title()} palette"))),
        "source": source,
        "path": path,
        "chrome": str(chrome.get("style", "mania")),
        "c": canvas,
        "s": str(cols.get("surfaceDark", cols.get("panelTop", "#0B1240"))),
        "b": str(cols.get("blue", "#0028D8")),
        "g": str(cols.get("gold", "#F8E000")),
        "a": str(cols.get("red", "#D81800")),
        "y": str(cols.get("cyan", "#28D8FF")),
        "t": str(cols.get("textOnCanvas", cols.get("text", "#FFFFFF"))),
    }


def main() -> int:
    builtin_dir = sys.argv[1] if len(sys.argv) > 1 else ""
    user_dir = sys.argv[2] if len(sys.argv) > 2 else os.path.join(
        os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"),
        "dotz",
        "themes",
    )

    found = {}
    plugins_root = sys.argv[3] if len(sys.argv) > 3 and sys.argv[3] else (
        os.path.join(os.path.dirname(os.path.dirname(builtin_dir.rstrip("/"))), "plugins") if builtin_dir else ""
    )
    sources = [("builtin", builtin_dir), ("user", user_dir)]
    for source, folder in sources:
        if not folder or not os.path.isdir(folder):
            continue
        for fn in sorted(os.listdir(folder)):
            if not fn.endswith(".json"):
                continue
            tid = fn[:-5]
            entry = load_theme(os.path.join(folder, fn), tid, source)
            if entry:
                found[tid] = entry

    # Also auto-discover color plugins AND UI plugin bundled themes!
    user_plugins_root = os.path.join(os.path.dirname(user_dir.rstrip("/")), "plugins")
    for source, proot in (("plugin", plugins_root), ("user-plugin", user_plugins_root)):
        if not proot or not os.path.isdir(proot):
            continue
        for sub in ("colors", "ui"):
            sdir = os.path.join(proot, sub)
            if not os.path.isdir(sdir):
                continue
            for pid in sorted(os.listdir(sdir)):
                pdir = os.path.join(sdir, pid)
                mpath = os.path.join(pdir, "manifest.json")
                if not os.path.isdir(pdir) or not os.path.isfile(mpath):
                    continue
                try:
                    with open(mpath, "r", encoding="utf-8") as mf:
                        md = json.load(mf)
                except Exception:
                    continue
                trel = str(md.get("theme") or "").strip()
                if not trel:
                    continue
                tabs = os.path.normpath(os.path.join(pdir, trel))
                if not os.path.isfile(tabs):
                    continue
                real = os.path.realpath(tabs)
                if any(os.path.realpath(v["path"]) == real for v in found.values()):
                    continue
                tid = str(md.get("id") or pid)
                entry = load_theme(tabs, tid, source)
                if entry:
                    found[tid] = entry

    priority = {"mania": 0, "mania-enhanced": 1, "mania-night": 2}
    items = sorted(
        found.values(),
        key=lambda x: (priority.get(x["id"], 99), x["name"].lower()),
    )
    print(json.dumps(items, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
