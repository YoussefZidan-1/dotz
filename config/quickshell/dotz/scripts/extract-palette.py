#!/usr/bin/env python3
"""Smart computer-vision wallpaper analyzer for dotz Depth Studio.

Zero hardcoded coordinates — dynamically inspects BOTH the wallpaper's visual
clutter/luminance map AND the foreground cutout alpha channel (when available)
to recommend:
  - 6 crisp dominant/accent colors extracted straight from the wallpaper
  - Up to 4 distinct optimal non-overlapping clock spots (`spots[]`)
  - 4 wallpaper-tailored one-click widget presets (`suggestions[]`)
  - A concise human-readable `analysis` string explaining what it detected

Fast (< 0.1s), pure Pillow/NumPy (zero ML overhead). Prints JSON on stdout.
"""
import colorsys
import json
import os
import sys

try:
    import numpy as np
    HAS_NP = True
except Exception:
    HAS_NP = False

try:
    from PIL import Image
except Exception:
    print(json.dumps({
        "palette": [],
        "bestSpot": {"x": 0.5, "y": 0.22, "scale": 1.0, "overlap": 0.0, "skyLum": 0.5, "label": "CENTER"},
        "spots": [],
        "suggestions": [],
        "analysis": "Pillow unavailable — using defaults"
    }))
    sys.exit(0)


def hex_rgb(r, g, b):
    return f"#{int(r):02X}{int(g):02X}{int(b):02X}"


def color_dist(c1, c2):
    return ((c1[0] - c2[0]) ** 2 + (c1[1] - c2[1]) ** 2 + (c1[2] - c2[2]) ** 2) ** 0.5


def luminance_rgb(rgb):
    return (0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]) / 255.0


def extract_palette(bg_path: str):
    with Image.open(bg_path) as im:
        im = im.convert("RGB")
        small = im.copy()
        small.thumbnail((160, 160), Image.Resampling.BILINEAR)
        q = small.quantize(colors=16, method=Image.Quantize.MEDIANCUT)
        pal = q.getpalette() or []
        counts = sorted(q.getcolors() or [], key=lambda x: x[0], reverse=True)

        # Build 96x54 luminance & clutter (edge energy) grids for smart placement!
        grid = np.array(im.resize((96, 54), Image.Resampling.BILINEAR), dtype=np.float32) if HAS_NP else None

    raw = []
    for cnt, idx in counts:
        if idx * 3 + 2 >= len(pal):
            continue
        r, g, b = pal[idx * 3], pal[idx * 3 + 1], pal[idx * 3 + 2]
        _, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
        score = cnt * (1.0 + s * 1.45) * (0.45 if v < 0.14 else 1.0)
        raw.append((score, (r, g, b)))

    raw.sort(key=lambda x: x[0], reverse=True)
    picked = []
    for _, rgb in raw:
        if all(color_dist(rgb, p) >= 48 for p in picked):
            picked.append(rgb)
        if len(picked) >= 6:
            break
    for fb in ((255, 255, 255), (248, 224, 0), (40, 216, 255), (216, 24, 0)):
        if len(picked) >= 6:
            break
        if all(color_dist(fb, p) >= 40 for p in picked):
            picked.append(fb)

    lum_map = None
    energy_map = None
    if grid is not None:
        lum_map = (0.299 * grid[:, :, 0] + 0.587 * grid[:, :, 1] + 0.114 * grid[:, :, 2]) / 255.0
        gx = np.abs(np.diff(grid, axis=1, prepend=grid[:, :1, :])).mean(axis=2) / 255.0
        gy = np.abs(np.diff(grid, axis=0, prepend=grid[:1, :, :])).mean(axis=2) / 255.0
        energy_map = np.clip(gx + gy, 0.0, 1.0)
    return picked[:6], lum_map, energy_map


def spot_label(x, y):
    horiz = "LEFT" if x < 0.36 else ("RIGHT" if x > 0.64 else "CENTER")
    vert = "TOP" if y < 0.28 else ("MID" if y < 0.60 else "LOW")
    return f"{vert} {horiz}" if horiz != "CENTER" else vert


def analyze_spots(fg_path: str, lum_map, energy_map):
    """Score candidate rectangles across the entire frame to find up to 4 distinct
    optimal spots (open background behind digits, calm texture, tasteful overlap!)."""
    if not HAS_NP or lum_map is None or energy_map is None:
        fallback = {"x": 0.50, "y": 0.22, "scale": 1.0, "overlap": 0.0, "skyLum": 0.5, "label": "TOP"}
        return [fallback], "Standard layout (NumPy unavailable)"

    h, w = lum_map.shape  # 54 x 96
    has_fg = False
    fg = np.zeros((h, w), dtype=np.float32)
    subj_cx = 0.5
    if fg_path and os.path.isfile(fg_path):
        try:
            with Image.open(fg_path) as im:
                a = np.array(im.convert("RGBA").resize((w, h), Image.Resampling.BILINEAR))[:, :, 3]
            fg = (a > 110).astype(np.float32)
            total_fg = float(fg.sum())
            if 0.04 * (h * w) <= total_fg <= 0.88 * (h * w):
                has_fg = True
                xs = np.where(fg.sum(axis=0) > 0)[0]
                if len(xs) > 0:
                    # Center of mass of the subject (drives smart positioning description!)
                    col_w = fg.sum(axis=0)
                    subj_cx = float((np.arange(w) * col_w).sum() / max(1.0, total_fg)) / w
        except Exception:
            has_fg = False

    bw, bh = 32, 12
    scored = []
    # Scan upper & mid-side space (leave very bottom clear for Edit Dock / taskbar habits)
    for cy in range(9, 34, 2):
        y0, y1 = max(0, cy - bh // 2), min(h, cy + bh // 2)
        y_mid = y0 + int((y1 - y0) * 0.66)
        for cx in range(18, 79, 3):
            x0, x1 = max(0, cx - bw // 2), min(w, cx + bw // 2)
            if y1 <= y0 or x1 <= x0:
                continue
            local_energy = float(energy_map[y0:y1, x0:x1].mean())
            local_lum = float(lum_map[y0:y_mid, x0:x1].mean())
            # Prefer calmer, less cluttered wallpaper regions so text pops effortlessly
            calm_score = (1.0 - min(1.0, local_energy * 6.0)) * 1.4
            top_pref = 1.0 - (cy / float(h)) * 0.9

            if has_fg:
                upper = float(fg[y0:y_mid, x0:x1].mean())
                lower = float(fg[y_mid:y1, x0:x1].mean())
                total = float(fg[y0:y1, x0:x1].mean())
                if upper > 0.38:
                    continue
                readability = (1.0 - upper) * 2.5
                # Sweet spot: subject silhouette gently kisses lower 12%..38% of clock!
                overlap_bonus = 1.2 - abs(lower - 0.25) * 2.2
                # Slight balance bias away from center of heavy subject if very tall
                balance = 0.35 * (1.0 - abs(cx / w - 0.5))
                sc = readability + overlap_bonus + calm_score + top_pref * 0.6 + balance
                scale = 1.12 if (upper < 0.05 and local_energy < 0.04) else (0.98 if upper < 0.16 else 0.90)
            else:
                # No cutout yet -> choose the calmest, cleanest open region on the wallpaper!
                total = 0.0
                center_b = 0.45 * (1.0 - abs(cx / w - 0.5))
                sc = calm_score * 2.0 + top_pref * 0.8 + center_b
                scale = 1.04 if local_energy < 0.05 else 0.94

            fx = round(cx / float(w), 3)
            fy = round(cy / float(h), 3)
            scored.append((sc, {
                "x": fx,
                "y": fy,
                "scale": round(scale, 2),
                "overlap": round(total, 2),
                "skyLum": round(local_lum, 3),
                "label": spot_label(fx, fy),
            }))

    scored.sort(key=lambda t: t[0], reverse=True)
    # Pick up to 4 spatially DISTINCT spots (at least ~0.26 apart!)
    picked = []
    for _, sp in scored:
        if all(((sp["x"] - p["x"]) ** 2 + (sp["y"] - p["y"]) ** 2) ** 0.5 >= 0.26 for p in picked):
            picked.append(sp)
        if len(picked) >= 4:
            break

    if not picked:
        picked = [{"x": 0.50, "y": 0.22, "scale": 1.0, "overlap": 0.0, "skyLum": 0.5, "label": "TOP"}]

    best = picked[0]
    side_desc = "left-weighted" if subj_cx < 0.42 else ("right-weighted" if subj_cx > 0.58 else "centered")
    tone_desc = "dark" if best["skyLum"] < 0.36 else ("bright" if best["skyLum"] > 0.68 else "balanced")
    if has_fg:
        analysis = f"Subject {side_desc} • Best: {best['label']} ({int(best['overlap']*100)}% depth) • {tone_desc} sky"
    else:
        analysis = f"Calmest area: {best['label']} • {tone_desc} backdrop (no cutout)"
    return picked, analysis


def pick_contrast_accent(picked_rgb, target_lum, skip_hex=""):
    best = None
    best_sc = -1.0
    for rgb in picked_rgb:
        hx = hex_rgb(*rgb)
        if skip_hex and hx.upper() == skip_hex.upper():
            continue
        lum = luminance_rgb(rgb)
        _, s, _ = colorsys.rgb_to_hsv(rgb[0] / 255.0, rgb[1] / 255.0, rgb[2] / 255.0)
        contrast = abs(lum - target_lum)
        sc = contrast * 2.1 + s * 1.0
        if sc > best_sc:
            best_sc = sc
            best = rgb
    return hex_rgb(*best) if best else ("#FFFFFF" if target_lum < 0.62 else "#0028D8")


def main():
    if len(sys.argv) < 2:
        print(json.dumps({
            "palette": [],
            "bestSpot": {"x": 0.5, "y": 0.22, "scale": 1.0, "overlap": 0.0, "skyLum": 0.5, "label": "TOP"},
            "spots": [],
            "suggestions": [],
            "analysis": ""
        }))
        return
    bg_path = sys.argv[1].strip()
    fg_path = sys.argv[2].strip() if len(sys.argv) >= 3 else ""
    try:
        picked, lum_map, energy_map = extract_palette(bg_path)
    except Exception:
        picked, lum_map, energy_map = [(255, 255, 255), (248, 224, 0), (40, 216, 255)], None, None

    spots, analysis = analyze_spots(fg_path, lum_map, energy_map)
    best = spots[0]
    alt_spot = spots[1] if len(spots) > 1 else best
    sky_lum = best["skyLum"]
    pal_hex = [hex_rgb(*c) for c in picked]

    accent1 = pick_contrast_accent(picked, sky_lum)
    accent2 = pick_contrast_accent(picked, sky_lum, skip_hex=accent1)
    hi_text = "#FFFFFF" if sky_lum < 0.66 else "#0B1240"
    hi_outline = "#000000" if sky_lum < 0.80 else "#FFFFFF"
    card_bg = "#0B1240" if sky_lum >= 0.42 else "#000000"

    suggestions = [
        {
            "id": "auto_best",
            "name": "AUTO BEST",
            "desc": best["label"] + " • 3D",
            "x": best["x"], "y": best["y"], "scale": best["scale"],
            "color": hi_text, "autoShade": True,
            "outlineColor": hi_outline, "outlineWidth": 3.2,
            "shadeSteps": 3, "shadeX": 2, "shadeY": 4,
            "shadowEnabled": True, "shadowColor": "#000000",
            "shadowBlur": 10, "shadowOffsetX": 3, "shadowOffsetY": 6,
            "bgEnabled": False, "rotation": 0, "letterSpacing": 4,
            "morphDigits": True,
        },
        {
            "id": "accent_pop",
            "name": "ACCENT POP",
            "desc": "Wallpaper tint",
            "x": best["x"], "y": min(0.55, best["y"] + 0.03),
            "scale": round(min(1.5, best["scale"] + 0.12), 2),
            "color": accent1, "autoShade": True,
            "outlineColor": "#000000", "outlineWidth": 3.8,
            "shadeSteps": 4, "shadeX": 3, "shadeY": 5,
            "shadowEnabled": True, "shadowColor": accent2,
            "shadowBlur": 14, "shadowOffsetX": 0, "shadowOffsetY": 4,
            "bgEnabled": False, "rotation": -2, "letterSpacing": 5,
            "morphDigits": True,
        },
        {
            "id": "frost_card",
            "name": "FROST CARD",
            "desc": alt_spot["label"] + " • Card",
            "x": alt_spot["x"], "y": alt_spot["y"], "scale": 0.90,
            "color": "#FFFFFF", "autoShade": True,
            "outlineColor": "#000000", "outlineWidth": 2.0,
            "shadeSteps": 2, "shadeX": 1, "shadeY": 2,
            "shadowEnabled": True, "shadowColor": "#000000",
            "shadowBlur": 8, "shadowOffsetX": 2, "shadowOffsetY": 3,
            "bgEnabled": True, "bgColor": card_bg, "bgOpacity": 0.64,
            "bgRadius": 8, "bgBlur": 10, "bgPadding": 20, "bgSlant": 12,
            "rotation": 0, "letterSpacing": 4, "morphDigits": True,
        },
        {
            "id": "clean_min",
            "name": "CLEAN SKY",
            "desc": "Minimal crisp",
            "x": best["x"], "y": best["y"], "scale": round(max(0.85, best["scale"] - 0.06), 2),
            "color": hi_text, "autoShade": False,
            "outlineColor": hi_outline, "outlineWidth": 2.2,
            "shadowEnabled": True, "shadowColor": "#000000",
            "shadowBlur": 12, "shadowOffsetX": 0, "shadowOffsetY": 4,
            "bgEnabled": False, "rotation": 0, "letterSpacing": 6,
            "morphDigits": True,
        },
    ]

    print(json.dumps({
        "palette": pal_hex,
        "bestSpot": best,
        "spots": spots,
        "skyLuminance": round(sky_lum, 3),
        "suggestions": suggestions,
        "analysis": analysis,
    }))


if __name__ == "__main__":
    main()
