#!/usr/bin/env python3
"""Fetch crisp website FAVICON icons + separate rich link metadata (title + og:image).

Design principles (fixes cropped/blurry banner icons!):
  1. Strict separation between FAVICON (square icon for circular/square row badges)
     and PREVIEW (wide og:image/twitter:image card for hover/side preview panes).
     Wide social banners (1200x630) are NEVER used as website icons!
  2. Full SVG icon support via `rsvg-convert` (with XXE/SSRF/size guards).
  3. Web App Manifest (`<link rel="manifest">`) icon discovery (192x192 / 512x512).
  4. Domain-level icon caching: copying 20 links from github.com fetches the icon once.
  5. Dark-transparent icon detection so UI badges can place dark logos on a crisp light backing.
  6. Smart public-suffix-aware apex domain fallback (`.co.uk`, `.com.eg`, `.github.io`, etc.).
  7. SSRF-guarded redirects, DNS public-IP validation, atomic 0600 writes, bounded cache.

Usage:
  fetch-link-preview.py <url>            # legacy: prints icon PNG path (or empty)
  fetch-link-preview.py --json <url>     # full JSON: {ok, icon, preview, title, site, darkIcon, hasAlpha}
"""
import hashlib
import html
import io
import ipaddress
import json
import os
import re
import shutil
import socket
import ssl
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

try:
    from PIL import Image
    HAS_PIL = True
except Exception:
    HAS_PIL = False

RSVG_BIN = shutil.which("rsvg-convert")

MAX_HTML = 512 * 1024       # 512 KB
MAX_MANIFEST = 128 * 1024   # 128 KB
MAX_SVG = 256 * 1024        # 256 KB
MAX_IMG = 5 * 1024 * 1024   # 5 MB
ICON_TARGET = 128
PREVIEW_MAX_W = 520
PREVIEW_MAX_H = 300
TIMEOUT = 4.0
NEG_CACHE_TTL = 6 * 3600    # 6 hours

CACHE_MAX_FILES = 500
CACHE_MAX_BYTES = 60 * 1024 * 1024
CACHE_MAX_AGE_SEC = 30 * 24 * 3600

UA = "Mozilla/5.0 (X11; Linux x86_64; rv:132.0) Gecko/20100101 Firefox/132.0"
SSL_CTX = ssl.create_default_context()

SENSITIVE_QUERY_RE = re.compile(
    r"(?:^|&)(?:token|access_token|auth|api_key|apikey|key|secret|password|passwd|session|sid|sig|signature|code|jwt|bearer|reset|verify|nonce)=",
    re.IGNORECASE,
)

# Common two-level public suffixes so apex fallback doesn't collapse e.g. example.co.uk -> co.uk
MULTI_TLDS = {
    "co.uk", "org.uk", "ac.uk", "gov.uk", "me.uk", "net.uk",
    "com.au", "net.au", "org.au", "edu.au", "gov.au",
    "co.jp", "ne.jp", "or.jp", "ac.jp", "go.jp",
    "co.nz", "net.nz", "org.nz",
    "com.br", "org.br", "net.br", "gov.br",
    "com.eg", "org.eg", "edu.eg", "gov.eg", "net.eg",
    "co.in", "net.in", "org.in", "ac.in", "gov.in",
    "com.mx", "org.mx", "co.za", "org.za", "co.kr", "or.kr",
    "com.cn", "net.cn", "org.cn", "com.tw", "com.hk",
    "co.id", "com.tr", "com.sa", "com.ae", "com.sg", "com.ar",
    "com.pl", "com.ua", "co.il", "org.il", "com.pk", "com.my",
}

# Multi-tenant hosting suffixes where subdomain owns its own brand/favicon
SHARED_HOST_SUFFIXES = {
    "github.io", "gitlab.io", "vercel.app", "netlify.app", "pages.dev",
    "blogspot.com", "wordpress.com", "medium.com", "notion.site",
    "web.app", "firebaseapp.com", "onrender.com", "railway.app",
    "fly.dev", "substack.com", "itch.io", "glitch.me", "replit.app",
    "readthedocs.io", "surge.sh", "deno.dev", "workers.dev", "hf.space",
}

# Known Google S2 generic globe fallback MD5 prefixes (16x16 blue/grey globe)
# Also rejected dynamically when Google S2 returns a 16x16 icon without matching higher sizes.
GOOGLE_DEFAULT_SIZE = 16


def normalize_url(raw: str) -> str:
    u = str(raw or "").strip().rstrip(").,;\"'")
    if u.lower().startswith("www."):
        u = "https://" + u
    return u


def is_public_ip(ip_str: str) -> bool:
    try:
        ip = ipaddress.ip_address(ip_str)
    except ValueError:
        return False
    return ip.is_global and not (
        ip.is_private
        or ip.is_loopback
        or ip.is_link_local
        or ip.is_multicast
        or ip.is_reserved
        or ip.is_unspecified
    )


def safe_url(u: str) -> bool:
    try:
        p = urllib.parse.urlparse(u)
        if p.scheme not in ("http", "https") or not p.netloc:
            return False
        host = (p.hostname or "").strip().lower()
        if not host or host in ("localhost",) or host.endswith((".local", ".internal", ".lan")):
            return False
        try:
            ipaddress.ip_address(host)
            return is_public_ip(host)
        except ValueError:
            pass
        infos = socket.getaddrinfo(
            host,
            p.port or (443 if p.scheme == "https" else 80),
            type=socket.SOCK_STREAM,
        )
        if not infos:
            return False
        return all(is_public_ip(info[4][0]) for info in infos)
    except Exception:
        return False


def has_sensitive_query(u: str) -> bool:
    try:
        q = urllib.parse.urlparse(u).query
        return bool(q and SENSITIVE_QUERY_RE.search(q))
    except Exception:
        return False


def apex_domain(host: str) -> str:
    h = host.lower().strip(".")
    parts = h.split(".")
    if len(parts) <= 2:
        return h
    last2 = ".".join(parts[-2:])
    if last2 in SHARED_HOST_SUFFIXES:
        return h
    if last2 in MULTI_TLDS:
        return ".".join(parts[-3:]) if len(parts) >= 3 else h
    return last2


class _SafeRedirectHandler(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if not safe_url(newurl):
            raise urllib.error.URLError("blocked non-public redirect target")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


_OPENER = urllib.request.build_opener(
    urllib.request.HTTPSHandler(context=SSL_CTX),
    _SafeRedirectHandler(),
)


def atomic_write_bytes(path: str, data: bytes) -> bool:
    parent = os.path.dirname(path) or "."
    fd = -1
    tmp_path = ""
    try:
        fd, tmp_path = tempfile.mkstemp(prefix=".dotz-lp-", dir=parent)
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "wb") as f:
            fd = -1
            f.write(data)
        os.replace(tmp_path, path)
        return True
    except Exception:
        if fd >= 0:
            try:
                os.close(fd)
            except OSError:
                pass
        if tmp_path and os.path.exists(tmp_path):
            try:
                os.remove(tmp_path)
            except OSError:
                pass
        return False


def atomic_write_json(path: str, obj: dict) -> bool:
    return atomic_write_bytes(path, json.dumps(obj, ensure_ascii=False).encode("utf-8"))


def prune_cache(cache_dir: str) -> None:
    try:
        now = time.time()
        entries = []
        total = 0
        for name in os.listdir(cache_dir):
            p = os.path.join(cache_dir, name)
            if not os.path.isfile(p):
                continue
            try:
                st = os.stat(p)
            except OSError:
                continue
            # Clean legacy v1/v2/v3 preview files gently when expired, or keep bounded
            if now - st.st_mtime > CACHE_MAX_AGE_SEC:
                try:
                    os.remove(p)
                    continue
                except OSError:
                    pass
            entries.append((st.st_mtime, st.st_size, p))
            total += st.st_size
        entries.sort()
        while entries and (len(entries) > CACHE_MAX_FILES or total > CACHE_MAX_BYTES):
            _, sz, p = entries.pop(0)
            try:
                os.remove(p)
                total -= sz
            except OSError:
                pass
    except Exception:
        pass


def fetch_bytes(url: str, max_bytes: int, accept: str, timeout: float = TIMEOUT):
    if not safe_url(url):
        return None, "", ""
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": UA,
            "Accept": accept,
            "Accept-Language": "en-US,en;q=0.8",
        },
    )
    with _OPENER.open(req, timeout=timeout) as resp:
        ctype = (resp.headers.get("Content-Type") or "").lower()
        final_url = resp.geturl() or url
        data = resp.read(max_bytes + 1)
        if len(data) > max_bytes:
            return None, ctype, final_url
        return data, ctype, final_url


def is_safe_svg(data: bytes) -> bool:
    if not data or len(data) > MAX_SVG or len(data) < 20:
        return False
    try:
        text = data.decode("utf-8", errors="strict")
    except UnicodeDecodeError:
        return False
    stripped = text.lstrip("\ufeff \t\r\n").lower()
    if not (stripped.startswith("<svg") or ("<?xml" in stripped[:80] and "<svg" in stripped[:1024])):
        return False
    # Block external entity expansion & external resource fetching in librsvg
    low = text.lower()
    if "<!entity" in low or "<!doctype" in low and "system" in low:
        return False
    if re.search(r'(?:xlink:)?href\s*=\s*["\']\s*(?:https?:|file:|ftp:|//)', low):
        return False
    if re.search(r'url\(\s*["\']?\s*(?:https?:|file:|ftp:|//)', low):
        return False
    return True


def rasterize_svg(data: bytes, target_size: int = ICON_TARGET):
    if not RSVG_BIN or not is_safe_svg(data):
        return None
    try:
        res = subprocess.run(
            [RSVG_BIN, "-w", str(target_size), "-h", str(target_size), "-a", "-f", "png"],
            input=data,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            timeout=3.0,
            check=False,
        )
        if res.returncode == 0 and len(res.stdout) > 32:
            return res.stdout
    except Exception:
        pass
    return None


def analyze_icon(im):
    """Return (has_alpha, dark_icon) for transparent-icon UI contrast handling."""
    rgba = im.convert("RGBA")
    # Downsample to speed up pixel stats
    small = rgba.resize((32, 32), Image.Resampling.BILINEAR)
    px = list(small.getdata())
    total = len(px)
    transparent = 0
    lum_sum = 0.0
    opaque = 0
    for r, g, b, a in px:
        if a < 200:
            transparent += 1
        if a >= 64:
            lum = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0
            lum_sum += lum
            opaque += 1
    has_alpha = transparent > int(total * 0.06)
    avg_lum = (lum_sum / opaque) if opaque > 0 else 0.5
    # Dark transparent logo (e.g. GitHub, Vercel, Apple, X, Notion) needs light backing on dark UI!
    dark_icon = has_alpha and avg_lum < 0.30
    return has_alpha, dark_icon


def decode_square_icon(img_data: bytes, ctype: str = "", url: str = ""):
    """Decode bytes into a crisp square RGBA PIL image, or None if not a valid icon (e.g. banner)."""
    if not img_data or len(img_data) < 32:
        return None

    low_ct = (ctype or "").lower()
    low_url = (url or "").lower().split("?")[0]
    head = img_data[:64].lstrip().lower()

    if "html" in low_ct or "json" in low_ct or head.startswith((b"<!doc", b"<html", b"{")):
        return None

    if "svg" in low_ct or low_url.endswith(".svg") or head.startswith((b"<svg", b"<?xml")):
        png_bytes = rasterize_svg(img_data, ICON_TARGET)
        if not png_bytes:
            return None
        img_data = png_bytes

    if not HAS_PIL:
        return None

    try:
        with Image.open(io.BytesIO(img_data)) as raw_im:
            # Pick the largest frame inside multi-size .ico files
            if getattr(raw_im, "format", "") == "ICO" and hasattr(raw_im, "info"):
                sizes = raw_im.info.get("sizes")
                if sizes:
                    best = max(sizes, key=lambda s: s[0] * s[1])
                    try:
                        raw_im.size = best
                    except Exception:
                        pass
            im = raw_im.convert("RGBA")
            w, h = im.size
            if w <= 0 or h <= 0:
                return None
            # Reject wide banners / tiny 1x1 tracking pixels!
            ratio = w / float(h)
            if ratio < 0.62 or ratio > 1.62:
                return None
            if max(w, h) < 12:
                return None
            return im.copy()
    except Exception:
        return None


def save_icon_png(im, out_path: str):
    """Fit icon cleanly onto a square canvas preserving transparency (never chops logo edges!)."""
    w, h = im.size
    side = max(w, h)
    if w != h:
        canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        canvas.paste(im, ((side - w) // 2, (side - h) // 2), im)
        im = canvas
    if side > ICON_TARGET:
        im = im.resize((ICON_TARGET, ICON_TARGET), Image.Resampling.LANCZOS)
    elif side < 48 and side > 0:
        # Keep crisp without mushy over-upscaling: nearest/bicubic up to <= 64 only if tiny
        pass

    has_alpha, dark_icon = analyze_icon(im)
    buf = io.BytesIO()
    im.save(buf, format="PNG", optimize=True)
    if not atomic_write_bytes(out_path, buf.getvalue()):
        return False, False, False
    return True, has_alpha, dark_icon


def save_preview_image(img_data: bytes, out_path: str) -> bool:
    """Save rich og:image / twitter:image preserving FULL aspect ratio (no square crop!)."""
    if not HAS_PIL or not img_data or len(img_data) < 256:
        return False
    try:
        with Image.open(io.BytesIO(img_data)) as raw_im:
            w, h = raw_im.size
            if w < 120 or h < 80:
                return False
            im = raw_im.convert("RGB")
            im.thumbnail((PREVIEW_MAX_W, PREVIEW_MAX_H), Image.Resampling.LANCZOS)
            buf = io.BytesIO()
            im.save(buf, format="JPEG", quality=84, optimize=True)
            return atomic_write_bytes(out_path, buf.getvalue())
    except Exception:
        return False


def _parse_icon_size(tag: str) -> int:
    m = re.search(r'sizes=["\']([^"\']+)["\']', tag, re.IGNORECASE)
    if not m:
        return 0
    val = m.group(1).lower()
    if "any" in val:
        return 512 * 512
    best = 0
    for sm in re.finditer(r"(\d+)\s*x\s*(\d+)", val):
        best = max(best, int(sm.group(1)) * int(sm.group(2)))
    return best


def _extract_attr(tag: str, name: str) -> str:
    m = re.search(rf'\b{name}\s*=\s*["\']([^"\']+)["\']', tag, re.IGNORECASE)
    if m:
        return html.unescape(m.group(1).strip())
    m = re.search(rf'\b{name}\s*=\s*([^\s>]+)', tag, re.IGNORECASE)
    return html.unescape(m.group(1).strip()) if m else ""


def extract_html_info(page_html: str, base_url: str):
    """Return {title, site, icon_candidates, manifest_url, og_images}."""
    title = ""
    site = ""
    og_images = []
    manifest_url = ""
    ranked_icons = []  # (priority_bucket, size_score, resolved_url, is_svg)
    seen = set()

    # Title (prefer og:title when reasonable, else <title>)
    for pat in (
        r'<meta[^>]+property=["\']og:title["\'][^>]+content=["\']([^"\']+)["\']',
        r'<meta[^>]+content=["\']([^"\']+)["\'][^>]+property=["\']og:title["\']',
        r'<title[^>]*>([^<]+)</title>',
    ):
        m = re.search(pat, page_html, re.IGNORECASE | re.DOTALL)
        if m:
            cand = re.sub(r"\s+", " ", html.unescape(m.group(1))).strip()
            if cand and len(cand) >= 2:
                title = cand[:140]
                break

    for pat in (
        r'<meta[^>]+property=["\']og:site_name["\'][^>]+content=["\']([^"\']+)["\']',
        r'<meta[^>]+content=["\']([^"\']+)["\'][^>]+property=["\']og:site_name["\']',
    ):
        m = re.search(pat, page_html, re.IGNORECASE)
        if m:
            site = re.sub(r"\s+", " ", html.unescape(m.group(1))).strip()[:60]
            break

    def resolve(raw_href: str) -> str:
        if not raw_href or raw_href.lower().startswith("data:"):
            return ""
        return urllib.parse.urljoin(base_url, raw_href)

    # Scan <link> tags in one clean pass
    for m in re.finditer(r'<link\b[^>]*>', page_html, re.IGNORECASE):
        tag = m.group(0)
        rel = _extract_attr(tag, "rel").lower()
        href = _extract_attr(tag, "href")
        if not rel or not href:
            continue
        rels = set(rel.split())
        resolved = resolve(href)
        if not resolved:
            continue

        if "manifest" in rels and not manifest_url:
            manifest_url = resolved
            continue

        is_svg = (
            _extract_attr(tag, "type").lower() == "image/svg+xml"
            or resolved.lower().split("?")[0].endswith(".svg")
        )
        size_score = _parse_icon_size(tag)
        if "apple-touch-icon" in rels or "apple-touch-icon-precomposed" in rels:
            if resolved not in seen:
                seen.add(resolved)
                ranked_icons.append((100, size_score or (180 * 180), resolved, is_svg))
        elif "fluid-icon" in rels:
            if resolved not in seen:
                seen.add(resolved)
                ranked_icons.append((95, size_score or (128 * 128), resolved, is_svg))
        elif "icon" in rels:
            if resolved not in seen:
                seen.add(resolved)
                # Prefer SVG icons (when rsvg-convert exists) and large PNG icons
                bucket = 92 if (is_svg and RSVG_BIN) else (85 if size_score >= 64 * 64 else 70)
                if is_svg and not RSVG_BIN:
                    continue
                ranked_icons.append((bucket, size_score, resolved, is_svg))

    # Social preview cards (STRICTLY separate from favicons!)
    seen_og = set()
    for pat in (
        r'<meta[^>]+property=["\']og:image(?::secure_url)?["\'][^>]+content=["\']([^"\']+)["\']',
        r'<meta[^>]+content=["\']([^"\']+)["\'][^>]+property=["\']og:image(?::secure_url)?["\']',
        r'<meta[^>]+name=["\']twitter:image(?::src)?["\'][^>]+content=["\']([^"\']+)["\']',
        r'<meta[^>]+content=["\']([^"\']+)["\'][^>]+name=["\']twitter:image(?::src)?["\']',
    ):
        for m in re.finditer(pat, page_html, re.IGNORECASE):
            resolved = resolve(html.unescape(m.group(1).strip()))
            if resolved and resolved not in seen_og:
                seen_og.add(resolved)
                og_images.append(resolved)

    ranked_icons.sort(key=lambda x: (x[0], x[1]), reverse=True)
    return {
        "title": title,
        "site": site,
        "icons": [x[2] for x in ranked_icons],
        "manifest": manifest_url,
        "og_images": og_images,
    }


def extract_manifest_icons(manifest_url: str):
    """Fetch Web App Manifest and extract ranked square icon URLs."""
    try:
        data, _, final_url = fetch_bytes(manifest_url, MAX_MANIFEST, "application/manifest+json,application/json,*/*;q=0.5", timeout=2.5)
        if not data:
            return []
        doc = json.loads(data.decode("utf-8", errors="ignore"))
        icons = doc.get("icons")
        if not isinstance(icons, list):
            return []
        ranked = []
        for ic in icons:
            if not isinstance(ic, dict):
                continue
            src = str(ic.get("src") or "").strip()
            if not src or src.lower().startswith("data:"):
                continue
            purpose = str(ic.get("purpose") or "").lower()
            # Avoid monochrome-only icons
            if purpose == "monochrome":
                continue
            itype = str(ic.get("type") or "").lower()
            is_svg = itype == "image/svg+xml" or src.lower().split("?")[0].endswith(".svg")
            if is_svg and not RSVG_BIN:
                continue
            sizes_str = str(ic.get("sizes") or "")
            area = 0
            if "any" in sizes_str.lower():
                area = 512 * 512
            else:
                for sm in re.finditer(r"(\d+)\s*x\s*(\d+)", sizes_str.lower()):
                    area = max(area, int(sm.group(1)) * int(sm.group(2)))
            resolved = urllib.parse.urljoin(final_url, src)
            bonus = 1 if ("any" in purpose or not purpose) else 0
            ranked.append((bonus, area, resolved))
        ranked.sort(reverse=True)
        return [x[2] for x in ranked[:5]]
    except Exception:
        return []


def domain_fallback_urls(base_url: str):
    parsed = urllib.parse.urlparse(base_url)
    host = (parsed.hostname or "").strip().lower()
    if not host:
        return []
    hosts = [host]
    apex = apex_domain(host)
    if apex and apex != host:
        hosts.append(apex)

    out = []
    seen = set()

    def add(u: str):
        if u and u not in seen:
            seen.add(u)
            out.append(u)

    for h in hosts:
        add(f"https://{h}/apple-touch-icon.png")
        add(f"https://{h}/apple-touch-icon-precomposed.png")
    for h in hosts:
        q = urllib.parse.quote(h)
        # Try DuckDuckGo & Icon Horse & Google S2 (higher resolution first)
        add(f"https://www.google.com/s2/favicons?sz=128&domain={q}")
        add(f"https://icons.duckduckgo.com/ip3/{q}.ico")
        add(f"https://icon.horse/icon/{q}")
    for h in hosts:
        if RSVG_BIN:
            add(f"https://{h}/favicon.svg")
        add(f"https://{h}/favicon.png")
        add(f"https://{h}/favicon.ico")
    return out


def fetch_best_icon(candidates, icon_out_path: str):
    """Try candidates in priority order; prefer >= 64x64 crisp square icons over 16x16 fallbacks."""
    best_im = None
    best_score = 0
    best_meta = (False, False)

    seen = set()
    tried = 0
    for cand in candidates:
        if cand in seen:
            continue
        seen.add(cand)
        if tried >= 10:
            break
        tried += 1
        try:
            data, ctype, final_url = fetch_bytes(
                cand,
                MAX_IMG,
                "image/svg+xml,image/avif,image/webp,image/png,image/x-icon,image/*,*/*;q=0.5",
                timeout=3.2,
            )
            if not data:
                continue
            im = decode_square_icon(data, ctype, final_url)
            if im is None:
                continue
            w, h = im.size
            area = w * h
            # Detect Google's default 16x16 globe fallback (deprioritize so better sources win!)
            is_google_tiny = ("google.com/s2/favicons" in cand and max(w, h) <= GOOGLE_DEFAULT_SIZE)
            score = 1 if is_google_tiny else area
            if score > best_score:
                best_im = im
                best_score = score
            # Stop immediately once we get a crisp >= 64x64 icon (and not Google's tiny globe)
            if max(w, h) >= 64 and not is_google_tiny:
                break
        except Exception:
            continue

    if best_im is not None:
        ok, has_alpha, dark_icon = save_icon_png(best_im, icon_out_path)
        if ok:
            return True, has_alpha, dark_icon
    return False, False, False


def main():
    args = sys.argv[1:]
    json_mode = False
    if "--json" in args:
        json_mode = True
        args.remove("--json")

    def emit(obj: dict):
        if json_mode:
            print(json.dumps(obj, ensure_ascii=False))
        else:
            print(obj.get("icon") or "")

    if os.environ.get("DOTZ_LINK_PREVIEW_DISABLE") == "1" or not args:
        emit({"ok": False})
        return

    url = normalize_url(args[0])
    if has_sensitive_query(url) or not safe_url(url):
        emit({"ok": False, "reason": "blocked"})
        return

    parsed = urllib.parse.urlparse(url)
    host = (parsed.hostname or "").strip().lower()
    if not host:
        emit({"ok": False})
        return

    cache_dir = os.path.join(
        os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"),
        "dotz",
        "link-previews",
    )
    os.makedirs(cache_dir, exist_ok=True)

    dom_digest = hashlib.sha256(host.encode("utf-8")).hexdigest()[:16]
    url_digest = hashlib.sha256(url.encode("utf-8")).hexdigest()[:20]

    icon_path = os.path.join(cache_dir, f"dom-{dom_digest}-icon-v4.png")
    dom_meta_path = os.path.join(cache_dir, f"dom-{dom_digest}-v4.json")
    url_meta_path = os.path.join(cache_dir, f"url-{url_digest}-v4.json")
    preview_path = os.path.join(cache_dir, f"url-{url_digest}-og-v4.jpg")

    # Fast cache hit for URL metadata + domain icon!
    cached_url_meta = None
    if os.path.isfile(url_meta_path):
        try:
            with open(url_meta_path, "r", encoding="utf-8") as f:
                m = json.load(f)
            if time.time() - float(m.get("ts", 0)) < (CACHE_MAX_AGE_SEC if m.get("ok") else NEG_CACHE_TTL):
                cached_url_meta = m
        except Exception:
            pass

    cached_dom_meta = {}
    if os.path.isfile(dom_meta_path):
        try:
            with open(dom_meta_path, "r", encoding="utf-8") as f:
                cached_dom_meta = json.load(f)
        except Exception:
            pass

    icon_exists = os.path.isfile(icon_path) and os.path.getsize(icon_path) > 32
    if cached_url_meta is not None and (icon_exists or not cached_url_meta.get("ok")):
        emit({
            "ok": bool(icon_exists or cached_url_meta.get("preview")),
            "icon": icon_path if icon_exists else "",
            "preview": cached_url_meta.get("preview", "") if os.path.isfile(cached_url_meta.get("preview", "")) else "",
            "title": cached_url_meta.get("title", ""),
            "site": cached_url_meta.get("site", ""),
            "darkIcon": bool(cached_dom_meta.get("darkIcon", False)),
            "hasAlpha": bool(cached_dom_meta.get("hasAlpha", False)),
            "cached": True,
        })
        return

    # Fetch page HTML once to discover title, site, manifest, favicon links, and og:image
    html_info = {"title": "", "site": "", "icons": [], "manifest": "", "og_images": []}
    direct_image_data = None
    try:
        data, ctype, final_url = fetch_bytes(
            url,
            MAX_HTML,
            "text/html,application/xhtml+xml,image/*,*/*;q=0.7",
            timeout=TIMEOUT,
        )
        if data:
            if ctype.startswith("image/"):
                direct_image_data = data
            elif "html" in ctype or b"<head" in data[:4096].lower():
                html_info = extract_html_info(data.decode("utf-8", errors="ignore"), final_url)
    except Exception:
        pass

    # If the URL itself IS an image, generate a crisp preview card directly
    saved_preview = ""
    if direct_image_data:
        if save_preview_image(direct_image_data, preview_path):
            saved_preview = preview_path
        if not icon_exists:
            im = decode_square_icon(direct_image_data, "image/", url)
            if im is not None:
                ok, ha, di = save_icon_png(im, icon_path)
                if ok:
                    icon_exists = True
                    cached_dom_meta = {"darkIcon": di, "hasAlpha": ha, "ts": time.time()}
                    atomic_write_json(dom_meta_path, cached_dom_meta)

    # Fetch crisp domain favicon (ONLY if not already cached for this host!)
    if not icon_exists:
        candidates = list(html_info["icons"])
        if html_info["manifest"]:
            candidates.extend(extract_manifest_icons(html_info["manifest"]))
        candidates.extend(domain_fallback_urls(url))
        ok, ha, di = fetch_best_icon(candidates, icon_path)
        if ok:
            icon_exists = True
            cached_dom_meta = {"darkIcon": di, "hasAlpha": ha, "ts": time.time()}
            atomic_write_json(dom_meta_path, cached_dom_meta)

    # Separately fetch og:image preview card (aspect-preserved JPEG for hover/side preview!)
    if not saved_preview and html_info["og_images"]:
        if os.path.isfile(preview_path) and os.path.getsize(preview_path) > 256:
            saved_preview = preview_path
        else:
            for og_url in html_info["og_images"][:3]:
                try:
                    og_data, og_ct, _ = fetch_bytes(
                        og_url,
                        MAX_IMG,
                        "image/webp,image/jpeg,image/png,image/*,*/*;q=0.5",
                        timeout=3.5,
                    )
                    if og_data and "svg" not in og_ct and "html" not in og_ct:
                        if save_preview_image(og_data, preview_path):
                            saved_preview = preview_path
                            break
                except Exception:
                    continue

    result = {
        "ok": bool(icon_exists or saved_preview or html_info["title"]),
        "icon": icon_path if icon_exists else "",
        "preview": saved_preview,
        "title": html_info["title"],
        "site": html_info["site"],
        "darkIcon": bool(cached_dom_meta.get("darkIcon", False)),
        "hasAlpha": bool(cached_dom_meta.get("hasAlpha", False)),
        "ts": time.time(),
    }
    atomic_write_json(url_meta_path, result)
    prune_cache(cache_dir)
    emit(result)


if __name__ == "__main__":
    main()
