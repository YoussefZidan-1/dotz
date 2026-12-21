#!/usr/bin/env python3
"""Fetch the sharpest icon/preview (og:image / apple-touch-icon / largest icon / favicon)
for a copied URL and save a crisp square PNG (<= 128x128) for circular Spotlight display.
Prints the saved local file path on stdout (or nothing on failure)."""
import hashlib
import html
import io
import os
import re
import sys
import urllib.parse
import urllib.request

try:
    from PIL import Image
    HAS_PIL = True
except Exception:
    HAS_PIL = False

MAX_HTML = 262144          # 256 KB
MAX_IMG = 4 * 1024 * 1024  # 4 MB
TARGET_SIZE = 128          # 3.5x HiDPI for a crisp 36x36 circular badge (~64 KB RGBA max!)
TIMEOUT = 4.5
UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 dotz-spotlight/1.1"


def save_crisp_png(img_data: bytes, out_path: str) -> bool:
    """Save a crisp square PNG: center-crop & LANCZOS-downscale large images to 128x128,
    and keep small icons lossless (no blurry JPEG ringing or ugly upscaling!)."""
    if HAS_PIL:
        try:
            with Image.open(io.BytesIO(img_data)) as im:
                # For multi-size ICO files, pick the largest embedded frame!
                if getattr(im, "format", "") == "ICO" and hasattr(im, "info"):
                    sizes = im.info.get("sizes")
                    if sizes:
                        best = max(sizes, key=lambda s: s[0] * s[1])
                        try:
                            im.size = best
                        except Exception:
                            pass
                if im.mode not in ("RGBA", "RGB"):
                    im = im.convert("RGBA" if "A" in im.mode or im.mode == "P" else "RGB")
                w, h = im.size
                if w <= 0 or h <= 0:
                    return False
                # Center-crop to square when aspect ratio differs noticeably
                side = min(w, h)
                if w != h:
                    left = (w - side) // 2
                    top = (h - side) // 2
                    im = im.crop((left, top, left + side, top + side))
                # Downscale large images cleanly; never smear tiny icons upward
                if side > TARGET_SIZE:
                    im = im.resize((TARGET_SIZE, TARGET_SIZE), Image.Resampling.LANCZOS)
                im.save(out_path, format="PNG", optimize=True)
            return True
        except Exception:
            pass
    try:
        with open(out_path, "wb") as f:
            f.write(img_data)
        return True
    except Exception:
        return False


def safe_url(u: str) -> bool:
    try:
        p = urllib.parse.urlparse(u)
        return p.scheme in ("http", "https") and bool(p.netloc)
    except Exception:
        return False


def download_head_checked(url: str):
    """Fetch URL, allowing up to MAX_IMG for image/* and MAX_HTML for HTML."""
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "*/*"})
    with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
        ctype = (resp.headers.get("Content-Type") or "").lower()
        limit = MAX_IMG if ctype.startswith("image/") else MAX_HTML
        data = resp.read(limit + 1)
        if len(data) > limit:
            return None, ""
        return data, ctype


def download_image(url: str):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "image/*,*/*;q=0.8"})
    with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
        ctype = (resp.headers.get("Content-Type") or "").lower()
        if ctype and "html" in ctype:
            return None
        data = resp.read(MAX_IMG + 1)
        if len(data) > MAX_IMG:
            return None
        return data


def _parse_icon_size(tag: str) -> int:
    m = re.search(r'sizes=["\']([^"\']+)["\']', tag, re.IGNORECASE)
    if not m:
        return 0
    val = m.group(1).lower()
    if "any" in val:
        return 256
    best = 0
    for sm in re.finditer(r"(\d+)\s*x\s*(\d+)", val):
        best = max(best, int(sm.group(1)) * int(sm.group(2)))
    return best


def extract_image_candidates(page_html: str, base_url: str):
    """Return ordered list of candidate image URLs from sharpest to fallback."""
    candidates = []
    seen = set()

    def add(raw: str):
        if not raw:
            return
        resolved = urllib.parse.urljoin(base_url, html.unescape(raw.strip()))
        if safe_url(resolved) and resolved not in seen:
            seen.add(resolved)
            candidates.append(resolved)

    # 1) High-res apple-touch-icon (typically 180x180 square — ideal for circular badges!)
    touch_icons = []
    for m in re.finditer(r'<link\b[^>]+rel=["\'][^"\']*apple-touch-icon[^"\']*["\'][^>]*>', page_html, re.IGNORECASE):
        tag = m.group(0)
        hm = re.search(r'href=["\']([^"\']+)["\']', tag, re.IGNORECASE)
        if hm:
            touch_icons.append((_parse_icon_size(tag), hm.group(1)))
    for _, href in sorted(touch_icons, key=lambda x: x[0], reverse=True):
        add(href)

    # 2) OpenGraph / Twitter image (high-res photo or card artwork)
    meta_patterns = [
        r'<meta[^>]+property=["\']og:image(?::secure_url)?["\'][^>]+content=["\']([^"\']+)["\']',
        r'<meta[^>]+content=["\']([^"\']+)["\'][^>]+property=["\']og:image(?::secure_url)?["\']',
        r'<meta[^>]+name=["\']twitter:image(?::src)?["\'][^>]+content=["\']([^"\']+)["\']',
        r'<meta[^>]+content=["\']([^"\']+)["\'][^>]+name=["\']twitter:image(?::src)?["\']',
    ]
    for pat in meta_patterns:
        for m in re.finditer(pat, page_html, re.IGNORECASE):
            add(m.group(1))

    # 3) Largest declared <link rel="icon"> (skip SVG since Pillow doesn't rasterize SVG)
    icons = []
    for m in re.finditer(r'<link\b[^>]+rel=["\'](?:shortcut\s+)?icon["\'][^>]*>', page_html, re.IGNORECASE):
        tag = m.group(0)
        hm = re.search(r'href=["\']([^"\']+)["\']', tag, re.IGNORECASE)
        if hm:
            href = hm.group(1)
            if not href.lower().split("?")[0].endswith(".svg"):
                icons.append((_parse_icon_size(tag), href))
    for _, href in sorted(icons, key=lambda x: x[0], reverse=True):
        add(href)

    # 4) Fallback to /favicon.ico
    parsed = urllib.parse.urlparse(base_url)
    add(f"{parsed.scheme}://{parsed.netloc}/favicon.ico")

    # 5) High-res favicon API fallbacks (handles anti-bot/JS-only sites like Reddit!)
    host = parsed.netloc
    if host:
        add(f"https://www.google.com/s2/favicons?sz=128&domain={urllib.parse.quote(host)}")
        add(f"https://icons.duckduckgo.com/ip3/{urllib.parse.quote(host)}.ico")
    return candidates


def image_area(img_data: bytes) -> int:
    if not HAS_PIL:
        return len(img_data)
    try:
        with Image.open(io.BytesIO(img_data)) as im:
            w, h = im.size
            return w * h
    except Exception:
        return 0


def main():
    if len(sys.argv) < 2:
        return
    url = sys.argv[1].strip()
    if not safe_url(url):
        return

    cache_dir = os.path.join(
        os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"),
        "dotz",
        "link-previews",
    )
    os.makedirs(cache_dir, exist_ok=True)
    digest = hashlib.sha256(url.encode("utf-8")).hexdigest()[:24]
    out_path = os.path.join(cache_dir, digest + "-v2.png")
    if os.path.isfile(out_path) and os.path.getsize(out_path) > 0:
        print(out_path)
        return

    try:
        data, ctype = download_head_checked(url)
        if not data:
            return

        if ctype.startswith("image/"):
            if save_crisp_png(data, out_path):
                print(out_path)
            return

        page_html = data.decode("utf-8", errors="ignore")
        candidates = extract_image_candidates(page_html, url)[:7]

        best_data = None
        best_area = 0
        for cand in candidates:
            try:
                img_data = download_image(cand)
                if not img_data:
                    continue
                area = image_area(img_data)
                if area > best_area:
                    best_area = area
                    best_data = img_data
                # Stop immediately once we have a sharp >= 96x96 icon/image
                if area >= 96 * 96:
                    break
            except Exception:
                continue

        if best_data and save_crisp_png(best_data, out_path):
            print(out_path)
    except Exception:
        pass


if __name__ == "__main__":
    main()
