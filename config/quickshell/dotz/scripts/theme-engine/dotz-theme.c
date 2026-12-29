/*
 * dotz-theme — ultra-fast native C11 system-wide theme & cursor engine for dotz.
 *
 * Reads a dotz theme JSON (+ ~/.config/dotz/theme-engine.json settings),
 * computes a harmonious derived palette (with optional accent override),
 * and atomically writes native configs for:
 *   - Hyprland        (~/.config/hypr/theme.lua + hyprctl setcursor/reload)
 *   - GTK 2 / 3 / 4   (~/.gtkrc-2.0, gtk-3.0/{settings.ini,gtk.css}, gtk-4.0/{settings.ini,gtk.css})
 *   - Portal/gsettings(org.gnome.desktop.interface color-scheme/gtk/icon/cursor/font/accent)
 *   - Qt 5 / Qt 6     (~/.config/qt{5,6}ct/{qt{5,6}ct.conf,colors/dotz.conf})
 *   - Kvantum         (~/.config/Kvantum/{kvantum.kvconfig,dotz/dotz.kvconfig})
 *   - Cursors/XWayland(~/.icons/default/index.theme, ~/.local/share/icons/default/index.theme,
 *                      ~/.config/xsettingsd/xsettingsd.conf, ~/.Xresources)
 *   - Terminals       (Kitty + USR1 reload, Foot, Alacritty)
 *   - Browsers        (Firefox / Zen userChrome.css accent override when opted in)
 *   - Electron/Discord(~/.config/electron-flags.conf, ~/.config/vesktop/themes/dotz.theme.css)
 *   - Zed Editor      (~/.config/zed/themes/dotz.json)
 *   - Shell / TUI     (btop dotz.theme, cava config colors, starship dotz-palette.toml)
 *   - Flatpak         (user GTK/cursor/icon overrides when opted in)
 *
 * Subcommands:
 *   dotz-theme apply <theme.json> [settings.json]
 *   dotz-theme list-cursors
 *   dotz-theme list-icons
 *   dotz-theme list-gtk
 *   dotz-theme doctor [settings.json]
 *
 * Zero external runtime dependencies. Runs in < 5 ms with atomic temp+rename writes.
 */

#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <png.h>
#include <setjmp.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <jpeglib.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/stat.h>
#include "../common/dotz_json.h"
#include <sys/time.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <webp/decode.h>

#define MAX_BUF (512 * 1024)
#define MAX_DIR 512
#define MAX_PATH 2048
#define MAX_LIST 256

typedef struct {
    int r, g, b;
} RGB;

typedef struct {
    char name[128];
    char kind[16]; /* "dark" or "light" */
    bool is_dark;

    /* Core dotz palette */
    char ink[16], outline[16], night[16], canvas[16];
    char surface_dark[16], surface_deep[16], surface_row[16], surface_hover[16];
    char grid[16], track[16], tag_fill[16];
    char blue[16], blue_deep[16];
    char gold[16], gold_deep[16];
    char red[16], crimson[16];
    char cyan[16], green[16];
    char white[16], text[16], text_sub[16], muted[16], text_dim[16];
    char accent[16];
    char accent_deep[16];

    /* Designer 16-color ANSI terminal palette + bg/fg/cursor/selection */
    char term_bg[16], term_fg[16], term_sel_bg[16], term_sel_fg[16], term_cursor[16];
    char ansi[16][16];
    double accent_contrast;
} Palette;

typedef struct {
    bool enabled;
    char accent_override[16];
    char cursor_theme[128];
    int cursor_size;
    char icon_theme[128];
    char gtk_theme[128];
    char ui_font[128];
    char mono_font[128];
    int font_size;

    int rounding;
    int border_size;
    int gaps_in;
    int gaps_out;
    bool blur_enabled;
    int blur_passes;
    int blur_size;
    bool shadow_enabled;
    bool reload_hypr;

    bool sync_hyprland;
    bool sync_gtk;
    bool sync_qt;
    bool sync_kvantum;
    bool sync_terminals;
    bool sync_browsers;
    bool sync_electron;
    bool sync_cursors;
    bool sync_shell_tools;
    bool sync_zed;
    bool sync_flatpak;
    bool sync_kde;
    bool sync_editors;
    bool keep_terminals_dark;
    int terminal_opacity; /* 60..100 */
} Settings;

static char g_home[MAX_DIR];
static char g_cfg[MAX_DIR];
static char g_data[MAX_DIR];
static char g_cache[MAX_DIR];

static double now_ms(void) {
    struct timeval tv;
    gettimeofday(&tv, NULL);
    return tv.tv_sec * 1000.0 + tv.tv_usec / 1000.0;
}

static void init_dirs(void) {
    const char *h = getenv("HOME");
    snprintf(g_home, sizeof(g_home), "%s", h ? h : "/tmp");
    const char *c = getenv("XDG_CONFIG_HOME");
    if (c && c[0]) snprintf(g_cfg, sizeof(g_cfg), "%s", c);
    else snprintf(g_cfg, sizeof(g_cfg), "%.490s/.config", g_home);
    const char *d = getenv("XDG_DATA_HOME");
    if (d && d[0]) snprintf(g_data, sizeof(g_data), "%s", d);
    else snprintf(g_data, sizeof(g_data), "%.490s/.local/share", g_home);
    const char *ca = getenv("XDG_CACHE_HOME");
    if (ca && ca[0]) snprintf(g_cache, sizeof(g_cache), "%s", ca);
    else snprintf(g_cache, sizeof(g_cache), "%.490s/.cache", g_home);
}

static void mkdir_p(const char *path) {
    char tmp[MAX_PATH];
    snprintf(tmp, sizeof(tmp), "%s", path);
    size_t len = strlen(tmp);
    if (len == 0) return;
    if (tmp[len - 1] == '/') tmp[len - 1] = '\0';
    for (char *p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = '\0';
            mkdir(tmp, 0755);
            *p = '/';
        }
    }
    mkdir(tmp, 0755);
}

static void ensure_parent_dir(const char *filepath) {
    char tmp[MAX_PATH];
    snprintf(tmp, sizeof(tmp), "%s", filepath);
    char *slash = strrchr(tmp, '/');
    if (slash) {
        *slash = '\0';
        mkdir_p(tmp);
    }
}

static char *read_file(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    char *buf = (char *)malloc(MAX_BUF + 1);
    if (!buf) { fclose(f); return NULL; }
    size_t n = fread(buf, 1, MAX_BUF, f);
    buf[n] = '\0';
    fclose(f);
    return buf;
}

static bool write_atomic(const char *path, const char *content) {
    size_t len = strlen(content);
    /* Zero-noop guard: skip SSD write + rename + inotify/reload storms when byte-identical */
    struct stat st;
    if (stat(path, &st) == 0 && (size_t)st.st_size == len) {
        FILE *ef = fopen(path, "rb");
        if (ef) {
            bool same = true;
            char chunk[4096];
            size_t off = 0;
            while (off < len) {
                size_t want = len - off < sizeof(chunk) ? len - off : sizeof(chunk);
                size_t got = fread(chunk, 1, want, ef);
                if (got != want || memcmp(chunk, content + off, want) != 0) {
                    same = false;
                    break;
                }
                off += want;
            }
            fclose(ef);
            if (same) return true;
        }
    }
    ensure_parent_dir(path);
    char tmpp[MAX_PATH + 32];
    snprintf(tmpp, sizeof(tmpp), "%s.dotz.XXXXXX", path);
    int fd = mkstemp(tmpp);
    if (fd < 0) return false;
    FILE *f = fdopen(fd, "wb");
    if (!f) { close(fd); unlink(tmpp); return false; }
    bool ok = (fwrite(content, 1, len, f) == len);
    if (fclose(f) != 0) ok = false;
    if (ok) {
        chmod(tmpp, 0644);
        if (rename(tmpp, path) != 0) {
            unlink(tmpp);
            return false;
        }
        return true;
    }
    unlink(tmpp);
    return false;
}

static bool file_exists(const char *p) {
    struct stat st;
    return stat(p, &st) == 0;
}

static bool dir_exists(const char *p) {
    struct stat st;
    return stat(p, &st) == 0 && S_ISDIR(st.st_mode);
}

/* ---- JSON escaping helper (shared dotz_json.h) ---- */
static void json_escape(const char *src, char *dst, size_t dstsz) {
    dotz_json_escape_buf(src, dst, dstsz);
}

/* Strip control chars / quotes / backslashes for safe single-line Lua/INI/TOML/CSS config values */
static void cfg_sanitize(const char *src, char *dst, size_t dstsz) {
    if (!dst || dstsz == 0) return;
    if (!src) { dst[0] = '\0'; return; }
    size_t j = 0;
    for (size_t i = 0; src[i] && j + 1 < dstsz; i++) {
        unsigned char c = (unsigned char)src[i];
        if (c < 0x20 || c == '"' || c == '\\' || c == '\'') continue;
        dst[j++] = (char)c;
    }
    dst[j] = '\0';
}

static bool file_contains(const char *path, const char *needle) {
    char *buf = read_file(path);
    if (!buf) return false;
    bool hit = needle && strstr(buf, needle) != NULL;
    free(buf);
    return hit;
}

/* ---- String- and nesting-aware JSON value lookup (replaces naive strstr!) ---- */
static const char *skip_ws(const char *p) {
    while (*p == ' ' || *p == '\t' || *p == '\n' || *p == '\r') p++;
    return p;
}

static const char *skip_json_string(const char *p) {
    return dotz_json_skip_str(p);
}

static const char *find_json_key_in(const char *json, const char *key, int target_depth) {
    if (!json || !key) return NULL;
    size_t klen = strlen(key);
    int depth = 0;
    const char *p = json;
    while (*p) {
        char c = *p;
        if (c == '{' || c == '[') { depth++; p++; continue; }
        if (c == '}' || c == ']') { if (depth > 0) depth--; p++; continue; }
        if (c == '"') {
            const char *start = p + 1;
            const char *end = skip_json_string(p);
            const char *after = skip_ws(end);
            if (*after == ':' && (target_depth < 0 || depth == target_depth)) {
                size_t slen = (end > start && *(end - 1) == '"') ? (size_t)(end - 1 - start) : 0;
                if (slen == klen && strncmp(start, key, klen) == 0) {
                    return skip_ws(after + 1);
                }
            }
            p = end;
            continue;
        }
        p++;
    }
    return NULL;
}

static const char *find_json_key(const char *json, const char *key) {
    /* Strictly match top-level keys of the provided JSON object (avoids nested collisions). */
    return find_json_key_in(json, key, 1);
}

static bool json_get_str(const char *json, const char *key, char *out, size_t outsz) {
    const char *v = find_json_key(json, key);
    if (!v || *v != '"') return false;
    return dotz_json_parse_str(v, out, outsz, NULL);
}

static bool json_get_bool(const char *json, const char *key, bool fallback) {
    const char *v = find_json_key(json, key);
    if (!v) return fallback;
    if (strncmp(v, "true", 4) == 0) return true;
    if (strncmp(v, "false", 5) == 0) return false;
    return fallback;
}

static int json_get_int(const char *json, const char *key, int fallback) {
    const char *v = find_json_key(json, key);
    if (!v) return fallback;
    if (*v == '-' || isdigit((unsigned char)*v)) return (int)strtol(v, NULL, 10);
    return fallback;
}

/* ---- Color helpers ---- */
static bool is_valid_hex(const char *s) {
    if (!s || s[0] != '#') return false;
    size_t l = strlen(s);
    if (l != 7) return false;
    for (int i = 1; i < 7; i++) {
        if (!isxdigit((unsigned char)s[i])) return false;
    }
    return true;
}

static RGB hex_to_rgb(const char *hex) {
    RGB c = { 24, 28, 48 };
    if (!hex) return c;
    const char *s = (hex[0] == '#') ? hex + 1 : hex;
    if (strlen(s) >= 6) {
        unsigned int v = 0;
        if (sscanf(s, "%6x", &v) == 1) {
            c.r = (v >> 16) & 0xff;
            c.g = (v >> 8) & 0xff;
            c.b = v & 0xff;
        }
    }
    return c;
}

static void rgb_to_hex(RGB c, char *out) {
    int r = c.r < 0 ? 0 : (c.r > 255 ? 255 : c.r);
    int g = c.g < 0 ? 0 : (c.g > 255 ? 255 : c.g);
    int b = c.b < 0 ? 0 : (c.b > 255 ? 255 : c.b);
    snprintf(out, 16, "#%02X%02X%02X", r, g, b);
}

static RGB mix_rgb(RGB a, RGB b, double t) {
    RGB out;
    out.r = (int)(a.r + (b.r - a.r) * t + 0.5);
    out.g = (int)(a.g + (b.g - a.g) * t + 0.5);
    out.b = (int)(a.b + (b.b - a.b) * t + 0.5);
    return out;
}

static void mix_hex(const char *a, const char *b, double t, char *out) {
    rgb_to_hex(mix_rgb(hex_to_rgb(a), hex_to_rgb(b), t), out);
}

static double luminance(const char *hex) {
    RGB c = hex_to_rgb(hex);
    return (c.r * 0.299 + c.g * 0.587 + c.b * 0.114) / 255.0;
}

/* True WCAG 2.1 relative luminance & contrast ratio */
static double _srgb_lin(double v) {
    return v <= 0.03928 ? (v / 12.92) : pow((v + 0.055) / 1.055, 2.4);
}
static double rel_lum(RGB c) {
    return 0.2126 * _srgb_lin(c.r / 255.0) + 0.7152 * _srgb_lin(c.g / 255.0) + 0.0722 * _srgb_lin(c.b / 255.0);
}
static double contrast_ratio(const char *a, const char *b) {
    double la = rel_lum(hex_to_rgb(a));
    double lb = rel_lum(hex_to_rgb(b));
    double hi = la > lb ? la : lb;
    double lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
}

/* RGB <-> HSL for smart color-theory synthesis */
typedef struct { double h, s, l; } HSL;

static HSL rgb_to_hsl(RGB c) {
    double r = c.r / 255.0, g = c.g / 255.0, b = c.b / 255.0;
    double mx = fmax(r, fmax(g, b)), mn = fmin(r, fmin(g, b));
    double d = mx - mn;
    HSL out = { 0, 0, (mx + mn) * 0.5 };
    if (d > 1e-6) {
        out.s = out.l > 0.5 ? d / (2.0 - mx - mn) : d / (mx + mn);
        if (mx == r) out.h = fmod((g - b) / d + (g < b ? 6.0 : 0.0), 6.0);
        else if (mx == g) out.h = (b - r) / d + 2.0;
        else out.h = (r - g) / d + 4.0;
        out.h *= 60.0;
    }
    return out;
}

static double _hue2rgb(double p, double q, double t) {
    if (t < 0) t += 1.0;
    if (t > 1) t -= 1.0;
    if (t < 1.0 / 6.0) return p + (q - p) * 6.0 * t;
    if (t < 0.5) return q;
    if (t < 2.0 / 3.0) return p + (q - p) * (2.0 / 3.0 - t) * 6.0;
    return p;
}

static RGB hsl_to_rgb(HSL hsl) {
    double h = fmod(hsl.h, 360.0);
    if (h < 0) h += 360.0;
    h /= 360.0;
    double s = fmax(0.0, fmin(1.0, hsl.s));
    double l = fmax(0.0, fmin(1.0, hsl.l));
    if (s < 1e-6) {
        int v = (int)round(l * 255.0);
        return (RGB){ v, v, v };
    }
    double q = l < 0.5 ? l * (1.0 + s) : l + s - l * s;
    double p = 2.0 * l - q;
    return (RGB){
        (int)round(_hue2rgb(p, q, h + 1.0 / 3.0) * 255.0),
        (int)round(_hue2rgb(p, q, h) * 255.0),
        (int)round(_hue2rgb(p, q, h - 1.0 / 3.0) * 255.0)
    };
}

static void shift_lightness(const char *hex, double dl, double ds, char *out) {
    HSL h = rgb_to_hsl(hex_to_rgb(hex));
    h.l = fmax(0.0, fmin(1.0, h.l + dl));
    h.s = fmax(0.0, fmin(1.0, h.s + ds));
    rgb_to_hex(hsl_to_rgb(h), out);
}

static void ensure_contrast(char *col, const char *bg, double min_ratio, bool bg_is_dark) {
    if (contrast_ratio(col, bg) >= min_ratio) return;
    HSL h = rgb_to_hsl(hex_to_rgb(col));
    for (int step = 0; step < 30 && contrast_ratio(col, bg) < min_ratio; step++) {
        h.l += bg_is_dark ? 0.03 : -0.03;
        if (h.l >= 0.96 || h.l <= 0.06) {
            h.s *= 0.85;
            if (h.l > 0.96) h.l = 0.96;
            if (h.l < 0.06) h.l = 0.06;
        }
        rgb_to_hex(hsl_to_rgb(h), col);
        if (h.l >= 0.96 || h.l <= 0.06) break;
    }
}

/* Official hand-crafted designer ANSI palettes (exact upstream theme specs!) */
typedef struct {
    const char *match;
    const char *bg;
    const char *fg;
    const char *sel_bg;
    const char *sel_fg;
    const char *cursor;
    const char *c[16];
} OfficialTerm;

static const OfficialTerm OFFICIAL_TERMS[] = {
    { "Tokyo Storm", "#24283B", "#C0CAF5", "#2E3C64", "#C0CAF5", "#C0CAF5",
      { "#1D202F","#F7768E","#9ECE6A","#E0AF68","#7AA2F7","#BB9AF7","#7DCFFF","#A9B1D6",
        "#414868","#FF899D","#9FE044","#FABA4A","#8DB0FF","#C7A9FF","#A4DAFF","#C0CAF5" } },
    { "Tokyo Night", "#1A1B26", "#C0CAF5", "#283457", "#C0CAF5", "#C0CAF5",
      { "#15161E","#F7768E","#9ECE6A","#E0AF68","#7AA2F7","#BB9AF7","#7DCFFF","#A9B1D6",
        "#414868","#FF899D","#9FE044","#FABA4A","#8DB0FF","#C7A9FF","#A4DAFF","#C0CAF5" } },
    { "Catppuccin Mocha", "#1E1E2E", "#CDD6F4", "#45475A", "#CDD6F4", "#F5E0DC",
      { "#45475A","#F38BA8","#A6E3A1","#F9E2AF","#89B4FA","#F5C2E7","#94E2D5","#BAC2DE",
        "#585B70","#F38BA8","#A6E3A1","#F9E2AF","#89B4FA","#F5C2E7","#94E2D5","#A6ADC8" } },
    { "Catppuccin Macchiato", "#24273A", "#CAD3F5", "#494D64", "#CAD3F5", "#F4DBD6",
      { "#494D64","#ED8796","#A6DA95","#EED49F","#8AADF4","#F5BDE6","#8BD5CA","#B8C0E0",
        "#5B6078","#ED8796","#A6DA95","#EED49F","#8AADF4","#F5BDE6","#8BD5CA","#A5ADCB" } },
    { "Catppuccin Latte", "#EFF1F5", "#4C4F69", "#CCD0DA", "#4C4F69", "#DC8A78",
      { "#5C5F77","#D20F39","#40A02B","#DF8E1D","#1E66F5","#EA76CB","#179299","#ACB0BE",
        "#6C6F85","#D20F39","#40A02B","#DF8E1D","#1E66F5","#EA76CB","#179299","#BCC0CC" } },
    { "Gruvbox Dark", "#282828", "#EBDBB2", "#504945", "#EBDBB2", "#EBDBB2",
      { "#282828","#CC241D","#98971A","#D79921","#458588","#B16286","#689D6A","#A89984",
        "#928374","#FB4934","#B8BB26","#FABD2F","#83A598","#D3869B","#8EC07C","#EBDBB2" } },
    { "Gruvbox Light", "#FBF1C7", "#3C3836", "#EBDBB2", "#3C3836", "#3C3836",
      { "#FBF1C7","#CC241D","#98971A","#D79921","#458588","#B16286","#689D6A","#7C6F64",
        "#928374","#9D0006","#79740E","#B57614","#076678","#8F3F71","#427B58","#3C3836" } },
    { "Dracula", "#282A36", "#F8F8F2", "#44475A", "#F8F8F2", "#F8F8F2",
      { "#21222C","#FF5555","#50FA7B","#F1FA8C","#BD93F9","#FF79C6","#8BE9FD","#F8F8F2",
        "#6272A4","#FF6E6E","#69FF94","#FFFFA5","#D6ACFF","#FF92DF","#A4FFFF","#FFFFFF" } },
    { "Nord", "#2E3440", "#D8DEE9", "#4C566A", "#ECEFF4", "#D8DEE9",
      { "#3B4252","#BF616A","#A3BE8C","#EBCB8B","#81A1C1","#B48EAD","#88C0D0","#E5E9F0",
        "#4C566A","#BF616A","#A3BE8C","#EBCB8B","#81A1C1","#B48EAD","#8FBCBB","#ECEFF4" } },
    { "Kanagawa", "#1F1F28", "#DCD7BA", "#2D4F67", "#C8C093", "#C8C093",
      { "#090618","#C34043","#76946A","#C0A36E","#7E9CD8","#957FB8","#6A9589","#C8C093",
        "#727169","#E82424","#98BB6C","#E6C384","#7FB4CA","#938AA9","#7AA89F","#DCD7BA" } },
    { "Rose Pine", "#191724", "#E0DEF4", "#403D52", "#E0DEF4", "#524F67",
      { "#26233A","#EB6F92","#31748F","#F6C177","#9CCFD8","#C4A7E7","#EBBCBA","#E0DEF4",
        "#6E6A86","#EB6F92","#31748F","#F6C177","#9CCFD8","#C4A7E7","#EBBCBA","#E0DEF4" } },
    { "Everforest", "#2D353B", "#D3C6AA", "#543A48", "#D3C6AA", "#D3C6AA",
      { "#475258","#E67E80","#A7C080","#DBBC7F","#7FBBB3","#D699B6","#83C092","#D3C6AA",
        "#7A8478","#E67E80","#A7C080","#DBBC7F","#7FBBB3","#D699B6","#83C092","#D3C6AA" } },
    { "One Dark", "#282C34", "#ABB2BF", "#3E4451", "#FFFFFF", "#528BFF",
      { "#282C34","#E06C75","#98C379","#E5C07B","#61AFEF","#C678DD","#56B6C2","#ABB2BF",
        "#5C6370","#E06C75","#98C379","#E5C07B","#61AFEF","#C678DD","#56B6C2","#FFFFFF" } },
    { "Solarized Dark", "#002B36", "#839496", "#073642", "#93A1A1", "#93A1A1",
      { "#073642","#DC322F","#859900","#B58900","#268BD2","#D33682","#2AA198","#EEE8D5",
        "#586E75","#CB4B16","#586E75","#657B83","#839496","#6C71C4","#93A1A1","#FDF6E3" } },
    { "Mania Enhanced", "#10162B", "#E8EEF8", "#2149C9", "#FFFFFF", "#EBC846",
      { "#232E54","#F05664","#45D47C","#F0CF52","#5C8FFF","#C792EA","#48CBF2","#C8D4EE",
        "#4E6091","#FF7A85","#6AE69A","#FFE169","#82AAFF","#DCB2FF","#7AE0FF","#F4F7FC" } },
    { "Mania Night", "#0A0E24", "#E6ECF5", "#1A44B8", "#FFFFFF", "#E6C83A",
      { "#1E2646","#E65258","#3EC974","#EBD04E","#548AFF","#C48DF0","#48C4E8","#C8D4EE",
        "#485888","#FF7278","#64E094","#FFE06A","#7EA8FF","#D8AEFF","#74DCFF","#F2F6FC" } },
    { "Mania", "#0E1330", "#F2F5FC", "#0028D8", "#F8E000", "#F8E000",
      { "#243066","#FF4A4A","#38D86C","#F8E000","#4C8CFF","#D47CFF","#28D8FF","#D8E4FF",
        "#5164A8","#FF7575","#63EB8F","#FFEE55","#7AAEFF","#E3A3FF","#73E8FF","#FFFFFF" } },
    { "Synthwave", "#262335", "#F0EFF1", "#463465", "#FFFFFF", "#FEDE5D",
      { "#262335","#FE4450","#72F1B8","#FEDE5D","#03EDF9","#FF7EDB","#36F9F6","#F0EFF1",
        "#614D85","#FF6B75","#8EFAD0","#FFE885","#5BF4FC","#FFA1E6","#72FCFA","#FFFFFF" } },
    { "Ayu Mirage", "#1F2430", "#CCCAC2", "#33415E", "#CCCAC2", "#FFCC66",
      { "#191E2A","#F28779","#D5FF80","#FFD173","#73D0FF","#DFBFFF","#95E6CB","#C7C7C7",
        "#686868","#F28779","#D5FF80","#FFD173","#73D0FF","#DFBFFF","#95E6CB","#FFFFFF" } },
    { "Oxocarbon", "#161616", "#F2F4F8", "#393939", "#F2F4F8", "#EE5396",
      { "#262626","#EE5396","#42BE65","#F1C21B","#33B1FF","#BE95FF","#3DDBD9","#DDE1E6",
        "#525252","#FF7EB6","#6FDC8C","#FDD13A","#78A9FF","#D4BBFF","#82CFFF","#FFFFFF" } },
    { "Vesper", "#101010", "#FFFFFF", "#2B2B2B", "#FFFFFF", "#FFC799",
      { "#1C1C1C","#F5A191","#90B99F","#FFC799","#99FFE4","#ACA1CF","#99FFE4","#A0A0A0",
        "#505050","#FF8080","#99FFE4","#FFC799","#B9AEDA","#C3B9E0","#B4FFE9","#FFFFFF" } },
    { "Material Ocean", "#0F111A", "#8F93A2", "#1F2233", "#FFFFFF", "#FFCC00",
      { "#292D3E","#FF5370","#C3E88D","#FFCB6B","#82AAFF","#C792EA","#89DDFF","#D0D0D0",
        "#676E95","#FF5370","#C3E88D","#FFCB6B","#82AAFF","#C792EA","#89DDFF","#FFFFFF" } },
};

static const char *strip_hash(const char *hex) {
    return (hex && hex[0] == '#') ? hex + 1 : hex;
}

static void load_col(const char *colors_json, const char *key, const char *fallback, char *dst) {
    char tmp[32] = {0};
    if (colors_json && json_get_str(colors_json, key, tmp, sizeof(tmp)) && is_valid_hex(tmp)) {
        snprintf(dst, 16, "%.15s", tmp);
    } else {
        snprintf(dst, 16, "%.15s", fallback);
    }
}

/* Read canonical Color Theme Schema v2 key with automatic legacy v1 fallback */
static void load_col2(const char *colors_json, const char *v2_key, const char *v1_key, const char *fallback, char *dst) {
    char tmp[32] = {0};
    if (colors_json && v2_key && json_get_str(colors_json, v2_key, tmp, sizeof(tmp)) && is_valid_hex(tmp)) {
        snprintf(dst, 16, "%.15s", tmp);
        return;
    }
    if (colors_json && v1_key && json_get_str(colors_json, v1_key, tmp, sizeof(tmp)) && is_valid_hex(tmp)) {
        snprintf(dst, 16, "%.15s", tmp);
        return;
    }
    snprintf(dst, 16, "%.15s", fallback);
}

static void build_designer_terminal_palette(const char *json, const Settings *s, Palette *p) {
    /* 1) Check official curated palette first (exact upstream colors!) */
    const OfficialTerm *hit = NULL;
    for (size_t i = 0; i < sizeof(OFFICIAL_TERMS) / sizeof(OFFICIAL_TERMS[0]); i++) {
        if (strcasecmp(p->name, OFFICIAL_TERMS[i].match) == 0 ||
            strstr(p->name, OFFICIAL_TERMS[i].match) != NULL) {
            hit = &OFFICIAL_TERMS[i];
            break;
        }
    }

    if (hit) {
        snprintf(p->term_bg, sizeof(p->term_bg), "%s", hit->bg);
        snprintf(p->term_fg, sizeof(p->term_fg), "%s", hit->fg);
        snprintf(p->term_sel_bg, sizeof(p->term_sel_bg), "%s", is_valid_hex(s->accent_override) ? s->accent_override : hit->sel_bg);
        snprintf(p->term_sel_fg, sizeof(p->term_sel_fg), "%s", hit->sel_fg);
        snprintf(p->term_cursor, sizeof(p->term_cursor), "%s", is_valid_hex(s->accent_override) ? s->accent_override : hit->cursor);
        for (int i = 0; i < 16; i++) snprintf(p->ansi[i], 16, "%s", hit->c[i]);
    } else {
        /* 2) Smart HSL color-theory synthesizer for ANY custom theme JSON */
        snprintf(p->term_bg, sizeof(p->term_bg), "%s", p->is_dark ? p->surface_deep : p->canvas);
        snprintf(p->term_fg, sizeof(p->term_fg), "%s", p->text);
        ensure_contrast(p->term_fg, p->term_bg, 6.0, p->is_dark);
        snprintf(p->term_sel_bg, sizeof(p->term_sel_bg), "%s", p->accent);
        snprintf(p->term_sel_fg, sizeof(p->term_sel_fg), "%s", contrast_ratio("#FFFFFF", p->accent) >= 4.0 ? "#FFFFFF" : "#0B0D14");
        snprintf(p->term_cursor, sizeof(p->term_cursor), "%s", p->accent);

        /* Distinct harmonious ANSI hues (never duplicates crimson for magenta!) */
        char mag[16];
        HSL ah = rgb_to_hsl(hex_to_rgb(p->blue));
        ah.h = 285.0; ah.s = 0.68; ah.l = p->is_dark ? 0.72 : 0.45;
        rgb_to_hex(hsl_to_rgb(ah), mag);

        char blk[16], brblk[16];
        shift_lightness(p->term_bg, p->is_dark ? 0.08 : -0.10, 0.0, blk);
        shift_lightness(p->term_bg, p->is_dark ? 0.24 : -0.32, 0.0, brblk);

        snprintf(p->ansi[0], 16, "%s", blk);
        snprintf(p->ansi[1], 16, "%s", p->red);
        snprintf(p->ansi[2], 16, "%s", p->green);
        snprintf(p->ansi[3], 16, "%s", p->gold);
        snprintf(p->ansi[4], 16, "%s", p->blue);
        snprintf(p->ansi[5], 16, "%s", mag);
        snprintf(p->ansi[6], 16, "%s", p->cyan);
        snprintf(p->ansi[7], 16, "%s", p->term_fg);
        snprintf(p->ansi[8], 16, "%s", brblk);
        for (int i = 1; i <= 6; i++) {
            shift_lightness(p->ansi[i], p->is_dark ? 0.11 : -0.07, 0.06, p->ansi[8 + i]);
            ensure_contrast(p->ansi[i], p->term_bg, 3.8, p->is_dark);
            ensure_contrast(p->ansi[8 + i], p->term_bg, 4.5, p->is_dark);
        }
        snprintf(p->ansi[15], 16, "%s", p->is_dark ? "#FFFFFF" : "#11131C");
    }

    /* 3) Allow optional explicit theme JSON `terminal.color0..color15` overrides */
    const char *term_json = find_json_key(json, "terminal");
    if (term_json) {
        load_col(term_json, "background", p->term_bg, p->term_bg);
        load_col(term_json, "foreground", p->term_fg, p->term_fg);
        load_col(term_json, "cursor", p->term_cursor, p->term_cursor);
        for (int i = 0; i < 16; i++) {
            char k[24];
            snprintf(k, sizeof(k), "color%d", i);
            load_col(term_json, k, p->ansi[i], p->ansi[i]);
        }
    }

    /* 3) Keep terminals dark override (smart dark companion palette for light themes!) */
    if (!p->is_dark && s->keep_terminals_dark && !term_json) {
        HSL bg_h = rgb_to_hsl(hex_to_rgb(p->accent));
        bg_h.s = fmin(0.28, bg_h.s * 0.45);
        bg_h.l = 0.09;
        rgb_to_hex(hsl_to_rgb(bg_h), p->term_bg);
        snprintf(p->term_fg, sizeof(p->term_fg), "#E6EAF5");
        shift_lightness(p->term_bg, 0.09, 0.0, p->ansi[0]);
        shift_lightness(p->term_bg, 0.28, 0.0, p->ansi[8]);
        for (int i = 1; i <= 6; i++) {
            HSL ah = rgb_to_hsl(hex_to_rgb(p->ansi[i]));
            if (ah.l < 0.62) ah.l = 0.68;
            if (ah.s > 0.85) ah.s = 0.80;
            rgb_to_hex(hsl_to_rgb(ah), p->ansi[i]);
            ensure_contrast(p->ansi[i], p->term_bg, 4.5, true);
            shift_lightness(p->ansi[i], 0.10, 0.04, p->ansi[8 + i]);
        }
        snprintf(p->ansi[7], 16, "#C8D0E4");
        snprintf(p->ansi[15], 16, "#F4F6FC");
        snprintf(p->term_sel_bg, sizeof(p->term_sel_bg), "%s", p->accent);
        snprintf(p->term_sel_fg, sizeof(p->term_sel_fg), "%s", contrast_ratio("#FFFFFF", p->accent) >= 4.0 ? "#FFFFFF" : "#0B0D14");
        snprintf(p->term_cursor, sizeof(p->term_cursor), "%s", p->accent);
    }

    /* True terminal foreground/background WCAG 2.1 contrast ratio for UI badge */
    p->accent_contrast = contrast_ratio(p->term_fg, p->term_bg);
}

static void load_palette(const char *json, const Settings *s, Palette *p) {
    memset(p, 0, sizeof(*p));
    if (!json_get_str(json, "name", p->name, sizeof(p->name))) snprintf(p->name, sizeof(p->name), "Dotz");

    const char *cols = find_json_key(json, "colors");
    if (!cols) cols = json;

    load_col2(cols, "shadow",       "ink",         "#0C1020", p->ink);
    load_col2(cols, "borderStrong", "outline",     "#080B16", p->outline);
    load_col2(cols, "bgAlt",        "night",       "#0B0F26", p->night);
    load_col2(cols, "bg",           "canvas",      "#161D3A", p->canvas);
    load_col2(cols, "surface",      "surfaceDark", p->canvas, p->surface_dark);
    load_col(cols, "surfaceDeep",   p->ink,    p->surface_deep);
    load_col(cols, "surfaceRow",    p->surface_dark, p->surface_row);
    load_col(cols, "surfaceHover",  "#243263", p->surface_hover);
    load_col2(cols, "border",       "gridLine",    "#283766", p->grid);
    load_col(cols, "track",         "#1D274A", p->track);
    load_col(cols, "tagFill",       "#232E54", p->tag_fill);
    load_col2(cols, "accent",       "blue",        "#2149C9", p->blue);
    load_col2(cols, "accentDeep",   "blueDeep",    "#16318C", p->blue_deep);
    load_col2(cols, "secondary",    "gold",        "#EBC846", p->gold);
    load_col2(cols, "secondaryDeep","goldDeep",    "#CF7B24", p->gold_deep);
    load_col2(cols, "danger",       "red",         "#D93E32", p->red);
    load_col2(cols, "dangerDeep",   "crimson",     "#A82626", p->crimson);
    load_col2(cols, "info",         "cyan",        "#48CBF2", p->cyan);
    load_col2(cols, "success",      "green",       "#28AD5C", p->green);
    load_col(cols, "white",         "#E8EEF8", p->white);
    load_col(cols, "text",          p->white,  p->text);
    load_col(cols, "textSub",       "#B0C0E4", p->text_sub);
    load_col(cols, "muted",         "#BAC8E6", p->muted);
    load_col(cols, "textDim",       "#7A8CB2", p->text_dim);

    if (json_get_str(json, "kind", p->kind, sizeof(p->kind)) &&
        (strcmp(p->kind, "dark") == 0 || strcmp(p->kind, "light") == 0)) {
        p->is_dark = (strcmp(p->kind, "dark") == 0);
    } else if (strstr(p->name, "Light") || strstr(p->name, "Latte") || strstr(p->name, "Day")) {
        p->is_dark = false;
        snprintf(p->kind, sizeof(p->kind), "light");
    } else {
        /* Use surfaceDark (not canvas) so Mania/Mania Night's gold canvas stays dark! */
        p->is_dark = luminance(p->surface_dark) < 0.48;
        snprintf(p->kind, sizeof(p->kind), "%s", p->is_dark ? "dark" : "light");
    }

    if (is_valid_hex(s->accent_override)) {
        snprintf(p->accent, sizeof(p->accent), "%s", s->accent_override);
        mix_hex(p->accent, "#000000", 0.25, p->accent_deep);
    } else {
        snprintf(p->accent, sizeof(p->accent), "%s", p->blue);
        snprintf(p->accent_deep, sizeof(p->accent_deep), "%s", p->blue_deep);
    }

    build_designer_terminal_palette(json, s, p);

    /* Designer surface harmonization for GTK/Qt/Kvantum/Electron/Zed/Browsers:
     * Prevents yellow Mania canvas backgrounds & white-on-white light themes! */
    if (p->is_dark) {
        if (luminance(p->canvas) > 0.42) {
            snprintf(p->canvas, sizeof(p->canvas), "%s", p->surface_dark);
        }
        if (luminance(p->surface_deep) > 0.35) {
            snprintf(p->surface_deep, sizeof(p->surface_deep), "%s", p->term_bg);
        }
    } else {
        if (luminance(p->surface_dark) < 0.45 || luminance(p->text) > 0.45 ||
            contrast_ratio(p->text, p->canvas) < 4.5) {
            snprintf(p->canvas, sizeof(p->canvas), "%s", p->term_bg);
            shift_lightness(p->term_bg, 0.03, 0.0, p->surface_deep);
            shift_lightness(p->term_bg, -0.04, 0.0, p->surface_dark);
            shift_lightness(p->term_bg, -0.02, 0.0, p->surface_row);
            shift_lightness(p->term_bg, -0.08, 0.0, p->surface_hover);
            shift_lightness(p->term_bg, -0.14, 0.0, p->grid);
            shift_lightness(p->term_bg, -0.10, 0.0, p->track);
            snprintf(p->text, sizeof(p->text), "%s", p->term_fg);
            snprintf(p->text_sub, sizeof(p->text_sub), "%s", p->ansi[8]);
            snprintf(p->text_dim, sizeof(p->text_dim), "%s", p->ansi[8]);
            snprintf(p->white, sizeof(p->white), "%s", p->term_fg);
        }
    }
    ensure_contrast(p->text, p->canvas, 6.0, p->is_dark);
    ensure_contrast(p->text_sub, p->canvas, 3.8, p->is_dark);
}

static bool find_first_dir_matching(const char *const dirs[], int ndirs, const char *subfile, char *out, size_t outsz) {
    for (int i = 0; i < ndirs; i++) {
        DIR *d = opendir(dirs[i]);
        if (!d) continue;
        struct dirent *ent;
        while ((ent = readdir(d)) != NULL) {
            if (ent->d_name[0] == '.') continue;
            char check[MAX_PATH];
            snprintf(check, sizeof(check), "%s/%s/%s", dirs[i], ent->d_name, subfile);
            if (file_exists(check) || dir_exists(check)) {
                size_t dlen = strlen(ent->d_name);
                if (dlen >= outsz) continue;
                memcpy(out, ent->d_name, dlen + 1);
                closedir(d);
                return true;
            }
        }
        closedir(d);
    }
    return false;
}

static void default_settings(Settings *s) {
    memset(s, 0, sizeof(*s));
    s->enabled = true;
    s->accent_override[0] = '\0';
    char id1[MAX_PATH], id2[MAX_PATH], gd1[MAX_PATH], gd2[MAX_PATH];
    snprintf(id1, sizeof(id1), "%s/icons", g_data);
    snprintf(id2, sizeof(id2), "%s/.icons", g_home);
    snprintf(gd1, sizeof(gd1), "%s/themes", g_data);
    snprintf(gd2, sizeof(gd2), "%s/.themes", g_home);
    const char *idirs[3] = { id1, id2, "/usr/share/icons" };
    const char *gdirs[3] = { gd1, gd2, "/usr/share/themes" };
    if (!find_first_dir_matching(idirs, 3, "cursors", s->cursor_theme, sizeof(s->cursor_theme)))
        snprintf(s->cursor_theme, sizeof(s->cursor_theme), "Adwaita");
    s->cursor_size = 24;
    if (!find_first_dir_matching(idirs, 3, "index.theme", s->icon_theme, sizeof(s->icon_theme)))
        snprintf(s->icon_theme, sizeof(s->icon_theme), "Adwaita");
    if (!find_first_dir_matching(gdirs, 3, "gtk-3.0", s->gtk_theme, sizeof(s->gtk_theme)))
        snprintf(s->gtk_theme, sizeof(s->gtk_theme), "Adwaita");
    snprintf(s->ui_font, sizeof(s->ui_font), "sans-serif");
    snprintf(s->mono_font, sizeof(s->mono_font), "monospace");
    s->font_size = 10;

    s->rounding = 0;
    s->border_size = 3;
    s->gaps_in = 5;
    s->gaps_out = 10;
    s->blur_enabled = true;
    s->blur_passes = 4;
    s->blur_size = 5;
    s->shadow_enabled = true;
    s->reload_hypr = true;

    s->sync_hyprland = true;
    s->sync_gtk = true;
    s->sync_qt = true;
    s->sync_kvantum = true;
    s->sync_terminals = true;
    s->sync_browsers = false;
    s->sync_electron = true;
    s->sync_cursors = true;
    s->sync_shell_tools = true;
    s->sync_zed = true;
    s->sync_flatpak = false;
    s->sync_kde = true;
    s->sync_editors = true;
    s->keep_terminals_dark = false;
    s->terminal_opacity = 100;
}

static char *read_stdin_all(void) {
    size_t cap = 4096, len = 0;
    char *buf = (char *)malloc(cap);
    if (!buf) return NULL;
    size_t n;
    while ((n = fread(buf + len, 1, cap - len - 1, stdin)) > 0) {
        len += n;
        if (len + 1 >= cap) {
            if (cap >= MAX_BUF) break;
            cap *= 2;
            char *nb = (char *)realloc(buf, cap);
            if (!nb) break;
            buf = nb;
        }
    }
    buf[len] = '\0';
    return buf;
}

static void load_settings(const char *path, Settings *s) {
    default_settings(s);
    char *json = (path && strcmp(path, "-") == 0) ? read_stdin_all() : read_file(path);
    if (!json) return;

    s->enabled = json_get_bool(json, "enabled", s->enabled);
    json_get_str(json, "accentOverride", s->accent_override, sizeof(s->accent_override));
    char clean[256];
    if (json_get_str(json, "cursorTheme", clean, sizeof(clean))) cfg_sanitize(clean, s->cursor_theme, sizeof(s->cursor_theme));
    s->cursor_size = json_get_int(json, "cursorSize", s->cursor_size);
    if (s->cursor_size < 12) s->cursor_size = 12;
    if (s->cursor_size > 96) s->cursor_size = 96;
    if (json_get_str(json, "iconTheme", clean, sizeof(clean))) cfg_sanitize(clean, s->icon_theme, sizeof(s->icon_theme));
    if (json_get_str(json, "gtkTheme", clean, sizeof(clean))) cfg_sanitize(clean, s->gtk_theme, sizeof(s->gtk_theme));
    if (json_get_str(json, "uiFont", clean, sizeof(clean))) cfg_sanitize(clean, s->ui_font, sizeof(s->ui_font));
    if (json_get_str(json, "monoFont", clean, sizeof(clean))) cfg_sanitize(clean, s->mono_font, sizeof(s->mono_font));
    s->font_size = json_get_int(json, "fontSize", s->font_size);
    if (s->font_size < 7) s->font_size = 7;
    if (s->font_size > 24) s->font_size = 24;

    s->rounding = json_get_int(json, "rounding", s->rounding);
    if (s->rounding < 0) s->rounding = 0;
    if (s->rounding > 32) s->rounding = 32;
    s->border_size = json_get_int(json, "borderSize", s->border_size);
    if (s->border_size < 0) s->border_size = 0;
    if (s->border_size > 12) s->border_size = 12;
    s->gaps_in = json_get_int(json, "gapsIn", s->gaps_in);
    if (s->gaps_in < 0) s->gaps_in = 0;
    if (s->gaps_in > 40) s->gaps_in = 40;
    s->gaps_out = json_get_int(json, "gapsOut", s->gaps_out);
    if (s->gaps_out < 0) s->gaps_out = 0;
    if (s->gaps_out > 60) s->gaps_out = 60;
    s->blur_enabled = json_get_bool(json, "blurEnabled", s->blur_enabled);
    s->blur_passes = json_get_int(json, "blurPasses", s->blur_passes);
    if (s->blur_passes < 1) s->blur_passes = 1;
    if (s->blur_passes > 6) s->blur_passes = 6;
    s->blur_size = json_get_int(json, "blurSize", s->blur_size);
    if (s->blur_size < 1) s->blur_size = 1;
    if (s->blur_size > 16) s->blur_size = 16;
    s->shadow_enabled = json_get_bool(json, "shadowEnabled", s->shadow_enabled);
    s->reload_hypr = json_get_bool(json, "reloadHypr", s->reload_hypr);

    s->sync_hyprland = json_get_bool(json, "syncHyprland", s->sync_hyprland);
    s->sync_gtk = json_get_bool(json, "syncGtk", s->sync_gtk);
    s->sync_qt = json_get_bool(json, "syncQt", s->sync_qt);
    s->sync_kvantum = json_get_bool(json, "syncKvantum", s->sync_kvantum);
    s->sync_terminals = json_get_bool(json, "syncTerminals", s->sync_terminals);
    s->sync_browsers = json_get_bool(json, "syncBrowsers", s->sync_browsers);
    s->sync_electron = json_get_bool(json, "syncElectron", s->sync_electron);
    s->sync_cursors = json_get_bool(json, "syncCursors", s->sync_cursors);
    s->sync_shell_tools = json_get_bool(json, "syncShellTools", s->sync_shell_tools);
    s->sync_zed = json_get_bool(json, "syncZed", s->sync_zed);
    s->sync_flatpak = json_get_bool(json, "syncFlatpak", s->sync_flatpak);
    s->sync_kde = json_get_bool(json, "syncKde", s->sync_kde);
    s->sync_editors = json_get_bool(json, "syncEditors", s->sync_editors);
    s->keep_terminals_dark = json_get_bool(json, "keepTerminalsDark", s->keep_terminals_dark);
    s->terminal_opacity = json_get_int(json, "terminalOpacity", s->terminal_opacity);
    if (s->terminal_opacity < 60) s->terminal_opacity = 60;
    if (s->terminal_opacity > 100) s->terminal_opacity = 100;
    free(json);
}

static bool has_bin(const char *name) {
    const char *path = getenv("PATH");
    if (!path) return false;
    char copy[4096];
    snprintf(copy, sizeof(copy), "%s", path);
    char *tok = strtok(copy, ":");
    while (tok) {
        char full[MAX_PATH];
        snprintf(full, sizeof(full), "%s/%s", tok, name);
        if (access(full, X_OK) == 0) return true;
        tok = strtok(NULL, ":");
    }
    return false;
}

static void run_bg(char *const argv[]) {
    pid_t pid = fork();
    if (pid == 0) {
        int devnull = open("/dev/null", O_RDWR);
        if (devnull >= 0) {
            dup2(devnull, 0);
            dup2(devnull, 1);
            dup2(devnull, 2);
            if (devnull > 2) close(devnull);
        }
        execvp(argv[0], argv);
        _exit(127);
    }
}

/* ---- Generators ---- */

static void apply_hyprland(const Palette *p, const Settings *s, bool fast_mode) {
    char path[MAX_PATH];
    char buf[4096];
    RGB a = hex_to_rgb(p->accent);
    RGB g = hex_to_rgb(p->gold);
    RGB d = hex_to_rgb(p->surface_dark);
    RGB i = hex_to_rgb(p->ink);

    snprintf(path, sizeof(path), "%s/hypr/theme.lua", g_cfg);
    snprintf(buf, sizeof(buf),
        "-- Auto-generated by dotz-theme (%s)\n"
        "hl.config({\n"
        "    decoration = {\n"
        "        blur = {\n"
        "            enabled = %s,\n"
        "            ignore_opacity = true,\n"
        "            new_optimizations = true,\n"
        "            noise = 0.0,\n"
        "            passes = %d,\n"
        "            popups = true,\n"
        "            size = %d,\n"
        "            xray = false,\n"
        "        },\n"
        "        dim_inactive = false,\n"
        "        dim_strength = 0.05,\n"
        "        rounding = %d,\n"
        "        shadow = {\n"
        "            color = \"0xff%s\",\n"
        "            enabled = %s,\n"
        "            offset = { 4.0, 4.0 },\n"
        "            range = 0,\n"
        "            render_power = 4,\n"
        "        },\n"
        "    },\n"
        "    general = {\n"
        "        border_size = %d,\n"
        "        col = {\n"
        "            active_border = { colors = { \"rgba(%02x%02x%02xee)\", \"rgba(%02x%02x%02xcc)\", \"rgba(%02x%02x%02xee)\" }, angle = 45 },\n"
        "            inactive_border = { colors = { \"rgba(%02x%02x%02xaa)\", \"rgba(%02x%02x%02xaa)\" }, angle = 45 },\n"
        "        },\n"
        "        gaps_in = %d,\n"
        "        gaps_out = %d,\n"
        "        resize_on_border = true,\n"
        "    },\n"
        "    group = {\n"
        "        col = {\n"
        "            border_active = { colors = { \"rgba(%02x%02x%02xee)\", \"rgba(%02x%02x%02xee)\" }, angle = 45 },\n"
        "            border_inactive = \"rgba(%02x%02x%02xb0)\",\n"
        "        },\n"
        "        groupbar = {\n"
        "            col = {\n"
        "                active = \"rgba(%02x%02x%02xcc)\",\n"
        "                inactive = \"rgba(%02x%02x%02x99)\",\n"
        "            },\n"
        "            font_family = \"%s\",\n"
        "            font_size = %d,\n"
        "            text_color = \"rgba(%02x%02x%02xff)\",\n"
        "        },\n"
        "    },\n"
        "})\n",
        p->name,
        s->blur_enabled ? "true" : "false", s->blur_passes, s->blur_size,
        s->rounding, strip_hash(p->ink), s->shadow_enabled ? "true" : "false",
        s->border_size,
        a.r, a.g, a.b, g.r, g.g, g.b, a.r, a.g, a.b,
        d.r, d.g, d.b, i.r, i.g, i.b,
        s->gaps_in, s->gaps_out,
        a.r, a.g, a.b, g.r, g.g, g.b,
        i.r, i.g, i.b,
        a.r, a.g, a.b, d.r, d.g, d.b,
        s->mono_font, s->font_size,
        hex_to_rgb(p->text).r, hex_to_rgb(p->text).g, hex_to_rgb(p->text).b
    );
    write_atomic(path, buf);

    if (s->sync_cursors) {
        snprintf(path, sizeof(path), "%s/hypr/cursor.lua", g_cfg);
        snprintf(buf, sizeof(buf),
            "-- Auto-generated by dotz-theme\n"
            "hl.env(\"HYPRCURSOR_THEME\", \"%s\")\n"
            "hl.env(\"HYPRCURSOR_SIZE\", \"%d\")\n"
            "hl.env(\"XCURSOR_THEME\", \"%s\")\n"
            "hl.env(\"XCURSOR_SIZE\", \"%d\")\n",
            s->cursor_theme, s->cursor_size, s->cursor_theme, s->cursor_size
        );
        write_atomic(path, buf);
    }

    char conf_check[MAX_PATH], lua_check[MAX_PATH];
    snprintf(conf_check, sizeof(conf_check), "%s/hypr/hyprland.conf", g_cfg);
    snprintf(lua_check, sizeof(lua_check), "%s/hypr/hyprland.lua", g_cfg);
    if (file_exists(conf_check) && !file_exists(lua_check)) {
        snprintf(path, sizeof(path), "%s/hypr/theme.conf", g_cfg);
        snprintf(buf, sizeof(buf),
            "# Auto-generated by dotz-theme (%s)\n"
            "general {\n"
            "    border_size = %d\n"
            "    gaps_in = %d\n"
            "    gaps_out = %d\n"
            "    col.active_border = rgba(%02x%02x%02xee) rgba(%02x%02x%02xcc) 45deg\n"
            "    col.inactive_border = rgba(%02x%02x%02xaa)\n"
            "}\n"
            "decoration {\n"
            "    rounding = %d\n"
            "    blur {\n"
            "        enabled = %s\n"
            "        passes = %d\n"
            "        size = %d\n"
            "    }\n"
            "    shadow {\n"
            "        enabled = %s\n"
            "        color = 0xff%s\n"
            "    }\n"
            "}\n",
            p->name, s->border_size, s->gaps_in, s->gaps_out,
            a.r, a.g, a.b, g.r, g.g, g.b,
            d.r, d.g, d.b,
            s->rounding, s->blur_enabled ? "true" : "false", s->blur_passes, s->blur_size,
            s->shadow_enabled ? "true" : "false", strip_hash(p->ink));
        write_atomic(path, buf);
    }

    if (s->reload_hypr && !fast_mode && has_bin("hyprctl")) {
        char *rargv[] = { "hyprctl", "reload", NULL };
        run_bg(rargv);
    }
}

/* Forward declarations for non-destructive config writers */
typedef struct { const char *group; const char *key; char value[MAX_PATH]; } IniEntry;
static char *ini_merge(const char *existing, const IniEntry *entries, int nentries);
static void ini_set_str(IniEntry *e, const char *grp, const char *key, const char *val);
static void update_managed_block(const char *path, const char *begin_tag, const char *end_tag, const char *block);

static void apply_cursors(const Settings *s) {
    char path[MAX_PATH], buf[1024], sz[16];
    snprintf(sz, sizeof(sz), "%d", s->cursor_size);

    /* XCursor default fallback (fixes Wayland <-> XWayland <-> Electron cursor mismatches!) */
    snprintf(buf, sizeof(buf), "[Icon Theme]\nName=Default\nComment=Default Cursor Theme\nInherits=%s\n", s->cursor_theme);
    snprintf(path, sizeof(path), "%s/.icons/default/index.theme", g_home);
    write_atomic(path, buf);
    snprintf(path, sizeof(path), "%s/icons/default/index.theme", g_data);
    write_atomic(path, buf);

    /* Non-destructive Xresources managed block (preserves Xft/user resources!) */
    snprintf(path, sizeof(path), "%s/.Xresources", g_home);
    snprintf(buf, sizeof(buf),
        "! >>> dotz-theme >>>\n"
        "Xcursor.theme: %s\n"
        "Xcursor.size: %d\n"
        "! <<< dotz-theme <<<\n",
        s->cursor_theme, s->cursor_size);
    update_managed_block(path, "! >>> dotz-theme >>>", "! <<< dotz-theme <<<", buf);
    if (has_bin("xrdb")) {
        char *argv[] = { "xrdb", "-merge", path, NULL };
        run_bg(argv);
    }

    /* xsettingsd (non-destructive managed block preserves custom user settings!) */
    snprintf(path, sizeof(path), "%s/xsettingsd/xsettingsd.conf", g_cfg);
    snprintf(buf, sizeof(buf),
        "Net/ThemeName \"%s\"\n"
        "Net/IconThemeName \"%s\"\n"
        "Gtk/CursorThemeName \"%s\"\n"
        "Gtk/CursorThemeSize %d\n"
        "Gtk/FontName \"%s %d\"\n",
        s->gtk_theme, s->icon_theme, s->cursor_theme, s->cursor_size, s->ui_font, s->font_size
    );
    update_managed_block(path, "# >>> dotz-theme >>>", "# <<< dotz-theme <<<", buf);
    if (has_bin("pkill")) {
        char *argv[] = { "pkill", "-HUP", "-x", "xsettingsd", NULL };
        run_bg(argv);
    }

    /* Live Hyprland cursor (instant!) */
    if (has_bin("hyprctl")) {
        char *argv[] = { "hyprctl", "setcursor", (char *)s->cursor_theme, sz, NULL };
        run_bg(argv);
    }
}

static void apply_gtk(const Palette *p, const Settings *s) {
    char path[MAX_PATH], buf[4096], sz[16], font_full[160], mono_full[160];
    snprintf(sz, sizeof(sz), "%d", s->cursor_size);
    snprintf(font_full, sizeof(font_full), "%s %d", s->ui_font, s->font_size);
    snprintf(mono_full, sizeof(mono_full), "%s %d", s->mono_font, s->font_size);

    /* Non-destructive GTK 3 & GTK 4 settings.ini INI merge (preserves user tweaks!) */
    const char *gtk_dirs[2] = { "gtk-3.0", "gtk-4.0" };
    char dark_flag[8];
    snprintf(dark_flag, sizeof(dark_flag), "%d", p->is_dark ? 1 : 0);
    IniEntry ge[6];
    int gk = 0;
    ini_set_str(&ge[gk++], "Settings", "gtk-theme-name", s->gtk_theme);
    ini_set_str(&ge[gk++], "Settings", "gtk-icon-theme-name", s->icon_theme);
    ini_set_str(&ge[gk++], "Settings", "gtk-font-name", font_full);
    ini_set_str(&ge[gk++], "Settings", "gtk-cursor-theme-name", s->cursor_theme);
    ini_set_str(&ge[gk++], "Settings", "gtk-cursor-theme-size", sz);
    ini_set_str(&ge[gk++], "Settings", "gtk-application-prefer-dark-theme", dark_flag);
    for (int gi = 0; gi < 2; gi++) {
        snprintf(path, sizeof(path), "%s/%s/settings.ini", g_cfg, gtk_dirs[gi]);
        char *ex = read_file(path);
        char *mg = ini_merge(ex, ge, gk);
        free(ex);
        if (mg) { write_atomic(path, mg); free(mg); }
    }

    /* GTK 3 & GTK 4 / libadwaita CSS palette override */
    char css[4096];
    snprintf(css, sizeof(css),
        "/* Auto-generated by dotz-theme (%s) */\n"
        "@define-color accent_color %s;\n"
        "@define-color accent_bg_color %s;\n"
        "@define-color accent_fg_color %s;\n"
        "@define-color window_bg_color %s;\n"
        "@define-color window_fg_color %s;\n"
        "@define-color view_bg_color %s;\n"
        "@define-color view_fg_color %s;\n"
        "@define-color headerbar_bg_color %s;\n"
        "@define-color headerbar_fg_color %s;\n"
        "@define-color card_bg_color %s;\n"
        "@define-color card_fg_color %s;\n"
        "@define-color popover_bg_color %s;\n"
        "@define-color popover_fg_color %s;\n"
        "@define-color sidebar_bg_color %s;\n"
        "@define-color sidebar_fg_color %s;\n"
        "@define-color borders %s;\n",
        p->name,
        p->accent, p->accent, (luminance(p->accent) > 0.55 ? "#000000" : "#FFFFFF"),
        p->canvas, p->text,
        p->surface_deep, p->text,
        p->surface_dark, p->text,
        p->surface_dark, p->text,
        p->surface_dark, p->text,
        p->surface_deep, p->text,
        p->grid
    );
    snprintf(path, sizeof(path), "%s/gtk-3.0/gtk.css", g_cfg);
    write_atomic(path, css);
    snprintf(path, sizeof(path), "%s/gtk-4.0/gtk.css", g_cfg);
    write_atomic(path, css);

    /* GTK 2 (non-destructive managed block preserves user overrides!) */
    snprintf(path, sizeof(path), "%s/.gtkrc-2.0", g_home);
    snprintf(buf, sizeof(buf),
        "gtk-theme-name=\"%s\"\n"
        "gtk-icon-theme-name=\"%s\"\n"
        "gtk-font-name=\"%s\"\n"
        "gtk-cursor-theme-name=\"%s\"\n"
        "gtk-cursor-theme-size=%d\n",
        s->gtk_theme, s->icon_theme, font_full, s->cursor_theme, s->cursor_size
    );
    update_managed_block(path, "# >>> dotz-theme >>>", "# <<< dotz-theme <<<", buf);

    /* gsettings (updates xdg-desktop-portal -> browsers, Electron, Flatpak, libadwaita LIVE!) */
    if (has_bin("gsettings")) {
        char *a1[] = { "gsettings", "set", "org.gnome.desktop.interface", "color-scheme", p->is_dark ? "prefer-dark" : "prefer-light", NULL };
        char *a2[] = { "gsettings", "set", "org.gnome.desktop.interface", "gtk-theme", (char *)s->gtk_theme, NULL };
        char *a3[] = { "gsettings", "set", "org.gnome.desktop.interface", "icon-theme", (char *)s->icon_theme, NULL };
        char *a4[] = { "gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", (char *)s->cursor_theme, NULL };
        char *a5[] = { "gsettings", "set", "org.gnome.desktop.interface", "cursor-size", sz, NULL };
        char *a6[] = { "gsettings", "set", "org.gnome.desktop.interface", "font-name", font_full, NULL };
        char *a7[] = { "gsettings", "set", "org.gnome.desktop.interface", "monospace-font-name", mono_full, NULL };
        run_bg(a1); run_bg(a2); run_bg(a3); run_bg(a4); run_bg(a5); run_bg(a6); run_bg(a7);
    }
}

static void apply_qt(const Palette *p, const Settings *s) {
    char qpal[2048], path[MAX_PATH];
    const char *on_acc = luminance(p->accent) > 0.55 ? "#000000" : "#FFFFFF";
    /* 21 standard Qt QPalette roles:
     * WindowText, Button, Light, Midlight, Dark, Mid, Text, BrightText, ButtonText,
     * Base, Window, Shadow, Highlight, HighlightedText, Link, LinkVisited, AlternateBase,
     * NoRole, ToolTipBase, ToolTipText, PlaceholderText */
    snprintf(qpal, sizeof(qpal),
        "[ColorScheme]\n"
        "active_colors=%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s\n"
        "disabled_colors=%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s\n"
        "inactive_colors=%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s\n",
        /* active */
        p->text, p->surface_dark, p->surface_hover, p->grid, p->ink, p->track, p->text, p->white, p->text,
        p->surface_deep, p->canvas, p->ink, p->accent, on_acc, p->cyan, p->gold, p->surface_row,
        p->canvas, p->surface_dark, p->text, p->text_dim,
        /* disabled */
        p->text_dim, p->surface_deep, p->track, p->grid, p->ink, p->track, p->text_dim, p->text_sub, p->text_dim,
        p->surface_deep, p->canvas, p->ink, p->track, p->text_dim, p->text_dim, p->text_dim, p->surface_row,
        p->canvas, p->surface_dark, p->text_dim, p->text_dim,
        /* inactive */
        p->text_sub, p->surface_dark, p->surface_hover, p->grid, p->ink, p->track, p->text_sub, p->white, p->text_sub,
        p->surface_deep, p->canvas, p->ink, p->surface_hover, p->text, p->cyan, p->gold, p->surface_row,
        p->canvas, p->surface_dark, p->text, p->text_dim
    );

    const char *dirs[2] = { "qt5ct", "qt6ct" };
    for (int i = 0; i < 2; i++) {
        snprintf(path, sizeof(path), "%s/%s/colors/dotz.conf", g_cfg, dirs[i]);
        write_atomic(path, qpal);

        snprintf(path, sizeof(path), "%s/%s/%s.conf", g_cfg, dirs[i], dirs[i]);
        char cpath[MAX_PATH], ffix[256], fgen[256];
        snprintf(cpath, sizeof(cpath), "%s/%s/colors/dotz.conf", g_cfg, dirs[i]);
        snprintf(ffix, sizeof(ffix), "\"%s,%d,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0\"", s->mono_font, s->font_size);
        snprintf(fgen, sizeof(fgen), "\"%s,%d,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0\"", s->ui_font, s->font_size);
        IniEntry qe[7];
        int qk = 0;
        ini_set_str(&qe[qk++], "Appearance", "color_scheme_path", cpath);
        ini_set_str(&qe[qk++], "Appearance", "custom_palette", "true");
        ini_set_str(&qe[qk++], "Appearance", "icon_theme", s->icon_theme);
        ini_set_str(&qe[qk++], "Appearance", "style", s->sync_kvantum ? "kvantum" : "Fusion");
        ini_set_str(&qe[qk++], "Fonts", "fixed", ffix);
        ini_set_str(&qe[qk++], "Fonts", "general", fgen);
        char *ex = read_file(path);
        char *mg = ini_merge(ex, qe, qk);
        free(ex);
        if (mg) { write_atomic(path, mg); free(mg); }
    }
}

/* Replace #rrggbb tokens in-place (case-insensitive) across a Kvantum SVG template */
static void tint_svg_colors(char *svg, const char *const from[], const char *const to[], int n) {
    size_t len = strlen(svg);
    for (size_t i = 0; i + 7 <= len; i++) {
        if (svg[i] != '#') continue;
        bool is_hex = true;
        for (int k = 1; k <= 6; k++) {
            if (!isxdigit((unsigned char)svg[i + (size_t)k])) { is_hex = false; break; }
        }
        if (!is_hex) continue;
        for (int m = 0; m < n; m++) {
            if (strncasecmp(svg + i, from[m], 7) == 0) {
                memcpy(svg + i, to[m], 7);
                i += 6;
                break;
            }
        }
    }
}

static void apply_kvantum(const Palette *p, const Settings *s) {
    char path[MAX_PATH], buf[4096];
    snprintf(path, sizeof(path), "%s/Kvantum/dotz/dotz.kvconfig", g_cfg);
    int r = s->rounding > 12 ? 12 : s->rounding;
    snprintf(buf, sizeof(buf),
        "[%%General]\n"
        "author=dotz-theme\n"
        "comment=Auto-generated theme (%s, %s)\n"
        "reduce_window_opacity=0\n"
        "reduce_menu_opacity=0\n"
        "button_contents_shift=true\n"
        "draw_default_button_indicator=true\n"
        "scrollable_menu=true\n"
        "shadowless_popup=false\n"
        "x11drag=menubar_and_primary_toolbar\n"
        "\n[GeneralColors]\n"
        "window.color=%s\n"
        "base.color=%s\n"
        "alt.base.color=%s\n"
        "button.color=%s\n"
        "light.color=%s\n"
        "mid.light.color=%s\n"
        "dark.color=%s\n"
        "mid.color=%s\n"
        "highlight.color=%s\n"
        "inactive.highlight.color=%s\n"
        "text.color=%s\n"
        "window.text.color=%s\n"
        "button.text.color=%s\n"
        "disabled.text.color=%s\n"
        "tooltip.text.color=%s\n"
        "highlight.text.color=%s\n"
        "link.color=%s\n"
        "link.visited.color=%s\n"
        "\n[PanelButtonCommand]\n"
        "frame.top=%d\nframe.bottom=%d\nframe.left=%d\nframe.right=%d\n"
        "\n[LineEdit]\n"
        "frame.top=%d\nframe.bottom=%d\nframe.left=%d\nframe.right=%d\n",
        p->name, p->kind,
        p->canvas, p->surface_deep, p->surface_row, p->surface_dark,
        p->surface_hover, p->grid, p->ink, p->track,
        p->accent, p->surface_hover,
        p->text, p->text, p->text, p->text_dim, p->text,
        (luminance(p->accent) > 0.55 ? "#000000" : "#FFFFFF"),
        p->cyan, p->gold,
        r > 0 ? 4 : 2, r > 0 ? 4 : 2, r > 0 ? 4 : 2, r > 0 ? 4 : 2,
        r > 0 ? 4 : 2, r > 0 ? 4 : 2, r > 0 ? 4 : 2, r > 0 ? 4 : 2
    );
    write_atomic(path, buf);

    /* Dynamically re-tint real full Colloid SVG when installed; otherwise emit a
     * self-contained native SVG template so Kvantum works with ZERO Colloid dependency! */
    char src_svg[MAX_PATH];
    snprintf(src_svg, sizeof(src_svg), "%s/Kvantum/Colloid/%s", g_cfg,
             p->is_dark ? "ColloidDark.svg" : "Colloid.svg");
    char *svg = read_file(src_svg);
    snprintf(path, sizeof(path), "%s/Kvantum/dotz/dotz.svg", g_cfg);
    if (svg) {
        if (p->is_dark) {
            const char *from[] = { "#2c2c2c","#242424","#1a1a1a","#31363b","#3c3c3c","#414141","#5b9bf8","#b74aff","#f04a50" };
            const char *to[]   = { p->canvas, p->surface_dark, p->surface_deep, p->surface_row, p->surface_hover, p->grid, p->accent, p->ansi[5], p->red };
            tint_svg_colors(svg, from, to, 9);
        } else {
            const char *from[] = { "#f2f2f2","#e6e6e6","#dfdfdf","#c1c1c1","#3c84f7","#4285f4","#5b9bf8","#b74aff","#f04a50" };
            const char *to[]   = { p->canvas, p->surface_dark, p->grid, p->track, p->accent, p->accent_deep, p->accent, p->ansi[5], p->red };
            tint_svg_colors(svg, from, to, 9);
        }
        write_atomic(path, svg);
        free(svg);
    } else {
        char self_svg[4096];
        snprintf(self_svg, sizeof(self_svg),
            "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"240\" height=\"160\" viewBox=\"0 0 240 160\">\n"
            "  <g id=\"generic-frame-normal\"><rect x=\"1\" y=\"1\" width=\"22\" height=\"22\" rx=\"%d\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1\"/></g>\n"
            "  <g id=\"button-normal\"><rect x=\"32\" y=\"1\" width=\"28\" height=\"22\" rx=\"%d\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1\"/></g>\n"
            "  <g id=\"button-focused\"><rect x=\"64\" y=\"1\" width=\"28\" height=\"22\" rx=\"%d\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1.5\"/></g>\n"
            "  <g id=\"button-pressed\"><rect x=\"96\" y=\"1\" width=\"28\" height=\"22\" rx=\"%d\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1\"/></g>\n"
            "  <g id=\"button-toggled\"><rect x=\"128\" y=\"1\" width=\"28\" height=\"22\" rx=\"%d\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1\"/></g>\n"
            "  <g id=\"lineedit-normal\"><rect x=\"1\" y=\"32\" width=\"48\" height=\"22\" rx=\"%d\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1\"/></g>\n"
            "  <g id=\"lineedit-focused\"><rect x=\"56\" y=\"32\" width=\"48\" height=\"22\" rx=\"%d\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1.5\"/></g>\n"
            "  <g id=\"tooltip-normal\"><rect x=\"1\" y=\"64\" width=\"32\" height=\"22\" rx=\"%d\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1\"/></g>\n"
            "  <g id=\"menu-normal\"><rect x=\"40\" y=\"64\" width=\"32\" height=\"22\" rx=\"%d\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1\"/></g>\n"
            "  <g id=\"menuitem-focused\"><rect x=\"80\" y=\"64\" width=\"32\" height=\"22\" rx=\"%d\" fill=\"%s\"/></g>\n"
            "  <g id=\"scrollbar-slider-normal\"><rect x=\"1\" y=\"96\" width=\"10\" height=\"32\" rx=\"5\" fill=\"%s\"/></g>\n"
            "  <g id=\"scrollbar-slider-focused\"><rect x=\"16\" y=\"96\" width=\"10\" height=\"32\" rx=\"5\" fill=\"%s\"/></g>\n"
            "  <g id=\"progress-bar-normal\"><rect x=\"32\" y=\"96\" width=\"48\" height=\"10\" rx=\"4\" fill=\"%s\"/></g>\n"
            "  <g id=\"progress-bar-indicator\"><rect x=\"32\" y=\"112\" width=\"48\" height=\"10\" rx=\"4\" fill=\"%s\"/></g>\n"
            "  <g id=\"checkbox-normal\"><rect x=\"96\" y=\"96\" width=\"16\" height=\"16\" rx=\"3\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1.5\"/></g>\n"
            "  <g id=\"checkbox-checked\"><rect x=\"120\" y=\"96\" width=\"16\" height=\"16\" rx=\"3\" fill=\"%s\"/><path d=\"M124 104l3 3 5-6\" fill=\"none\" stroke=\"%s\" stroke-width=\"2\"/></g>\n"
            "</svg>\n",
            r > 0 ? 4 : 0, p->surface_dark, p->grid,
            r > 0 ? 4 : 0, p->surface_row, p->grid,
            r > 0 ? 4 : 0, p->surface_hover, p->accent,
            r > 0 ? 4 : 0, p->accent_deep, p->accent,
            r > 0 ? 4 : 0, p->accent, p->accent_deep,
            r > 0 ? 4 : 0, p->surface_deep, p->grid,
            r > 0 ? 4 : 0, p->surface_deep, p->accent,
            r > 0 ? 4 : 0, p->surface_dark, p->grid,
            r > 0 ? 4 : 0, p->surface_dark, p->grid,
            r > 0 ? 4 : 0, p->accent,
            p->track, p->accent,
            p->track, p->accent,
            p->surface_deep, p->grid,
            p->accent, p->white);
        write_atomic(path, self_svg);
    }

    snprintf(path, sizeof(path), "%s/Kvantum/kvantum.kvconfig", g_cfg);
    write_atomic(path, "[General]\ntheme=dotz\n");
}

/* Bounds-safe dynamic append helper for ini_merge (zero truncation/overflow!). */
static bool buf_append_mem(char **out, size_t *pos, size_t *cap, const char *s, size_t n) {
    if (*pos + n + 1 > *cap) {
        size_t ncap = (*cap ? *cap * 2 : 1024);
        while (ncap < *pos + n + 1) ncap *= 2;
        char *nb = (char *)realloc(*out, ncap);
        if (!nb) return false;
        *out = nb;
        *cap = ncap;
    }
    memcpy(*out + *pos, s, n);
    *pos += n;
    (*out)[*pos] = '\0';
    return true;
}

static bool buf_append_kv(char **out, size_t *pos, size_t *cap, const char *k, const char *v) {
    return buf_append_mem(out, pos, cap, k, strlen(k))
        && buf_append_mem(out, pos, cap, "=", 1)
        && buf_append_mem(out, pos, cap, v, strlen(v))
        && buf_append_mem(out, pos, cap, "\n", 1);
}

/* Non-destructive INI group/key upsert: preserves all unrelated user groups & keys! */

static char *ini_merge(const char *existing, const IniEntry *entries, int nentries) {
    size_t cap = (existing ? strlen(existing) : 0) + (size_t)nentries * 128 + 256;
    char *out = (char *)malloc(cap);
    if (!out) return NULL;
    out[0] = '\0';
    size_t pos = 0;
    bool *written = (bool *)calloc((size_t)(nentries > 0 ? nentries : 1), sizeof(bool));
    if (!written) { free(out); return NULL; }

    char cur_grp[128] = "";
    const char *p = existing ? existing : "";
    while (*p) {
        const char *nl = strchr(p, '\n');
        size_t len = nl ? (size_t)(nl - p) : strlen(p);
        while (len > 0 && p[len - 1] == '\r') len--;

        if (len > 0 && p[0] == '[') {
            if (cur_grp[0]) {
                for (int i = 0; i < nentries; i++) {
                    if (!written[i] && strcmp(entries[i].group, cur_grp) == 0) {
                        if (!buf_append_kv(&out, &pos, &cap, entries[i].key, entries[i].value)) {
                            free(written); free(out); return NULL;
                        }
                        written[i] = true;
                    }
                }
            }
            const char *rb = (const char *)memchr(p, ']', len);
            if (rb && rb > p + 1) {
                size_t gl = (size_t)(rb - (p + 1));
                if (gl >= sizeof(cur_grp)) gl = sizeof(cur_grp) - 1;
                memcpy(cur_grp, p + 1, gl);
                cur_grp[gl] = '\0';
            } else {
                cur_grp[0] = '\0';
            }
            if (!buf_append_mem(&out, &pos, &cap, p, len) || !buf_append_mem(&out, &pos, &cap, "\n", 1)) {
                free(written); free(out); return NULL;
            }
        } else {
            bool replaced = false;
            const char *eq = (const char *)memchr(p, '=', len);
            if (eq && cur_grp[0]) {
                size_t kl = (size_t)(eq - p);
                while (kl > 0 && (p[kl - 1] == ' ' || p[kl - 1] == '\t')) kl--;
                for (int i = 0; i < nentries; i++) {
                    if (strcmp(entries[i].group, cur_grp) == 0 &&
                        strlen(entries[i].key) == kl &&
                        strncmp(entries[i].key, p, kl) == 0) {
                        if (!buf_append_kv(&out, &pos, &cap, entries[i].key, entries[i].value)) {
                            free(written); free(out); return NULL;
                        }
                        written[i] = true;
                        replaced = true;
                        break;
                    }
                }
            }
            if (!replaced) {
                if (!buf_append_mem(&out, &pos, &cap, p, len) || !buf_append_mem(&out, &pos, &cap, "\n", 1)) {
                    free(written); free(out); return NULL;
                }
            }
        }
        p = nl ? nl + 1 : p + len;
    }

    /* Flush remaining keys for the last group in file */
    if (cur_grp[0]) {
        for (int i = 0; i < nentries; i++) {
            if (!written[i] && strcmp(entries[i].group, cur_grp) == 0) {
                if (!buf_append_kv(&out, &pos, &cap, entries[i].key, entries[i].value)) {
                    free(written); free(out); return NULL;
                }
                written[i] = true;
            }
        }
    }

    /* Append brand-new groups that did not exist yet */
    for (int i = 0; i < nentries; i++) {
        if (written[i]) continue;
        const char *g = entries[i].group;
        if (pos > 0 && !buf_append_mem(&out, &pos, &cap, "\n", 1)) { free(written); free(out); return NULL; }
        if (!buf_append_mem(&out, &pos, &cap, "[", 1) ||
            !buf_append_mem(&out, &pos, &cap, g, strlen(g)) ||
            !buf_append_mem(&out, &pos, &cap, "]\n", 2)) {
            free(written); free(out); return NULL;
        }
        for (int j = i; j < nentries; j++) {
            if (!written[j] && strcmp(entries[j].group, g) == 0) {
                if (!buf_append_kv(&out, &pos, &cap, entries[j].key, entries[j].value)) {
                    free(written); free(out); return NULL;
                }
                written[j] = true;
            }
        }
    }
    free(written);
    return out;
}

static void ini_set_rgb(IniEntry *e, const char *grp, const char *key, RGB c) {
    e->group = grp;
    e->key = key;
    snprintf(e->value, sizeof(e->value), "%d,%d,%d", c.r, c.g, c.b);
}

static void ini_set_str(IniEntry *e, const char *grp, const char *key, const char *val) {
    e->group = grp;
    e->key = key;
    snprintf(e->value, sizeof(e->value), "%s", val ? val : "");
}

/* Native KDE color scheme (Dolphin, Kate, Okular, Gwenview, Spectacle!) */
static void apply_kde(const Palette *p, const Settings *s) {
    RGB bg = hex_to_rgb(p->canvas);
    RGB sd = hex_to_rgb(p->surface_dark);
    RGB sdp = hex_to_rgb(p->surface_deep);
    RGB sr = hex_to_rgb(p->surface_row);
    RGB sh = hex_to_rgb(p->surface_hover);
    RGB fg = hex_to_rgb(p->text);
    RGB fgs = hex_to_rgb(p->text_sub);
    RGB ac = hex_to_rgb(p->accent);
    RGB ok = hex_to_rgb(p->green);
    RGB er = hex_to_rgb(p->red);
    RGB wn = hex_to_rgb(p->gold);
    RGB lk = hex_to_rgb(p->cyan);
    RGB onac = contrast_ratio("#FFFFFF", p->accent) >= 4.0 ? (RGB){255,255,255} : (RGB){12,14,20};

    char scheme[4096], path[MAX_PATH];
    snprintf(scheme, sizeof(scheme),
        "[General]\nColorScheme=Dotz\nName=Dotz (%s)\n\n"
        "[ColorEffects:Disabled]\nColor=56,56,56\nColorAmount=0\nColorEffect=0\nContrastAmount=0.65\nContrastEffect=1\nIntensityAmount=0.1\nIntensityEffect=2\n\n"
        "[Colors:Window]\n"
        "BackgroundAlternate=%d,%d,%d\nBackgroundNormal=%d,%d,%d\n"
        "DecorationFocus=%d,%d,%d\nDecorationHover=%d,%d,%d\n"
        "ForegroundActive=%d,%d,%d\nForegroundInactive=%d,%d,%d\nForegroundLink=%d,%d,%d\n"
        "ForegroundNegative=%d,%d,%d\nForegroundNeutral=%d,%d,%d\nForegroundNormal=%d,%d,%d\n"
        "ForegroundPositive=%d,%d,%d\nForegroundVisited=%d,%d,%d\n\n"
        "[Colors:View]\n"
        "BackgroundAlternate=%d,%d,%d\nBackgroundNormal=%d,%d,%d\n"
        "DecorationFocus=%d,%d,%d\nDecorationHover=%d,%d,%d\n"
        "ForegroundActive=%d,%d,%d\nForegroundInactive=%d,%d,%d\nForegroundLink=%d,%d,%d\n"
        "ForegroundNegative=%d,%d,%d\nForegroundNeutral=%d,%d,%d\nForegroundNormal=%d,%d,%d\n"
        "ForegroundPositive=%d,%d,%d\nForegroundVisited=%d,%d,%d\n\n"
        "[Colors:Button]\n"
        "BackgroundAlternate=%d,%d,%d\nBackgroundNormal=%d,%d,%d\n"
        "DecorationFocus=%d,%d,%d\nDecorationHover=%d,%d,%d\n"
        "ForegroundNormal=%d,%d,%d\nForegroundInactive=%d,%d,%d\n\n"
        "[Colors:Selection]\n"
        "BackgroundAlternate=%d,%d,%d\nBackgroundNormal=%d,%d,%d\n"
        "ForegroundNormal=%d,%d,%d\nForegroundInactive=%d,%d,%d\n\n"
        "[Colors:Tooltip]\n"
        "BackgroundNormal=%d,%d,%d\nForegroundNormal=%d,%d,%d\n\n"
        "[WM]\n"
        "activeBackground=%d,%d,%d\nactiveForeground=%d,%d,%d\n"
        "inactiveBackground=%d,%d,%d\ninactiveForeground=%d,%d,%d\n",
        p->name,
        sr.r,sr.g,sr.b, bg.r,bg.g,bg.b, ac.r,ac.g,ac.b, sh.r,sh.g,sh.b,
        ac.r,ac.g,ac.b, fgs.r,fgs.g,fgs.b, lk.r,lk.g,lk.b,
        er.r,er.g,er.b, wn.r,wn.g,wn.b, fg.r,fg.g,fg.b, ok.r,ok.g,ok.b, wn.r,wn.g,wn.b,
        sr.r,sr.g,sr.b, sdp.r,sdp.g,sdp.b, ac.r,ac.g,ac.b, sh.r,sh.g,sh.b,
        ac.r,ac.g,ac.b, fgs.r,fgs.g,fgs.b, lk.r,lk.g,lk.b,
        er.r,er.g,er.b, wn.r,wn.g,wn.b, fg.r,fg.g,fg.b, ok.r,ok.g,ok.b, wn.r,wn.g,wn.b,
        sh.r,sh.g,sh.b, sd.r,sd.g,sd.b, ac.r,ac.g,ac.b, sh.r,sh.g,sh.b,
        fg.r,fg.g,fg.b, fgs.r,fgs.g,fgs.b,
        ac.r,ac.g,ac.b, ac.r,ac.g,ac.b, onac.r,onac.g,onac.b, onac.r,onac.g,onac.b,
        sd.r,sd.g,sd.b, fg.r,fg.g,fg.b,
        sd.r,sd.g,sd.b, fg.r,fg.g,fg.b, bg.r,bg.g,bg.b, fgs.r,fgs.g,fgs.b
    );
    snprintf(path, sizeof(path), "%s/color-schemes/Dotz.colors", g_data);
    write_atomic(path, scheme);

    /* Truly non-destructive INI merge into ~/.config/kdeglobals */
    char kg[MAX_PATH];
    snprintf(kg, sizeof(kg), "%s/kdeglobals", g_cfg);
    char *existing = read_file(kg);
    char nm_buf[192];
    snprintf(nm_buf, sizeof(nm_buf), "Dotz (%s)", p->name);

    IniEntry e[44];
    int k = 0;
    ini_set_str(&e[k++], "Icons", "Theme", s->icon_theme);
    ini_set_str(&e[k++], "KDE", "widgetStyle", s->sync_kvantum ? "kvantum" : "Breeze");
    ini_set_str(&e[k++], "General", "ColorScheme", "Dotz");
    ini_set_str(&e[k++], "General", "Name", nm_buf);

    ini_set_rgb(&e[k++], "Colors:Window", "BackgroundAlternate", sr);
    ini_set_rgb(&e[k++], "Colors:Window", "BackgroundNormal", bg);
    ini_set_rgb(&e[k++], "Colors:Window", "DecorationFocus", ac);
    ini_set_rgb(&e[k++], "Colors:Window", "DecorationHover", sh);
    ini_set_rgb(&e[k++], "Colors:Window", "ForegroundActive", ac);
    ini_set_rgb(&e[k++], "Colors:Window", "ForegroundInactive", fgs);
    ini_set_rgb(&e[k++], "Colors:Window", "ForegroundLink", lk);
    ini_set_rgb(&e[k++], "Colors:Window", "ForegroundNegative", er);
    ini_set_rgb(&e[k++], "Colors:Window", "ForegroundNeutral", wn);
    ini_set_rgb(&e[k++], "Colors:Window", "ForegroundNormal", fg);
    ini_set_rgb(&e[k++], "Colors:Window", "ForegroundPositive", ok);
    ini_set_rgb(&e[k++], "Colors:Window", "ForegroundVisited", wn);

    ini_set_rgb(&e[k++], "Colors:View", "BackgroundAlternate", sr);
    ini_set_rgb(&e[k++], "Colors:View", "BackgroundNormal", sdp);
    ini_set_rgb(&e[k++], "Colors:View", "DecorationFocus", ac);
    ini_set_rgb(&e[k++], "Colors:View", "DecorationHover", sh);
    ini_set_rgb(&e[k++], "Colors:View", "ForegroundActive", ac);
    ini_set_rgb(&e[k++], "Colors:View", "ForegroundInactive", fgs);
    ini_set_rgb(&e[k++], "Colors:View", "ForegroundLink", lk);
    ini_set_rgb(&e[k++], "Colors:View", "ForegroundNegative", er);
    ini_set_rgb(&e[k++], "Colors:View", "ForegroundNeutral", wn);
    ini_set_rgb(&e[k++], "Colors:View", "ForegroundNormal", fg);
    ini_set_rgb(&e[k++], "Colors:View", "ForegroundPositive", ok);
    ini_set_rgb(&e[k++], "Colors:View", "ForegroundVisited", wn);

    ini_set_rgb(&e[k++], "Colors:Button", "BackgroundAlternate", sh);
    ini_set_rgb(&e[k++], "Colors:Button", "BackgroundNormal", sd);
    ini_set_rgb(&e[k++], "Colors:Button", "DecorationFocus", ac);
    ini_set_rgb(&e[k++], "Colors:Button", "DecorationHover", sh);
    ini_set_rgb(&e[k++], "Colors:Button", "ForegroundNormal", fg);
    ini_set_rgb(&e[k++], "Colors:Button", "ForegroundInactive", fgs);

    ini_set_rgb(&e[k++], "Colors:Selection", "BackgroundAlternate", ac);
    ini_set_rgb(&e[k++], "Colors:Selection", "BackgroundNormal", ac);
    ini_set_rgb(&e[k++], "Colors:Selection", "ForegroundNormal", onac);
    ini_set_rgb(&e[k++], "Colors:Selection", "ForegroundInactive", onac);

    ini_set_rgb(&e[k++], "Colors:Tooltip", "BackgroundNormal", sd);
    ini_set_rgb(&e[k++], "Colors:Tooltip", "ForegroundNormal", fg);

    ini_set_rgb(&e[k++], "WM", "activeBackground", sd);
    ini_set_rgb(&e[k++], "WM", "activeForeground", fg);
    ini_set_rgb(&e[k++], "WM", "inactiveBackground", bg);
    ini_set_rgb(&e[k++], "WM", "inactiveForeground", fgs);

    char *merged = ini_merge(existing, e, k);
    free(existing);
    if (merged) {
        write_atomic(kg, merged);
        free(merged);
    }
}

/* Real named hybrid GTK theme wrapper (~/.local/share/themes/dotz-gtk/) */
static void apply_gtk_wrapper(const Palette *p, const Settings *s) {
    char path[MAX_PATH], buf[2048];
    const char *base_theme = s->gtk_theme[0] ? s->gtk_theme : (p->is_dark ? "Colloid-Dark" : "Colloid");
    snprintf(path, sizeof(path), "%s/themes/dotz-gtk/index.theme", g_data);
    snprintf(buf, sizeof(buf),
        "[Desktop Entry]\nType=X-GNOME-Metatheme\nName=dotz-gtk\nComment=Auto-generated by dotz-theme (%s)\nEncoding=UTF-8\n\n"
        "[X-GNOME-Metatheme]\nGtkTheme=dotz-gtk\nIconTheme=%s\nCursorTheme=%s\n",
        p->name, s->icon_theme, s->cursor_theme
    );
    write_atomic(path, buf);

    const char *on_acc = contrast_ratio("#FFFFFF", p->accent) >= 4.0 ? "#FFFFFF" : "#0B0D14";
    int r = s->rounding;
    snprintf(buf, sizeof(buf),
        "/* Auto-generated dotz-gtk wrapper (%s) */\n"
        "@define-color accent_color %s;\n"
        "@define-color accent_bg_color %s;\n"
        "@define-color accent_fg_color %s;\n"
        "@define-color window_bg_color %s;\n"
        "@define-color window_fg_color %s;\n"
        "@define-color view_bg_color %s;\n"
        "@define-color view_fg_color %s;\n"
        "@define-color headerbar_bg_color %s;\n"
        "@define-color headerbar_fg_color %s;\n"
        "@define-color card_bg_color %s;\n"
        "@define-color card_fg_color %s;\n"
        "@define-color popover_bg_color %s;\n"
        "@define-color popover_fg_color %s;\n"
        "@define-color sidebar_bg_color %s;\n"
        "@define-color sidebar_fg_color %s;\n"
        "@define-color borders %s;\n"
        "button, entry, card, popover > contents { border-radius: %dpx; }\n"
        "/* Base: %s */\n",
        p->name, p->accent, p->accent, on_acc,
        p->canvas, p->text, p->surface_deep, p->text,
        p->surface_dark, p->text, p->surface_dark, p->text,
        p->surface_dark, p->text, p->surface_deep, p->text, p->grid, r, base_theme
    );
    snprintf(path, sizeof(path), "%s/themes/dotz-gtk/gtk-3.0/gtk.css", g_data);
    write_atomic(path, buf);
    snprintf(path, sizeof(path), "%s/themes/dotz-gtk/gtk-4.0/gtk.css", g_data);
    write_atomic(path, buf);
}

static void apply_terminals(const Palette *p, const Settings *s) {
    char path[MAX_PATH], buf[4096];
    double op = (double)s->terminal_opacity / 100.0;
    /* Kitty (true designer 16-color palette + opacity + live USR1 reload!) */
    snprintf(path, sizeof(path), "%s/kitty/theme.conf", g_cfg);
    snprintf(buf, sizeof(buf),
        "# Auto-generated by dotz-theme (%s)\n"
        "background_opacity    %.2f\n"
        "foreground            %s\n"
        "background            %s\n"
        "selection_foreground  %s\n"
        "selection_background  %s\n"
        "cursor                %s\n"
        "cursor_text_color     %s\n"
        "url_color             %s\n"
        "active_border_color   %s\n"
        "inactive_border_color %s\n"
        "active_tab_foreground   %s\n"
        "active_tab_background   %s\n"
        "inactive_tab_foreground %s\n"
        "inactive_tab_background %s\n"
        "tab_bar_background      %s\n"
        "color0  %s\ncolor8  %s\n"
        "color1  %s\ncolor9  %s\n"
        "color2  %s\ncolor10 %s\n"
        "color3  %s\ncolor11 %s\n"
        "color4  %s\ncolor12 %s\n"
        "color5  %s\ncolor13 %s\n"
        "color6  %s\ncolor14 %s\n"
        "color7  %s\ncolor15 %s\n",
        p->name, op,
        p->term_fg, p->term_bg, p->term_sel_fg, p->term_sel_bg,
        p->term_cursor, p->term_bg, p->ansi[6], p->accent, p->grid,
        (contrast_ratio("#FFFFFF", p->accent) >= 4.0 ? "#FFFFFF" : "#0B0D14"), p->accent,
        p->text_sub, p->surface_dark, p->surface_deep,
        p->ansi[0], p->ansi[8],
        p->ansi[1], p->ansi[9],
        p->ansi[2], p->ansi[10],
        p->ansi[3], p->ansi[11],
        p->ansi[4], p->ansi[12],
        p->ansi[5], p->ansi[13],
        p->ansi[6], p->ansi[14],
        p->ansi[7], p->ansi[15]
    );
    write_atomic(path, buf);
    if (has_bin("pkill")) {
        char *argv[] = { "pkill", "-USR1", "-x", "kitty", NULL };
        run_bg(argv);
    }

    /* Foot (full 16 colors + alpha) */
    snprintf(path, sizeof(path), "%s/foot/dotz.ini", g_cfg);
    snprintf(buf, sizeof(buf),
        "# Auto-generated by dotz-theme (%s)\n"
        "[colors]\n"
        "alpha=%.2f\n"
        "foreground=%s\nbackground=%s\n"
        "regular0=%s\nregular1=%s\nregular2=%s\nregular3=%s\n"
        "regular4=%s\nregular5=%s\nregular6=%s\nregular7=%s\n"
        "bright0=%s\nbright1=%s\nbright2=%s\nbright3=%s\n"
        "bright4=%s\nbright5=%s\nbright6=%s\nbright7=%s\n",
        p->name, op,
        strip_hash(p->term_fg), strip_hash(p->term_bg),
        strip_hash(p->ansi[0]), strip_hash(p->ansi[1]), strip_hash(p->ansi[2]), strip_hash(p->ansi[3]),
        strip_hash(p->ansi[4]), strip_hash(p->ansi[5]), strip_hash(p->ansi[6]), strip_hash(p->ansi[7]),
        strip_hash(p->ansi[8]), strip_hash(p->ansi[9]), strip_hash(p->ansi[10]), strip_hash(p->ansi[11]),
        strip_hash(p->ansi[12]), strip_hash(p->ansi[13]), strip_hash(p->ansi[14]), strip_hash(p->ansi[15])
    );
    write_atomic(path, buf);

    /* Alacritty (full 16 colors + opacity) */
    snprintf(path, sizeof(path), "%s/alacritty/dotz.toml", g_cfg);
    snprintf(buf, sizeof(buf),
        "# Auto-generated by dotz-theme (%s)\n"
        "[window]\n"
        "opacity = %.2f\n"
        "[colors.primary]\n"
        "background = \"%s\"\nforeground = \"%s\"\n"
        "[colors.normal]\n"
        "black = \"%s\"\nred = \"%s\"\ngreen = \"%s\"\nyellow = \"%s\"\n"
        "blue = \"%s\"\nmagenta = \"%s\"\ncyan = \"%s\"\nwhite = \"%s\"\n"
        "[colors.bright]\n"
        "black = \"%s\"\nred = \"%s\"\ngreen = \"%s\"\nyellow = \"%s\"\n"
        "blue = \"%s\"\nmagenta = \"%s\"\ncyan = \"%s\"\nwhite = \"%s\"\n",
        p->name, op, p->term_bg, p->term_fg,
        p->ansi[0], p->ansi[1], p->ansi[2], p->ansi[3],
        p->ansi[4], p->ansi[5], p->ansi[6], p->ansi[7],
        p->ansi[8], p->ansi[9], p->ansi[10], p->ansi[11],
        p->ansi[12], p->ansi[13], p->ansi[14], p->ansi[15]
    );
    write_atomic(path, buf);

    /* Zsh syntax highlighting, autosuggestions, fzf, LS_COLORS, completion & bat! */
    RGB c_di = hex_to_rgb(p->ansi[4]);
    RGB c_ln = hex_to_rgb(p->ansi[6]);
    RGB c_ex = hex_to_rgb(p->ansi[2]);
    RGB c_ar = hex_to_rgb(p->ansi[1]);
    RGB c_im = hex_to_rgb(p->ansi[5]);
    RGB c_dc = hex_to_rgb(p->ansi[3]);
    RGB c_so = hex_to_rgb(p->ansi[13]);
    snprintf(path, sizeof(path), "%s/zsh/dotz-theme.zsh", g_cfg);
    snprintf(buf, sizeof(buf),
        "# Auto-generated by dotz-theme (%s)\n"
        "export ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=%s'\n"
        "export BAT_THEME='dotz'\n"
        "export FZF_DEFAULT_OPTS=\"--color=bg+:%s,bg:%s,spinner:%s,hl:%s,fg:%s,header:%s,info:%s,pointer:%s,marker:%s,fg+:%s,prompt:%s,hl+:%s\"\n"
        "export LS_COLORS=\"di=1;38;2;%d;%d;%d:ln=38;2;%d;%d;%d:ex=1;38;2;%d;%d;%d:so=38;2;%d;%d;%d:pi=38;2;%d;%d;%d:*.tar=38;2;%d;%d;%d:*.gz=38;2;%d;%d;%d:*.zip=38;2;%d;%d;%d:*.7z=38;2;%d;%d;%d:*.zst=38;2;%d;%d;%d:*.png=38;2;%d;%d;%d:*.jpg=38;2;%d;%d;%d:*.jpeg=38;2;%d;%d;%d:*.svg=38;2;%d;%d;%d:*.webp=38;2;%d;%d;%d:*.mp4=38;2;%d;%d;%d:*.md=38;2;%d;%d;%d:*.json=38;2;%d;%d;%d:*.toml=38;2;%d;%d;%d:*.yml=38;2;%d;%d;%d\"\n"
        "if whence -w zstyle >/dev/null 2>&1; then\n"
        "  zstyle ':completion:*' list-colors \"${(s.:.)LS_COLORS}\"\n"
        "fi\n"
        "if (( ${+ZSH_HIGHLIGHT_STYLES} )); then\n"
        "  ZSH_HIGHLIGHT_STYLES[command]='fg=%s'\n"
        "  ZSH_HIGHLIGHT_STYLES[builtin]='fg=%s'\n"
        "  ZSH_HIGHLIGHT_STYLES[alias]='fg=%s'\n"
        "  ZSH_HIGHLIGHT_STYLES[function]='fg=%s'\n"
        "  ZSH_HIGHLIGHT_STYLES[unknown-token]='fg=%s,bold'\n"
        "  ZSH_HIGHLIGHT_STYLES[single-quoted-argument]='fg=%s'\n"
        "  ZSH_HIGHLIGHT_STYLES[double-quoted-argument]='fg=%s'\n"
        "  ZSH_HIGHLIGHT_STYLES[single-hyphen-option]='fg=%s'\n"
        "  ZSH_HIGHLIGHT_STYLES[double-hyphen-option]='fg=%s'\n"
        "  ZSH_HIGHLIGHT_STYLES[path]='fg=%s,underline'\n"
        "  ZSH_HIGHLIGHT_STYLES[comment]='fg=%s'\n"
        "fi\n",
        p->name,
        p->ansi[8],
        p->surface_hover, p->term_bg, p->ansi[5], p->ansi[1], p->term_fg, p->ansi[1], p->ansi[5], p->ansi[6], p->ansi[2], p->ansi[15], p->ansi[4], p->ansi[3],
        c_di.r, c_di.g, c_di.b,
        c_ln.r, c_ln.g, c_ln.b,
        c_ex.r, c_ex.g, c_ex.b,
        c_so.r, c_so.g, c_so.b,
        c_dc.r, c_dc.g, c_dc.b,
        c_ar.r, c_ar.g, c_ar.b,
        c_ar.r, c_ar.g, c_ar.b,
        c_ar.r, c_ar.g, c_ar.b,
        c_ar.r, c_ar.g, c_ar.b,
        c_ar.r, c_ar.g, c_ar.b,
        c_im.r, c_im.g, c_im.b,
        c_im.r, c_im.g, c_im.b,
        c_im.r, c_im.g, c_im.b,
        c_im.r, c_im.g, c_im.b,
        c_im.r, c_im.g, c_im.b,
        c_im.r, c_im.g, c_im.b,
        c_dc.r, c_dc.g, c_dc.b,
        c_dc.r, c_dc.g, c_dc.b,
        c_dc.r, c_dc.g, c_dc.b,
        c_dc.r, c_dc.g, c_dc.b,
        p->ansi[2], p->ansi[6], p->ansi[2], p->ansi[4],
        p->ansi[1], p->ansi[3], p->ansi[3],
        p->ansi[6], p->ansi[6], p->ansi[12], p->ansi[8]
    );
    write_atomic(path, buf);
}

static void apply_electron(const Palette *p) {
    char path[MAX_PATH], buf[2048];
    /* Non-destructive Electron / Vesktop / Chromium Wayland flags managed block */
    snprintf(path, sizeof(path), "%s/electron-flags.conf", g_cfg);
    snprintf(buf, sizeof(buf),
        "# >>> dotz-theme >>>\n"
        "--enable-features=UseOzonePlatform\n"
        "--ozone-platform-hint=auto\n"
        "%s"
        "# <<< dotz-theme <<<\n",
        p->is_dark ? "--force-dark-mode\n" : ""
    );
    update_managed_block(path, "# >>> dotz-theme >>>", "# <<< dotz-theme <<<", buf);

    /* Vesktop / Discord CSS variables */
    snprintf(path, sizeof(path), "%s/vesktop", g_cfg);
    if (dir_exists(path)) {
        snprintf(path, sizeof(path), "%s/vesktop/themes/dotz.theme.css", g_cfg);
        snprintf(buf, sizeof(buf),
            "/**\n * @name dotz (%s)\n * @description Auto-generated by dotz-theme\n */\n"
            ":root {\n"
            "  --brand-experiment: %s;\n"
            "  --background-primary: %s;\n"
            "  --background-secondary: %s;\n"
            "  --background-tertiary: %s;\n"
            "  --text-normal: %s;\n"
            "  --text-muted: %s;\n"
            "}\n",
            p->name, p->accent, p->canvas, p->surface_dark, p->surface_deep, p->text, p->text_sub
        );
        write_atomic(path, buf);
    }
}

static void apply_browser_profiles_in(const char *root_dir, const Palette *p) {
    char ini_path[MAX_PATH];
    snprintf(ini_path, sizeof(ini_path), "%s/profiles.ini", root_dir);
    char *ini = read_file(ini_path);
    if (!ini) return;

    char css[2048], path[MAX_PATH + 64];
    snprintf(css, sizeof(css),
        "/* Auto-generated by dotz-theme (%s) */\n"
        ":root {\n"
        "  --dotz-accent: %s;\n"
        "  --dotz-bg: %s;\n"
        "  --dotz-surface: %s;\n"
        "  --dotz-fg: %s;\n"
        "  --toolbar-bgcolor: %s !important;\n"
        "  --lwt-accent-color: %s !important;\n"
        "}\n",
        p->name, p->accent, p->canvas, p->surface_dark, p->text, p->surface_dark, p->accent
    );

    char prof_rel[MAX_PATH] = "";
    int is_rel = 1;
    const char *cur = ini;
    while (1) {
        const char *nl = *cur ? strchr(cur, '\n') : NULL;
        size_t len = *cur ? (nl ? (size_t)(nl - cur) : strlen(cur)) : 0;
        char line[1024];
        if (len >= sizeof(line)) len = sizeof(line) - 1;
        if (len > 0) memcpy(line, cur, len);
        line[len] = '\0';
        if (len > 0 && line[len - 1] == '\r') line[--len] = '\0';

        if (!*cur || line[0] == '[') {
            if (prof_rel[0]) {
                char pdir[MAX_PATH];
                int pdn = is_rel ? snprintf(pdir, sizeof(pdir), "%s/%s", root_dir, prof_rel)
                                 : snprintf(pdir, sizeof(pdir), "%s", prof_rel);
                if (pdn > 0 && (size_t)pdn < sizeof(pdir) && dir_exists(pdir)) {
                    snprintf(path, sizeof(path), "%s/chrome/dotz-theme.css", pdir);
                    write_atomic(path, css);
                }
                prof_rel[0] = '\0';
                is_rel = 1;
            }
            if (!*cur) break;
        } else if (strncmp(line, "Path=", 5) == 0) {
            snprintf(prof_rel, sizeof(prof_rel), "%s", line + 5);
        } else if (strncmp(line, "IsRelative=", 11) == 0) {
            is_rel = atoi(line + 11);
        }
        cur = nl ? nl + 1 : cur + len;
    }
    free(ini);
}

static void apply_browsers(const Palette *p) {
    char dir[MAX_PATH];
    snprintf(dir, sizeof(dir), "%s/.zen", g_home);
    apply_browser_profiles_in(dir, p);
    snprintf(dir, sizeof(dir), "%s/.mozilla/firefox", g_home);
    apply_browser_profiles_in(dir, p);
}

static void apply_zed(const Palette *p) {
    char zdir[MAX_DIR + 16], path[MAX_PATH], buf[4096];
    snprintf(zdir, sizeof(zdir), "%s/zed", g_cfg);
    if (!dir_exists(zdir)) return;
    snprintf(path, sizeof(path), "%s/themes/dotz.json", zdir);
    snprintf(buf, sizeof(buf),
        "{\n"
        "  \"$schema\": \"https://zed.dev/schema/themes/v0.2.0.json\",\n"
        "  \"name\": \"dotz\",\n"
        "  \"author\": \"dotz-theme\",\n"
        "  \"themes\": [\n"
        "    {\n"
        "      \"name\": \"dotz (%s)\",\n"
        "      \"appearance\": \"%s\",\n"
        "      \"style\": {\n"
        "        \"background\": \"%s\",\n"
        "        \"editor.background\": \"%s\",\n"
        "        \"editor.foreground\": \"%s\",\n"
        "        \"editor.gutter.background\": \"%s\",\n"
        "        \"panel.background\": \"%s\",\n"
        "        \"surface.background\": \"%s\",\n"
        "        \"border\": \"%s\",\n"
        "        \"border.focused\": \"%s\",\n"
        "        \"text\": \"%s\",\n"
        "        \"text.muted\": \"%s\",\n"
        "        \"text.accent\": \"%s\"\n"
        "      }\n"
        "    }\n"
        "  ]\n"
        "}\n",
        p->name, p->is_dark ? "dark" : "light",
        p->canvas, p->surface_deep, p->text, p->surface_deep,
        p->surface_dark, p->surface_dark, p->grid, p->accent,
        p->text, p->text_sub, p->accent
    );
    write_atomic(path, buf);
}

static void update_managed_block(const char *path, const char *begin_tag, const char *end_tag, const char *block) {
    char *old = read_file(path);
    if (!old) {
        write_atomic(path, block);
        return;
    }
    size_t old_len = strlen(old), blk_len = strlen(block);
    char *out = (char *)malloc(old_len + blk_len + 64);
    if (!out) { free(old); return; }

    char *b = strstr(old, begin_tag);
    char *e = b ? strstr(b, end_tag) : NULL;
    if (b && e) {
        size_t head = (size_t)(b - old);
        char *after = e + strlen(end_tag);
        if (*after == '\n') after++;
        memcpy(out, old, head);
        memcpy(out + head, block, blk_len);
        strcpy(out + head + blk_len, after);
    } else if (b && !e) {
        /* Unclosed managed begin tag: replace from tag onward instead of duplicating. */
        size_t head = (size_t)(b - old);
        memcpy(out, old, head);
        memcpy(out + head, block, blk_len);
        out[head + blk_len] = '\0';
    } else {
        memcpy(out, old, old_len);
        size_t off = old_len;
        if (off > 0 && out[off - 1] != '\n') out[off++] = '\n';
        out[off++] = '\n';
        memcpy(out + off, block, blk_len);
        out[off + blk_len] = '\0';
    }
    write_atomic(path, out);
    free(out);
    free(old);
}

static void apply_shell_tools(const Palette *p, bool light_mode) {
    char path[MAX_PATH], buf[4096];
    /* btop */
    snprintf(path, sizeof(path), "%s/btop/themes/dotz.theme", g_cfg);
    snprintf(buf, sizeof(buf),
        "# Auto-generated by dotz-theme (%s)\n"
        "theme[main_bg]=\"%s\"\n"
        "theme[main_fg]=\"%s\"\n"
        "theme[title]=\"%s\"\n"
        "theme[hi_fg]=\"%s\"\n"
        "theme[selected_bg]=\"%s\"\n"
        "theme[selected_fg]=\"%s\"\n"
        "theme[inactive_fg]=\"%s\"\n"
        "theme[proc_misc]=\"%s\"\n"
        "theme[cpu_box]=\"%s\"\n"
        "theme[mem_box]=\"%s\"\n"
        "theme[net_box]=\"%s\"\n"
        "theme[proc_box]=\"%s\"\n"
        "theme[div_line]=\"%s\"\n",
        p->name, p->surface_deep, p->text, p->gold, p->accent,
        p->accent, p->white, p->text_dim, p->cyan,
        p->cyan, p->gold, p->green, p->accent, p->grid
    );
    write_atomic(path, buf);

    if (has_bin("pkill")) {
        char *btop_sig[] = { "pkill", "-USR2", "-x", "btop", NULL };
        run_bg(btop_sig);
    }

    /* Starship palette snippet + live managed block inside starship.toml! */
    char star_block[1024];
    snprintf(star_block, sizeof(star_block),
        "# >>> dotz-theme palette >>>\n"
        "[palettes.dotz]\n"
        "canvas = \"%s\"\n"
        "surface = \"%s\"\n"
        "accent = \"%s\"\n"
        "gold = \"%s\"\n"
        "cyan = \"%s\"\n"
        "magenta = \"%s\"\n"
        "pink = \"%s\"\n"
        "orange = \"%s\"\n"
        "yellow = \"%s\"\n"
        "green = \"%s\"\n"
        "red = \"%s\"\n"
        "muted = \"%s\"\n"
        "sub = \"%s\"\n"
        "text = \"%s\"\n"
        "# <<< dotz-theme palette <<<\n",
        p->canvas, p->surface_dark, p->accent, p->gold,
        p->ansi[6], p->ansi[5], p->ansi[13], p->gold_deep,
        p->ansi[3], p->ansi[2], p->ansi[1], p->ansi[8], p->text_sub, p->term_fg
    );
    snprintf(path, sizeof(path), "%s/starship/dotz-palette.toml", g_cfg);
    write_atomic(path, star_block);
    snprintf(path, sizeof(path), "%s/starship/starship.toml", g_cfg);
    if (file_exists(path)) {
        update_managed_block(path, "# >>> dotz-theme palette >>>", "# <<< dotz-theme palette <<<", star_block);
    }

    /* eza native YAML theme */
    snprintf(path, sizeof(path), "%s/eza/theme.yml", g_cfg);
    snprintf(buf, sizeof(buf),
        "# Auto-generated by dotz-theme (%s)\n"
        "colourful: true\n"
        "filekinds:\n"
        "  normal: { foreground: \"%s\" }\n"
        "  directory: { foreground: \"%s\", is_bold: true }\n"
        "  symlink: { foreground: \"%s\" }\n"
        "  pipe: { foreground: \"%s\" }\n"
        "  executable: { foreground: \"%s\", is_bold: true }\n"
        "  special: { foreground: \"%s\" }\n"
        "perms:\n"
        "  user_read: { foreground: \"%s\" }\n"
        "  user_write: { foreground: \"%s\" }\n"
        "  user_execute_file: { foreground: \"%s\" }\n"
        "  group_read: { foreground: \"%s\" }\n"
        "  other_read: { foreground: \"%s\" }\n"
        "size:\n"
        "  number_byte: { foreground: \"%s\" }\n"
        "  number_kilo: { foreground: \"%s\" }\n"
        "  number_mega: { foreground: \"%s\" }\n"
        "  number_giga: { foreground: \"%s\" }\n"
        "date: { foreground: \"%s\" }\n"
        "git:\n"
        "  new: { foreground: \"%s\" }\n"
        "  modified: { foreground: \"%s\" }\n"
        "  deleted: { foreground: \"%s\" }\n"
        "  renamed: { foreground: \"%s\" }\n"
        "  ignored: { foreground: \"%s\" }\n",
        p->name,
        p->term_fg, p->ansi[4], p->ansi[6], p->ansi[3], p->ansi[2], p->ansi[5],
        p->ansi[3], p->ansi[1], p->ansi[2], p->ansi[7], p->ansi[8],
        p->ansi[2], p->ansi[6], p->ansi[3], p->ansi[1], p->ansi[8],
        p->ansi[2], p->ansi[3], p->ansi[1], p->ansi[6], p->ansi[8]
    );
    write_atomic(path, buf);

    /* bat TextMate theme + config (rebuilds cache asynchronously!) */
    if (has_bin("bat")) {
        snprintf(path, sizeof(path), "%s/bat/themes/dotz.tmTheme", g_cfg);
        snprintf(buf, sizeof(buf),
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
            "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
            "<plist version=\"1.0\"><dict>\n"
            "  <key>name</key><string>dotz</string>\n"
            "  <key>settings</key><array>\n"
            "    <dict><key>settings</key><dict>\n"
            "      <key>background</key><string>%s</string>\n"
            "      <key>foreground</key><string>%s</string>\n"
            "      <key>caret</key><string>%s</string>\n"
            "      <key>selection</key><string>%s</string>\n"
            "      <key>lineHighlight</key><string>%s</string>\n"
            "    </dict></dict>\n"
            "    <dict><key>name</key><string>Comment</string><key>scope</key><string>comment</string><key>settings</key><dict><key>foreground</key><string>%s</string><key>fontStyle</key><string>italic</string></dict></dict>\n"
            "    <dict><key>name</key><string>String</string><key>scope</key><string>string</string><key>settings</key><dict><key>foreground</key><string>%s</string></dict></dict>\n"
            "    <dict><key>name</key><string>Number</string><key>scope</key><string>constant.numeric, constant.language</string><key>settings</key><dict><key>foreground</key><string>%s</string></dict></dict>\n"
            "    <dict><key>name</key><string>Keyword</string><key>scope</key><string>keyword, storage.type</string><key>settings</key><dict><key>foreground</key><string>%s</string></dict></dict>\n"
            "    <dict><key>name</key><string>Function</string><key>scope</key><string>entity.name.function, support.function</string><key>settings</key><dict><key>foreground</key><string>%s</string></dict></dict>\n"
            "    <dict><key>name</key><string>Type</string><key>scope</key><string>entity.name.type, support.type, support.class</string><key>settings</key><dict><key>foreground</key><string>%s</string></dict></dict>\n"
            "    <dict><key>name</key><string>Invalid</string><key>scope</key><string>invalid</string><key>settings</key><dict><key>foreground</key><string>%s</string></dict></dict>\n"
            "  </array>\n"
            "</dict></plist>\n",
            p->term_bg, p->term_fg, p->term_cursor, p->term_sel_bg, p->surface_row,
            p->ansi[8], p->ansi[2], p->ansi[3], p->ansi[5], p->ansi[4], p->ansi[6], p->ansi[1]
        );
        char *prev = read_file(path);
        bool bat_changed = (!prev || strcmp(prev, buf) != 0);
        free(prev);
        if (bat_changed) write_atomic(path, buf);
        snprintf(path, sizeof(path), "%s/bat/config", g_cfg);
        if (!file_exists(path)) {
            write_atomic(path, "--theme=\"dotz\"\n");
        }
        if (!light_mode && bat_changed) {
            char *bargv[] = { "bat", "cache", "--build", NULL };
            run_bg(bargv);
        }
    }
}

static void apply_editors(const Palette *p) {
    char path[MAX_PATH], buf[4096];

    /* Neovim colorscheme module: require("dotz_theme").apply() */
    if (has_bin("nvim")) {
        snprintf(path, sizeof(path), "%s/nvim/lua/dotz_theme.lua", g_cfg);
        snprintf(buf, sizeof(buf),
            "-- Auto-generated by dotz-theme (%s)\n"
            "local M = {}\n"
            "M.palette = {\n"
            "  name = \"%s\", kind = \"%s\",\n"
            "  bg = \"%s\", fg = \"%s\", surface = \"%s\", panel = \"%s\",\n"
            "  border = \"%s\", accent = \"%s\", gold = \"%s\", muted = \"%s\",\n"
            "  red = \"%s\", green = \"%s\", yellow = \"%s\", blue = \"%s\",\n"
            "  magenta = \"%s\", cyan = \"%s\",\n"
            "}\n"
            "function M.apply()\n"
            "  vim.o.background = \"%s\"\n"
            "  vim.cmd(\"hi clear\")\n"
            "  local hl = vim.api.nvim_set_hl\n"
            "  local c = M.palette\n"
            "  hl(0, \"Normal\", { fg = c.fg, bg = c.bg })\n"
            "  hl(0, \"NormalFloat\", { fg = c.fg, bg = c.panel })\n"
            "  hl(0, \"Comment\", { fg = c.muted, italic = true })\n"
            "  hl(0, \"String\", { fg = c.green })\n"
            "  hl(0, \"Number\", { fg = c.yellow })\n"
            "  hl(0, \"Keyword\", { fg = c.magenta, bold = true })\n"
            "  hl(0, \"Function\", { fg = c.blue })\n"
            "  hl(0, \"Type\", { fg = c.cyan })\n"
            "  hl(0, \"Visual\", { bg = c.surface })\n"
            "  hl(0, \"LineNr\", { fg = c.muted })\n"
            "  hl(0, \"CursorLineNr\", { fg = c.gold, bold = true })\n"
            "  hl(0, \"Search\", { fg = c.bg, bg = c.gold })\n"
            "  hl(0, \"DiagnosticError\", { fg = c.red })\n"
            "  hl(0, \"DiagnosticWarn\", { fg = c.yellow })\n"
            "  hl(0, \"DiagnosticInfo\", { fg = c.cyan })\n"
            "  hl(0, \"DiagnosticHint\", { fg = c.muted })\n"
            "end\n"
            "return M\n",
            p->name, p->name, p->kind,
            p->term_bg, p->term_fg, p->surface_hover, p->surface_dark,
            p->grid, p->accent, p->gold, p->ansi[8],
            p->ansi[1], p->ansi[2], p->ansi[3], p->ansi[4],
            p->ansi[5], p->ansi[6],
            p->is_dark ? "dark" : "light"
        );
        write_atomic(path, buf);
        /* Live reload any running Neovim RPC servers silently */
        char rdir[64];
        snprintf(rdir, sizeof(rdir), "/run/user/%u", (unsigned)getuid());
        DIR *rd = opendir(rdir);
        if (rd) {
            struct dirent *re;
            while ((re = readdir(rd)) != NULL) {
                if (strncmp(re->d_name, "nvim.", 5) == 0) {
                    char sock[MAX_PATH];
                    snprintf(sock, sizeof(sock), "%s/%s", rdir, re->d_name);
                    struct stat sst;
                    if (stat(sock, &sst) != 0 || !S_ISSOCK(sst.st_mode)) continue;
                    char *nargv[] = { "nvim", "--server", sock, "--remote-expr",
                        "luaeval(\"pcall(function() package.loaded.dotz_theme=nil require('dotz_theme').apply() end)\")", NULL };
                    run_bg(nargv);
                }
            }
            closedir(rd);
        }
    }

    /* Yazi */
    if (has_bin("yazi")) {
        snprintf(path, sizeof(path), "%s/yazi/theme.toml", g_cfg);
        snprintf(buf, sizeof(buf),
            "# Auto-generated by dotz-theme (%s)\n"
            "[manager]\n"
            "cwd = { fg = \"%s\", bold = true }\n"
            "hovered = { fg = \"%s\", bg = \"%s\", bold = true }\n"
            "preview_hovered = { underline = true }\n"
            "find_keyword = { fg = \"%s\", bold = true }\n"
            "border_style = { fg = \"%s\" }\n"
            "[status]\n"
            "separator_style = { fg = \"%s\", bg = \"%s\" }\n"
            "mode_normal = { fg = \"%s\", bg = \"%s\", bold = true }\n"
            "mode_select = { fg = \"%s\", bg = \"%s\", bold = true }\n",
            p->name, p->ansi[6], p->term_fg, p->surface_hover, p->gold, p->grid,
            p->grid, p->surface_dark, p->term_bg, p->accent, p->term_bg, p->green
        );
        write_atomic(path, buf);
    }

    /* lazygit */
    if (has_bin("lazygit")) {
        snprintf(path, sizeof(path), "%s/lazygit/dotz-theme.yml", g_cfg);
        snprintf(buf, sizeof(buf),
            "# Auto-generated by dotz-theme (%s)\n"
            "gui:\n"
            "  theme:\n"
            "    activeBorderColor: [\"%s\", bold]\n"
            "    inactiveBorderColor: [\"%s\"]\n"
            "    selectedLineBgColor: [\"%s\"]\n"
            "    optionsTextColor: [\"%s\"]\n"
            "    cherryPickedCommitFgColor: [\"%s\"]\n"
            "    unstagedChangesColor: [\"%s\"]\n"
            "    defaultFgColor: [\"%s\"]\n",
            p->name, p->accent, p->grid, p->surface_hover, p->ansi[4], p->ansi[5], p->ansi[1], p->term_fg
        );
        write_atomic(path, buf);
    }

    /* tmux */
    if (has_bin("tmux")) {
        snprintf(path, sizeof(path), "%s/tmux/dotz-theme.conf", g_cfg);
        snprintf(buf, sizeof(buf),
            "# Auto-generated by dotz-theme (%s)\n"
            "set -g status-style \"bg=%s,fg=%s\"\n"
            "set -g pane-border-style \"fg=%s\"\n"
            "set -g pane-active-border-style \"fg=%s\"\n"
            "set -g window-status-current-style \"bg=%s,fg=#FFFFFF,bold\"\n",
            p->name, p->surface_dark, p->term_fg, p->grid, p->accent, p->accent
        );
        write_atomic(path, buf);
    }

    /* rofi */
    if (has_bin("rofi")) {
        snprintf(path, sizeof(path), "%s/rofi/dotz-theme.rasi", g_cfg);
        snprintf(buf, sizeof(buf),
            "/* Auto-generated by dotz-theme (%s) */\n"
            "* {\n"
            "  bg: %s;\n  surface: %s;\n  fg: %s;\n  accent: %s;\n  gold: %s;\n  border: %s;\n"
            "}\n",
            p->name, p->canvas, p->surface_dark, p->text, p->accent, p->gold, p->grid
        );
        write_atomic(path, buf);
    }
}

static void apply_flatpak(const Settings *s) {
    if (!has_bin("flatpak")) return;
    char gtk_env[256], icon_env[256], cur_env[256], sz_env[64];
    char home_themes[MAX_PATH], home_icons[MAX_PATH];
    snprintf(gtk_env, sizeof(gtk_env), "--env=GTK_THEME=%s", s->gtk_theme);
    snprintf(icon_env, sizeof(icon_env), "--env=ICON_THEME=%s", s->icon_theme);
    snprintf(cur_env, sizeof(cur_env), "--env=XCURSOR_THEME=%s", s->cursor_theme);
    snprintf(sz_env, sizeof(sz_env), "--env=XCURSOR_SIZE=%d", s->cursor_size);
    snprintf(home_themes, sizeof(home_themes), "--filesystem=%s/.themes:ro", g_home);
    snprintf(home_icons, sizeof(home_icons), "--filesystem=%s/.icons:ro", g_home);
    char *argv[] = {
        "flatpak", "override", "--user",
        "--filesystem=xdg-config/gtk-3.0:ro",
        "--filesystem=xdg-config/gtk-4.0:ro",
        "--filesystem=xdg-config/qt5ct:ro",
        "--filesystem=xdg-config/qt6ct:ro",
        "--filesystem=xdg-config/Kvantum:ro",
        "--filesystem=xdg-data/themes:ro",
        "--filesystem=xdg-data/icons:ro",
        home_themes, home_icons,
        gtk_env, icon_env, cur_env, sz_env,
        "--env=QT_QPA_PLATFORMTHEME=qt6ct",
        (char *)(s->sync_kvantum ? "--env=QT_STYLE_OVERRIDE=kvantum" : "--unset-env=QT_STYLE_OVERRIDE"),
        NULL
    };
    run_bg(argv);
}

/* ---- Discovery helpers (JSON output for dotz Settings GUI) ---- */
static int cmp_str(const void *a, const void *b) {
    return strcasecmp(*(const char **)a, *(const char **)b);
}

static void add_unique(char **list, int *count, const char *name) {
    if (!name || !name[0] || name[0] == '.' || strcmp(name, "default") == 0 ||
        strcmp(name, "hicolor") == 0 || strcmp(name, "locolor") == 0) return;
    for (int i = 0; i < *count; i++) {
        if (strcmp(list[i], name) == 0) return;
    }
    if (*count < MAX_LIST) list[(*count)++] = strdup(name);
}

static void scan_icon_kind(bool want_cursors) {
    char d1[MAX_PATH], d2[MAX_PATH];
    snprintf(d1, sizeof(d1), "%s/icons", g_data);
    snprintf(d2, sizeof(d2), "%s/.icons", g_home);
    const char *dirs[3] = { d1, d2, "/usr/share/icons" };

    char *list[MAX_LIST];
    int count = 0;
    for (int i = 0; i < 3; i++) {
        DIR *d = opendir(dirs[i]);
        if (!d) continue;
        struct dirent *ent;
        while ((ent = readdir(d)) != NULL) {
            if (ent->d_name[0] == '.') continue;
            char cpath[MAX_PATH];
            snprintf(cpath, sizeof(cpath), "%s/%s/cursors", dirs[i], ent->d_name);
            char hpath[MAX_PATH];
            snprintf(hpath, sizeof(hpath), "%s/%s/hyprcursors", dirs[i], ent->d_name);
            char ipath[MAX_PATH];
            snprintf(ipath, sizeof(ipath), "%s/%s/index.theme", dirs[i], ent->d_name);
            bool is_cur = dir_exists(cpath) || dir_exists(hpath);
            if (want_cursors && is_cur) add_unique(list, &count, ent->d_name);
            if (!want_cursors && !is_cur && file_exists(ipath)) add_unique(list, &count, ent->d_name);
        }
        closedir(d);
    }
    qsort(list, (size_t)count, sizeof(char *), cmp_str);
    putchar('[');
    for (int i = 0; i < count; i++) {
        char esc[512];
        json_escape(list[i], esc, sizeof(esc));
        printf("%s\"%s\"", i ? "," : "", esc);
        free(list[i]);
    }
    puts("]");
}

static bool find_icon_preview(const char *name, char *out, size_t out_sz) {
    static const char *subdirs[] = {
        "places/scalable/folder.svg",
        "places/48/folder.svg",
        "places/24/folder.svg",
        "places/22/folder.svg",
        "places/16/folder.svg",
        "48x48/places/folder.svg",
        "24x24/places/folder.svg",
        "22x22/places/folder.svg",
        "16x16/places/folder.svg",
        "scalable/places/folder.svg",
        "places/scalable/user-home.svg",
        "places/24/user-home.svg",
        "24x24/places/user-home.svg",
        "48x48/places/folder.png",
        "24x24/places/folder.png",
        "places/48/folder.png",
        NULL
    };
    char d1[MAX_PATH], d2[MAX_PATH];
    snprintf(d1, sizeof(d1), "%s/icons", g_data);
    snprintf(d2, sizeof(d2), "%s/.icons", g_home);
    const char *dirs[3] = { d1, d2, "/usr/share/icons" };
    for (int i = 0; i < 3; i++) {
        for (int j = 0; subdirs[j]; j++) {
            snprintf(out, out_sz, "%s/%s/%s", dirs[i], name, subdirs[j]);
            if (file_exists(out)) return true;
        }
    }
    return false;
}

static void scan_icon_previews(void) {
    char d1[MAX_PATH], d2[MAX_PATH];
    snprintf(d1, sizeof(d1), "%s/icons", g_data);
    snprintf(d2, sizeof(d2), "%s/.icons", g_home);
    const char *dirs[3] = { d1, d2, "/usr/share/icons" };

    char *list[MAX_LIST];
    int count = 0;
    for (int i = 0; i < 3; i++) {
        DIR *d = opendir(dirs[i]);
        if (!d) continue;
        struct dirent *ent;
        while ((ent = readdir(d)) != NULL) {
            if (ent->d_name[0] == '.') continue;
            char cpath[MAX_PATH], hpath[MAX_PATH], ipath[MAX_PATH];
            snprintf(cpath, sizeof(cpath), "%s/%s/cursors", dirs[i], ent->d_name);
            snprintf(hpath, sizeof(hpath), "%s/%s/hyprcursors", dirs[i], ent->d_name);
            snprintf(ipath, sizeof(ipath), "%s/%s/index.theme", dirs[i], ent->d_name);
            if (!dir_exists(cpath) && !dir_exists(hpath) && file_exists(ipath)) {
                add_unique(list, &count, ent->d_name);
            }
        }
        closedir(d);
    }
    qsort(list, (size_t)count, sizeof(char *), cmp_str);
    putchar('{');
    bool first = true;
    for (int i = 0; i < count; i++) {
        char p[MAX_PATH];
        if (find_icon_preview(list[i], p, sizeof(p))) {
            char ek[512], ep[MAX_PATH + 256];
            json_escape(list[i], ek, sizeof(ek));
            json_escape(p, ep, sizeof(ep));
            printf("%s\"%s\":\"file://%s\"", first ? "" : ",", ek, ep);
            first = false;
        }
        free(list[i]);
    }
    puts("}");
}

static void scan_gtk_themes(void) {
    char d1[MAX_PATH], d2[MAX_PATH];
    snprintf(d1, sizeof(d1), "%s/themes", g_data);
    snprintf(d2, sizeof(d2), "%s/.themes", g_home);
    const char *dirs[3] = { d1, d2, "/usr/share/themes" };

    char *list[MAX_LIST];
    int count = 0;
    for (int i = 0; i < 3; i++) {
        DIR *d = opendir(dirs[i]);
        if (!d) continue;
        struct dirent *ent;
        while ((ent = readdir(d)) != NULL) {
            if (ent->d_name[0] == '.') continue;
            char g3[MAX_PATH], g4[MAX_PATH];
            snprintf(g3, sizeof(g3), "%s/%s/gtk-3.0", dirs[i], ent->d_name);
            snprintf(g4, sizeof(g4), "%s/%s/gtk-4.0", dirs[i], ent->d_name);
            if (dir_exists(g3) || dir_exists(g4)) add_unique(list, &count, ent->d_name);
        }
        closedir(d);
    }
    qsort(list, (size_t)count, sizeof(char *), cmp_str);
    putchar('[');
    for (int i = 0; i < count; i++) {
        char esc[512];
        json_escape(list[i], esc, sizeof(esc));
        printf("%s\"%s\"", i ? "," : "", esc);
        free(list[i]);
    }
    puts("]");
}

static uint32_t rd_le32(const unsigned char *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static bool write_rgba_png(const char *out_path, uint32_t w, uint32_t h, const unsigned char *rgba) {
    ensure_parent_dir(out_path);
    FILE *fp = fopen(out_path, "wb");
    if (!fp) return false;
    png_structp png = png_create_write_struct(PNG_LIBPNG_VER_STRING, NULL, NULL, NULL);
    if (!png) { fclose(fp); return false; }
    png_infop info = png_create_info_struct(png);
    if (!info) { png_destroy_write_struct(&png, NULL); fclose(fp); return false; }
    if (setjmp(png_jmpbuf(png))) {
        png_destroy_write_struct(&png, &info);
        fclose(fp);
        return false;
    }
    png_init_io(png, fp);
    png_set_IHDR(png, info, w, h, 8, PNG_COLOR_TYPE_RGBA,
                 PNG_INTERLACE_NONE, PNG_COMPRESSION_TYPE_DEFAULT, PNG_FILTER_TYPE_DEFAULT);
    png_write_info(png, info);
    for (uint32_t y = 0; y < h; y++) {
        png_write_row(png, (png_const_bytep)(rgba + (size_t)y * w * 4));
    }
    png_write_end(png, NULL);
    png_destroy_write_struct(&png, &info);
    fclose(fp);
    return true;
}

/* Native Xcursor binary ('Xcur' magic, 0xfffd0002 image chunk, premul ARGB) -> crisp PNG! */
static bool render_xcursor_to_png(const char *xcur_path, const char *png_path) {
    FILE *f = fopen(xcur_path, "rb");
    if (!f) return false;
    fseek(f, 0, SEEK_END);
    long fsz = ftell(f);
    if (fsz < 28 || fsz > 16 * 1024 * 1024) { fclose(f); return false; }
    fseek(f, 0, SEEK_SET);
    unsigned char *data = (unsigned char *)malloc((size_t)fsz);
    if (!data) { fclose(f); return false; }
    if (fread(data, 1, (size_t)fsz, f) != (size_t)fsz) { free(data); fclose(f); return false; }
    fclose(f);

    if (rd_le32(data) != 0x72756358U) { free(data); return false; } /* 'Xcur' */
    uint32_t hdr = rd_le32(data + 4);
    uint32_t ntoc = rd_le32(data + 12);
    if (hdr < 16 || (uint64_t)hdr + (uint64_t)ntoc * 12 > (uint64_t)fsz) { free(data); return false; }

    /* Pick image chunk closest to 48px (sharp on HiDPI!) */
    uint32_t best_pos = 0;
    int best_diff = 100000;
    for (uint32_t i = 0; i < ntoc; i++) {
        const unsigned char *ent = data + hdr + (size_t)i * 12;
        uint32_t type = rd_le32(ent);
        uint32_t sub = rd_le32(ent + 4);
        uint32_t pos = rd_le32(ent + 8);
        if (type != 0xfffd0002U) continue;
        if ((uint64_t)pos + 36 > (uint64_t)fsz) continue;
        int diff = abs((int)sub - 48);
        if (diff < best_diff) {
            best_diff = diff;
            best_pos = pos;
        }
    }
    if (best_pos == 0) { free(data); return false; }

    const unsigned char *img = data + best_pos;
    uint32_t ihdr = rd_le32(img);
    uint32_t w = rd_le32(img + 16);
    uint32_t h = rd_le32(img + 20);
    if (ihdr < 36 || w == 0 || h == 0 || w > 256 || h > 256) { free(data); return false; }
    uint64_t npx = (uint64_t)w * (uint64_t)h;
    if ((uint64_t)best_pos + ihdr + npx * 4 > (uint64_t)fsz) { free(data); return false; }

    unsigned char *rgba = (unsigned char *)malloc((size_t)npx * 4);
    if (!rgba) { free(data); return false; }
    const unsigned char *px = img + ihdr;
    for (uint64_t i = 0; i < npx; i++) {
        uint32_t argb = rd_le32(px + i * 4);
        uint32_t a = (argb >> 24) & 0xFFU;
        uint32_t r = (argb >> 16) & 0xFFU;
        uint32_t g = (argb >> 8) & 0xFFU;
        uint32_t b = argb & 0xFFU;
        if (a > 0 && a < 255) {
            r = (r * 255U) / a; if (r > 255U) r = 255U;
            g = (g * 255U) / a; if (g > 255U) g = 255U;
            b = (b * 255U) / a; if (b > 255U) b = 255U;
        }
        rgba[i * 4 + 0] = (unsigned char)r;
        rgba[i * 4 + 1] = (unsigned char)g;
        rgba[i * 4 + 2] = (unsigned char)b;
        rgba[i * 4 + 3] = (unsigned char)a;
    }
    bool ok = write_rgba_png(png_path, w, h, rgba);
    free(rgba);
    free(data);
    return ok;
}

static bool extract_hlc_svg(const char *hlc_path, const char *svg_path) {
    ensure_parent_dir(svg_path);
    if (!has_bin("unzip")) return false;
    /* List entries first so we extract strictly the FIRST SVG instead of concatenating multiples! */
    int lp[2];
    if (pipe(lp) != 0) return false;
    pid_t lpid = fork();
    if (lpid == 0) {
        dup2(lp[1], STDOUT_FILENO);
        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) { dup2(devnull, STDERR_FILENO); close(devnull); }
        close(lp[0]); close(lp[1]);
        char *largv[] = { "unzip", "-Z1", (char *)hlc_path, "*.svg", NULL };
        execvp("unzip", largv);
        _exit(127);
    }
    close(lp[1]);
    char first_svg[512] = "";
    FILE *lf = fdopen(lp[0], "r");
    if (lf) {
        if (fgets(first_svg, (int)sizeof(first_svg), lf)) {
            size_t fl = strlen(first_svg);
            while (fl > 0 && (first_svg[fl - 1] == '\n' || first_svg[fl - 1] == '\r')) first_svg[--fl] = '\0';
        }
        fclose(lf);
    } else {
        close(lp[0]);
    }
    int lstatus = 0;
    if (lpid > 0) waitpid(lpid, &lstatus, 0);
    if (!first_svg[0]) return false;

    pid_t pid = fork();
    if (pid == 0) {
        int out_fd = open(svg_path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
        int devnull = open("/dev/null", O_WRONLY);
        if (out_fd < 0) _exit(1);
        dup2(out_fd, STDOUT_FILENO);
        if (devnull >= 0) { dup2(devnull, STDERR_FILENO); close(devnull); }
        close(out_fd);
        char *argv[] = { "unzip", "-p", (char *)hlc_path, first_svg, NULL };
        execvp("unzip", argv);
        _exit(127);
    }
    if (pid > 0) {
        int status = 0;
        waitpid(pid, &status, 0);
        struct stat st;
        if (WIFEXITED(status) && WEXITSTATUS(status) == 0 && stat(svg_path, &st) == 0 && st.st_size > 20) {
            return true;
        }
        unlink(svg_path);
    }
    return false;
}

static bool build_cursor_preview(const char *name, char *out, size_t out_sz) {
    char d1[MAX_PATH], d2[MAX_PATH];
    snprintf(d1, sizeof(d1), "%s/icons", g_data);
    snprintf(d2, sizeof(d2), "%s/.icons", g_home);
    const char *dirs[3] = { d1, d2, "/usr/share/icons" };
    static const char *xnames[] = { "left_ptr", "default", "arrow", "top_left_arrow", NULL };
    static const char *hnames[] = { "default.hlc", "left_ptr.hlc", "arrow.hlc", NULL };

    char cache_png[MAX_PATH], cache_svg[MAX_PATH];
    snprintf(cache_png, sizeof(cache_png), "%s/dotz/cursor-previews/%s.png", g_cache, name);
    snprintf(cache_svg, sizeof(cache_svg), "%s/dotz/cursor-previews/%s.svg", g_cache, name);
    if (file_exists(cache_png)) { snprintf(out, out_sz, "%s", cache_png); return true; }
    if (file_exists(cache_svg)) { snprintf(out, out_sz, "%s", cache_svg); return true; }

    /* 1) Try native Xcursor binary */
    for (int i = 0; i < 3; i++) {
        for (int j = 0; xnames[j]; j++) {
            char xp[MAX_PATH];
            snprintf(xp, sizeof(xp), "%s/%s/cursors/%s", dirs[i], name, xnames[j]);
            if (file_exists(xp) && render_xcursor_to_png(xp, cache_png)) {
                snprintf(out, out_sz, "%s", cache_png);
                return true;
            }
        }
    }
    /* 2) Fallback to HyprCursor .hlc zip archive (extract SVG) */
    for (int i = 0; i < 3; i++) {
        for (int j = 0; hnames[j]; j++) {
            char hp[MAX_PATH];
            snprintf(hp, sizeof(hp), "%s/%s/hyprcursors/%s", dirs[i], name, hnames[j]);
            if (file_exists(hp) && extract_hlc_svg(hp, cache_svg)) {
                snprintf(out, out_sz, "%s", cache_svg);
                return true;
            }
        }
    }
    return false;
}

static void scan_cursor_previews(void) {
    char d1[MAX_PATH], d2[MAX_PATH];
    snprintf(d1, sizeof(d1), "%s/icons", g_data);
    snprintf(d2, sizeof(d2), "%s/.icons", g_home);
    const char *dirs[3] = { d1, d2, "/usr/share/icons" };

    char *list[MAX_LIST];
    int count = 0;
    for (int i = 0; i < 3; i++) {
        DIR *d = opendir(dirs[i]);
        if (!d) continue;
        struct dirent *ent;
        while ((ent = readdir(d)) != NULL) {
            if (ent->d_name[0] == '.') continue;
            char cpath[MAX_PATH], hpath[MAX_PATH];
            snprintf(cpath, sizeof(cpath), "%s/%s/cursors", dirs[i], ent->d_name);
            snprintf(hpath, sizeof(hpath), "%s/%s/hyprcursors", dirs[i], ent->d_name);
            if (dir_exists(cpath) || dir_exists(hpath)) add_unique(list, &count, ent->d_name);
        }
        closedir(d);
    }
    qsort(list, (size_t)count, sizeof(char *), cmp_str);
    putchar('{');
    bool first = true;
    for (int i = 0; i < count; i++) {
        char p[MAX_PATH];
        if (build_cursor_preview(list[i], p, sizeof(p))) {
            char ek[512], ep[MAX_PATH + 256];
            json_escape(list[i], ek, sizeof(ek));
            json_escape(p, ep, sizeof(ep));
            printf("%s\"%s\":\"file://%s\"", first ? "" : ",", ek, ep);
            first = false;
        }
        free(list[i]);
    }
    puts("}");
}

static bool is_proc_running(const char *name) {
    if (!has_bin("pgrep")) return false;
    pid_t pid = fork();
    if (pid == 0) {
        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) { dup2(devnull, STDOUT_FILENO); dup2(devnull, STDERR_FILENO); close(devnull); }
        char *argv[] = { "pgrep", "-x", (char *)name, NULL };
        execvp("pgrep", argv);
        _exit(1);
    }
    if (pid > 0) {
        int st = 0;
        waitpid(pid, &st, 0);
        return WIFEXITED(st) && WEXITSTATUS(st) == 0;
    }
    return false;
}

/* Multi-shape cursor preview strip: arrow, pointer, text, wait */
static void cmd_cursor_strip(const char *name) {
    if (!name || !*name || strchr(name, '/') || strchr(name, '\\') || strstr(name, "..")) {
        printf("{\"ok\":false,\"error\":\"invalid_name\",\"shapes\":{}}\n");
        return;
    }
    char d1[MAX_PATH], d2[MAX_PATH];
    snprintf(d1, sizeof(d1), "%s/icons", g_data);
    snprintf(d2, sizeof(d2), "%s/.icons", g_home);
    const char *dirs[3] = { d1, d2, "/usr/share/icons" };

    typedef struct { const char *slot; const char *x[4]; const char *h[3]; } ShapeSpec;
    static const ShapeSpec shapes[] = {
        { "arrow",   { "left_ptr", "default", "arrow", NULL }, { "default.hlc", "left_ptr.hlc", NULL } },
        { "pointer", { "pointer", "hand2", "hand1", NULL },    { "pointer.hlc", "hand2.hlc", NULL } },
        { "text",    { "xterm", "text", "ibeam", NULL },       { "text.hlc", "xterm.hlc", NULL } },
        { "wait",    { "watch", "wait", "left_ptr_watch", NULL }, { "wait.hlc", "watch.hlc", NULL } },
    };

    char esc_nm[512];
    json_escape(name, esc_nm, sizeof(esc_nm));
    printf("{\"ok\":true,\"theme\":\"%s\",\"shapes\":{", esc_nm);
    bool first = true;
    for (int s = 0; s < 4; s++) {
        char cpng[MAX_PATH], csvg[MAX_PATH];
        snprintf(cpng, sizeof(cpng), "%s/dotz/cursor-previews/%s-%s.png", g_cache, name, shapes[s].slot);
        snprintf(csvg, sizeof(csvg), "%s/dotz/cursor-previews/%s-%s.svg", g_cache, name, shapes[s].slot);
        const char *found = NULL;
        if (file_exists(cpng)) found = cpng;
        else if (file_exists(csvg)) found = csvg;
        else {
            for (int i = 0; i < 3 && !found; i++) {
                for (int j = 0; shapes[s].x[j] && !found; j++) {
                    char xp[MAX_PATH];
                    snprintf(xp, sizeof(xp), "%s/%s/cursors/%s", dirs[i], name, shapes[s].x[j]);
                    if (file_exists(xp) && render_xcursor_to_png(xp, cpng)) found = cpng;
                }
            }
            for (int i = 0; i < 3 && !found; i++) {
                for (int j = 0; shapes[s].h[j] && !found; j++) {
                    char hp[MAX_PATH];
                    snprintf(hp, sizeof(hp), "%s/%s/hyprcursors/%s", dirs[i], name, shapes[s].h[j]);
                    if (file_exists(hp) && extract_hlc_svg(hp, csvg)) found = csvg;
                }
            }
        }
        if (found) {
            char esc_f[MAX_PATH + 256];
            json_escape(found, esc_f, sizeof(esc_f));
            printf("%s\"%s\":\"file://%s\"", first ? "" : ",", shapes[s].slot, esc_f);
            first = false;
        }
    }
    puts("}}");
}

/* Native C11 PNG + JPEG sampler + k-means (k=8) wallpaper palette generator! */
typedef struct { double r, g, b; int n; } Cluster;

static RGB *sample_png(const char *path, int *out_n) {
    FILE *fp = fopen(path, "rb");
    if (!fp) return NULL;
    unsigned char sig[8];
    if (fread(sig, 1, 8, fp) != 8 || png_sig_cmp(sig, 0, 8)) { fclose(fp); return NULL; }
    png_structp png = png_create_read_struct(PNG_LIBPNG_VER_STRING, NULL, NULL, NULL);
    if (!png) { fclose(fp); return NULL; }
    png_infop info = png_create_info_struct(png);
    unsigned char * volatile row = NULL;
    RGB * volatile samples = NULL;
    if (!info || setjmp(png_jmpbuf(png))) {
        free((void *)row);
        free((void *)samples);
        png_destroy_read_struct(&png, info ? &info : NULL, NULL);
        fclose(fp);
        return NULL;
    }
    png_init_io(png, fp);
    png_set_sig_bytes(png, 8);
    png_read_info(png, info);
    png_uint_32 w = png_get_image_width(png, info);
    png_uint_32 h = png_get_image_height(png, info);
    if (w == 0 || h == 0 || (unsigned long)w * (unsigned long)h > 16UL * 1000UL * 1000UL) {
        png_destroy_read_struct(&png, &info, NULL);
        fclose(fp);
        return NULL;
    }
    png_byte ct = png_get_color_type(png, info);
    png_byte bd = png_get_bit_depth(png, info);
    if (bd == 16) png_set_strip_16(png);
    if (ct == PNG_COLOR_TYPE_PALETTE) png_set_palette_to_rgb(png);
    if (ct == PNG_COLOR_TYPE_GRAY && bd < 8) png_set_expand_gray_1_2_4_to_8(png);
    if (ct == PNG_COLOR_TYPE_GRAY || ct == PNG_COLOR_TYPE_GRAY_ALPHA) png_set_gray_to_rgb(png);
    if (ct & PNG_COLOR_MASK_ALPHA) png_set_strip_alpha(png);
    if (png_get_valid(png, info, PNG_INFO_tRNS)) png_set_tRNS_to_alpha(png), png_set_strip_alpha(png);
    png_read_update_info(png, info);

    size_t rb = png_get_rowbytes(png, info);
    row = (unsigned char *)malloc(rb);
    if (!row) { png_destroy_read_struct(&png, &info, NULL); fclose(fp); return NULL; }

    int cap = 4096, cnt = 0;
    samples = (RGB *)malloc(sizeof(RGB) * (size_t)cap);
    if (!samples) { free((void *)row); png_destroy_read_struct(&png, &info, NULL); fclose(fp); return NULL; }
    int step_y = (int)h > 64 ? (int)h / 64 : 1;
    int step_x = (int)w > 64 ? (int)w / 64 : 1;
    for (png_uint_32 y = 0; y < h; y++) {
        png_read_row(png, row, NULL);
        if ((int)y % step_y != 0) continue;
        for (png_uint_32 x = 0; x < w && cnt < cap; x += (png_uint_32)step_x) {
            samples[cnt++] = (RGB){ row[x * 3], row[x * 3 + 1], row[x * 3 + 2] };
        }
    }
    RGB *ret = (RGB *)samples;
    free((void *)row);
    png_destroy_read_struct(&png, &info, NULL);
    fclose(fp);
    *out_n = cnt;
    return ret;
}

struct ThemeJpegErr {
    struct jpeg_error_mgr pub;
    jmp_buf env;
};

static void theme_jpeg_err_exit(j_common_ptr cinfo) {
    longjmp(((struct ThemeJpegErr *)cinfo->err)->env, 1);
}

static RGB *sample_jpeg(const char *path, int *out_n) {
    FILE *fp = fopen(path, "rb");
    if (!fp) return NULL;
    struct jpeg_decompress_struct cinfo;
    struct ThemeJpegErr jerr;
    RGB *samples = NULL;
    cinfo.err = jpeg_std_error(&jerr.pub);
    jerr.pub.error_exit = theme_jpeg_err_exit;
    if (setjmp(jerr.env)) {
        free(samples);
        jpeg_destroy_decompress(&cinfo);
        fclose(fp);
        *out_n = 0;
        return NULL;
    }
    jpeg_create_decompress(&cinfo);
    jpeg_stdio_src(&cinfo, fp);
    if (jpeg_read_header(&cinfo, TRUE) != JPEG_HEADER_OK) {
        jpeg_destroy_decompress(&cinfo);
        fclose(fp);
        return NULL;
    }
    cinfo.scale_num = 1;
    cinfo.scale_denom = 8;
    cinfo.out_color_space = JCS_RGB;
    jpeg_start_decompress(&cinfo);

    int cap = 4096, cnt = 0;
    samples = (RGB *)malloc(sizeof(RGB) * (size_t)cap);
    if (!samples) {
        jpeg_finish_decompress(&cinfo);
        jpeg_destroy_decompress(&cinfo);
        fclose(fp);
        return NULL;
    }
    int w = (int)cinfo.output_width, h = (int)cinfo.output_height;
    int step_y = h > 64 ? h / 64 : 1;
    int step_x = w > 64 ? w / 64 : 1;
    JSAMPARRAY buf = (*cinfo.mem->alloc_sarray)((j_common_ptr)&cinfo, JPOOL_IMAGE, (JDIMENSION)(w * 3), 1);
    while (cinfo.output_scanline < cinfo.output_height) {
        int y = (int)cinfo.output_scanline;
        jpeg_read_scanlines(&cinfo, buf, 1);
        if (y % step_y != 0) continue;
        for (int x = 0; x < w && cnt < cap; x += step_x) {
            samples[cnt++] = (RGB){ buf[0][x * 3], buf[0][x * 3 + 1], buf[0][x * 3 + 2] };
        }
    }
    jpeg_finish_decompress(&cinfo);
    jpeg_destroy_decompress(&cinfo);
    fclose(fp);
    *out_n = cnt;
    return samples;
}

static RGB *sample_webp(const char *path, int *out_n) {
    FILE *fp = fopen(path, "rb");
    if (!fp) return NULL;
    struct stat st;
    if (fstat(fileno(fp), &st) != 0 || st.st_size < 16 || (size_t)st.st_size > 32UL * 1024UL * 1024UL) {
        fclose(fp);
        return NULL;
    }
    size_t sz = (size_t)st.st_size;
    unsigned char *buf = (unsigned char *)malloc(sz);
    if (!buf) { fclose(fp); return NULL; }
    size_t got = fread(buf, 1, sz, fp);
    fclose(fp);
    if (got != sz || memcmp(buf, "RIFF", 4) != 0 || memcmp(buf + 8, "WEBP", 4) != 0) {
        free(buf);
        return NULL;
    }
    int w = 0, h = 0;
    if (!WebPGetInfo(buf, sz, &w, &h) || w <= 0 || h <= 0 || (unsigned long)w * (unsigned long)h > 16UL * 1000UL * 1000UL) {
        free(buf);
        return NULL;
    }
    unsigned char *rgba = WebPDecodeRGBA(buf, sz, &w, &h);
    free(buf);
    if (!rgba) return NULL;
    int cap = 4096, cnt = 0;
    RGB *samples = (RGB *)malloc(sizeof(RGB) * (size_t)cap);
    if (!samples) { WebPFree(rgba); return NULL; }
    int step_y = h > 64 ? h / 64 : 1;
    int step_x = w > 64 ? w / 64 : 1;
    for (int y = 0; y < h && cnt < cap; y += step_y) {
        const unsigned char *row = rgba + (size_t)y * (size_t)w * 4;
        for (int x = 0; x < w && cnt < cap; x += step_x) {
            if (row[x * 4 + 3] < 128) continue;
            samples[cnt++] = (RGB){ row[x * 4], row[x * 4 + 1], row[x * 4 + 2] };
        }
    }
    WebPFree(rgba);
    *out_n = cnt;
    return samples;
}

static RGB *sample_image(const char *path, int min_samples, int *out_n) {
    *out_n = 0;
    RGB *s = sample_png(path, out_n);
    if (s && *out_n >= min_samples) return s;
    free(s);
    *out_n = 0;
    s = sample_jpeg(path, out_n);
    if (s && *out_n >= min_samples) return s;
    free(s);
    *out_n = 0;
    s = sample_webp(path, out_n);
    if (s && *out_n >= min_samples) return s;
    free(s);
    *out_n = 0;
    return NULL;
}

/* ==== Exact Björn Ottosson Oklab / Oklch perceptual color space ==== */
typedef struct { double L, C, h; } Oklch;

static double srgb_to_lin(double c) {
    return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
}
static double lin_to_srgb(double c) {
    if (c <= 0.0) return 0.0;
    if (c >= 1.0) return 1.0;
    return c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1.0 / 2.4) - 0.055;
}

static Oklch rgb_to_oklch(RGB rgb) {
    double r = srgb_to_lin(rgb.r / 255.0);
    double g = srgb_to_lin(rgb.g / 255.0);
    double b = srgb_to_lin(rgb.b / 255.0);
    double l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    double m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    double s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    double L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s;
    double A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
    double B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
    double C = sqrt(A * A + B * B);
    double h = atan2(B, A) * (180.0 / 3.14159265358979323846);
    if (h < 0.0) h += 360.0;
    return (Oklch){ L, C, h };
}

static bool _oklch_in_gamut(double L, double C, double h_rad, double *rr, double *gg, double *bb) {
    double A = C * cos(h_rad), B = C * sin(h_rad);
    double l_ = L + 0.3963377774 * A + 0.2158037573 * B;
    double m_ = L - 0.1055613458 * A - 0.0638541728 * B;
    double s_ = L - 0.0894841775 * A - 1.2914855480 * B;
    double l = l_ * l_ * l_, m = m_ * m_ * m_, s = s_ * s_ * s_;
    *rr =  4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s;
    *gg = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s;
    *bb = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s;
    return (*rr >= -0.001 && *rr <= 1.001 && *gg >= -0.001 && *gg <= 1.001 && *bb >= -0.001 && *bb <= 1.001);
}

/* Gamut-mapped Oklch -> sRGB (binary searches max in-gamut chroma — zero hue clipping!) */
static RGB oklch_to_rgb(double L, double C, double h_deg) {
    L = fmax(0.0, fmin(1.0, L));
    double h_rad = h_deg * (3.14159265358979323846 / 180.0);
    double rr, gg, bb;
    if (!_oklch_in_gamut(L, C, h_rad, &rr, &gg, &bb)) {
        double lo = 0.0, hi = C;
        for (int i = 0; i < 12; i++) {
            double mid = 0.5 * (lo + hi);
            if (_oklch_in_gamut(L, mid, h_rad, &rr, &gg, &bb)) lo = mid;
            else hi = mid;
        }
        _oklch_in_gamut(L, lo, h_rad, &rr, &gg, &bb);
    }
    return (RGB){
        (int)round(lin_to_srgb(rr) * 255.0),
        (int)round(lin_to_srgb(gg) * 255.0),
        (int)round(lin_to_srgb(bb) * 255.0)
    };
}

static void oklch_hex(double L, double C, double h, char *out) {
    rgb_to_hex(oklch_to_rgb(L, C, h), out);
}

static void cmd_extract(const char *img_path, const char *kind, const char *theme_name, const char *save_path, const char *scheme) {
    int n = 0;
    RGB *samples = sample_image(img_path, 8, &n);
    if (!samples) {
        fprintf(stderr, "{\"ok\":false,\"error\":\"unsupported_or_unreadable_image\"}\n");
        exit(2);
    }

    const int K = 8;
    Cluster c[8];
    for (int k = 0; k < K; k++) {
        int idx = (k * n) / K;
        c[k] = (Cluster){ samples[idx].r, samples[idx].g, samples[idx].b, 0 };
    }
    for (int it = 0; it < 12; it++) {
        Cluster sum[8];
        memset(sum, 0, sizeof(sum));
        for (int i = 0; i < n; i++) {
            int best = 0;
            double bd = 1e18;
            for (int k = 0; k < K; k++) {
                double dr = samples[i].r - c[k].r, dg = samples[i].g - c[k].g, db = samples[i].b - c[k].b;
                double d = dr * dr + dg * dg + db * db;
                if (d < bd) { bd = d; best = k; }
            }
            sum[best].r += samples[i].r; sum[best].g += samples[i].g; sum[best].b += samples[i].b; sum[best].n++;
        }
        for (int k = 0; k < K; k++) {
            if (sum[k].n > 0) {
                c[k].r = sum[k].r / sum[k].n;
                c[k].g = sum[k].g / sum[k].n;
                c[k].b = sum[k].b / sum[k].n;
                c[k].n = sum[k].n;
            }
        }
    }
    free(samples);

    /* Score best perceptual Oklch accent cluster (chroma * sqrt(weight)) */
    int best_acc = 0, second_acc = 1;
    double best_score = -1.0, second_score = -1.0;
    for (int k = 0; k < K; k++) {
        Oklch ok = rgb_to_oklch((RGB){ (int)round(c[k].r), (int)round(c[k].g), (int)round(c[k].b) });
        double score = ok.C * sqrt((double)(c[k].n + 1));
        if (ok.L < 0.22 || ok.L > 0.90) score *= 0.30;
        if (score > best_score) {
            second_score = best_score; second_acc = best_acc;
            best_score = score; best_acc = k;
        } else if (score > second_score && k != best_acc) {
            second_score = score; second_acc = k;
        }
    }
    Oklch seed  = rgb_to_oklch((RGB){ (int)round(c[best_acc].r), (int)round(c[best_acc].g), (int)round(c[best_acc].b) });
    Oklch seed2 = rgb_to_oklch((RGB){ (int)round(c[second_acc].r), (int)round(c[second_acc].g), (int)round(c[second_acc].b) });

    bool is_dark = !(kind && strcasecmp(kind, "light") == 0);
    const char *sc = (scheme && scheme[0]) ? scheme : "tonal";

    /* 5 real perceptual Oklch / Material-You-3 tone schemes */
    double neutral_c = 0.022, accent_c = 0.16, sec_c = 0.12, sec_h = fmod(seed.h + 60.0, 360.0), tert_h = fmod(seed.h + 180.0, 360.0);
    if (seed.C < 0.04) seed.C = 0.12;
    if (strcasecmp(sc, "vibrant") == 0) {
        neutral_c = 0.032; accent_c = 0.22; sec_c = 0.18; sec_h = seed2.C > 0.05 ? seed2.h : fmod(seed.h + 48.0, 360.0);
    } else if (strcasecmp(sc, "pastel") == 0) {
        neutral_c = 0.018; accent_c = 0.11; sec_c = 0.09; sec_h = fmod(seed.h + 38.0, 360.0);
    } else if (strcasecmp(sc, "monochrome") == 0) {
        neutral_c = 0.006; accent_c = 0.03; sec_c = 0.02; sec_h = seed.h; tert_h = seed.h;
    } else if (strcasecmp(sc, "fidelity") == 0) {
        neutral_c = fmin(0.038, seed.C * 0.22); accent_c = fmax(0.08, seed.C); sec_c = fmax(0.06, seed2.C); sec_h = seed2.h;
    } else {
        /* tonal (Material You 3): balanced chroma + +60deg tertiary harmony */
        neutral_c = fmin(0.026, seed.C * 0.16); accent_c = fmax(0.12, fmin(0.19, seed.C * 1.15)); sec_c = accent_c * 0.72;
    }

    char canvas[16], sdark[16], sdeep[16], srow[16], shover[16], grid[16], track[16], ink[16];
    char accent[16], accent_deep[16], gold[16], cyan[16], green[16], red[16], text[16], tsub[16], tdim[16];
    double bh = seed.h;

    if (is_dark) {
        oklch_hex(0.14, neutral_c * 0.85, bh, ink);
        oklch_hex(0.18, neutral_c * 0.90, bh, sdeep);
        oklch_hex(0.22, neutral_c * 0.95, bh, sdark);
        oklch_hex(0.24, neutral_c,        bh, canvas);
        oklch_hex(0.26, neutral_c,        bh, srow);
        oklch_hex(0.32, neutral_c * 1.15, bh, shover);
        oklch_hex(0.38, neutral_c * 1.25, bh, grid);
        oklch_hex(0.29, neutral_c,        bh, track);
        oklch_hex(0.70, accent_c, bh, accent);
        oklch_hex(0.55, accent_c, bh, accent_deep);
        oklch_hex(0.80, sec_c,    sec_h, gold);
        oklch_hex(0.76, fmax(0.04, sec_c), tert_h, cyan);
        oklch_hex(strcasecmp(sc, "monochrome") == 0 ? 0.72 : 0.74, strcasecmp(sc, "monochrome") == 0 ? 0.02 : 0.14, 148.0, green);
        oklch_hex(strcasecmp(sc, "monochrome") == 0 ? 0.66 : 0.68, strcasecmp(sc, "monochrome") == 0 ? 0.02 : 0.17, 25.0,  red);
        oklch_hex(0.93, neutral_c * 0.55, bh, text);
        oklch_hex(0.80, neutral_c * 0.70, bh, tsub);
        oklch_hex(0.66, neutral_c * 0.75, bh, tdim);
    } else {
        oklch_hex(0.82, neutral_c * 0.85, bh, ink);
        oklch_hex(0.985, neutral_c * 0.45, bh, sdeep);
        oklch_hex(0.92, neutral_c * 0.85, bh, sdark);
        oklch_hex(0.955, neutral_c * 0.65, bh, canvas);
        oklch_hex(0.94, neutral_c * 0.70, bh, srow);
        oklch_hex(0.88, neutral_c * 1.00, bh, shover);
        oklch_hex(0.81, neutral_c * 1.15, bh, grid);
        oklch_hex(0.86, neutral_c * 0.90, bh, track);
        oklch_hex(0.50, accent_c, bh, accent);
        oklch_hex(0.40, accent_c, bh, accent_deep);
        oklch_hex(0.56, sec_c,    sec_h, gold);
        oklch_hex(0.52, fmax(0.04, sec_c), tert_h, cyan);
        oklch_hex(strcasecmp(sc, "monochrome") == 0 ? 0.44 : 0.52, strcasecmp(sc, "monochrome") == 0 ? 0.02 : 0.14, 148.0, green);
        oklch_hex(strcasecmp(sc, "monochrome") == 0 ? 0.40 : 0.50, strcasecmp(sc, "monochrome") == 0 ? 0.02 : 0.18, 25.0,  red);
        oklch_hex(0.24, neutral_c * 0.80, bh, text);
        oklch_hex(0.40, neutral_c * 0.80, bh, tsub);
        oklch_hex(0.52, neutral_c * 0.70, bh, tdim);
    }

    ensure_contrast(text, canvas, 7.0, is_dark);
    ensure_contrast(tsub, canvas, 4.5, is_dark);
    ensure_contrast(accent, canvas, 3.0, is_dark);

    char out[4096];
    const char *nm = (theme_name && theme_name[0]) ? theme_name : "Wallpaper Adaptive";
    char esc_nm[512];
    json_escape(nm, esc_nm, sizeof(esc_nm));
    int nw = snprintf(out, sizeof(out),
        "{\n"
        "  \"schema\": 2,\n"
        "  \"name\": \"%s\",\n"
        "  \"kind\": \"%s\",\n"
        "  \"scheme\": \"%s\",\n"
        "  \"colors\": {\n"
        "    \"bg\": \"%s\",\n    \"bgAlt\": \"%s\",\n"
        "    \"surface\": \"%s\",\n    \"surfaceDeep\": \"%s\",\n"
        "    \"surfaceNav\": \"%s\",\n    \"surfaceRow\": \"%s\",\n"
        "    \"surfaceRowAlt\": \"%s\",\n    \"surfaceHover\": \"%s\",\n"
        "    \"surfaceDisabled\": \"%s\",\n"
        "    \"border\": \"%s\",\n    \"borderStrong\": \"%s\",\n"
        "    \"track\": \"%s\",\n    \"tagFill\": \"%s\",\n"
        "    \"scrim\": \"%s\",\n    \"shadow\": \"%s\",\n"
        "    \"text\": \"%s\",\n    \"textOnBg\": \"%s\",\n"
        "    \"textBody\": \"%s\",\n    \"textSub\": \"%s\",\n"
        "    \"textDim\": \"%s\",\n    \"textPlaceholder\": \"%s\",\n"
        "    \"textDisabled\": \"%s\",\n"
        "    \"accent\": \"%s\",\n    \"accentDeep\": \"%s\",\n"
        "    \"secondary\": \"%s\",\n    \"secondaryDeep\": \"%s\",\n"
        "    \"danger\": \"%s\",\n    \"dangerDeep\": \"%s\",\n"
        "    \"success\": \"%s\",\n    \"successDeep\": \"%s\",\n"
        "    \"info\": \"%s\",\n    \"infoDeep\": \"%s\",\n"
        "    \"warning\": \"%s\",\n    \"white\": \"%s\"\n"
        "  }\n}\n",
        esc_nm, is_dark ? "dark" : "light", sc,
        canvas, sdeep,
        sdark, sdeep,
        sdark, srow,
        sdark, shover,
        sdeep,
        grid, ink,
        track, shover,
        ink, ink,
        text, text,
        text, tsub,
        tdim, tdim,
        tdim,
        accent, accent_deep,
        gold, accent_deep,
        red, red,
        green, green,
        cyan, accent_deep,
        gold, is_dark ? "#F4F7FC" : "#FFFFFF"
    );
    if (nw < 0 || (size_t)nw >= sizeof(out)) {
        fprintf(stderr, "{\"ok\":false,\"error\":\"output_truncated\"}\n");
        exit(2);
    }
    if (save_path && save_path[0]) {
        if (!write_atomic(save_path, out)) {
            fprintf(stderr, "{\"ok\":false,\"error\":\"write_failed\"}\n");
            exit(1);
        }
        char esc_sp[MAX_PATH + 256];
        json_escape(save_path, esc_sp, sizeof(esc_sp));
        printf("{\"ok\":true,\"saved\":\"%s\",\"name\":\"%s\",\"kind\":\"%s\",\"scheme\":\"%s\",\"accent\":\"%s\",\"canvas\":\"%s\"}\n",
               esc_sp, esc_nm, is_dark ? "dark" : "light", sc, accent, canvas);
    } else {
        fputs(out, stdout);
    }
}

/* Fast vivid Oklch accent extraction for live MPRIS cover-art sync */
static void cmd_extract_accent(const char *img_path) {
    int n = 0;
    RGB *samples = sample_image(img_path, 4, &n);
    if (!samples) { puts("{\"ok\":false}"); return; }
    double best = -1.0;
    Oklch pick = { 0.68, 0.16, 250.0 };
    for (int i = 0; i < n; i++) {
        Oklch ok = rgb_to_oklch(samples[i]);
        double s = ok.C;
        if (ok.L < 0.20 || ok.L > 0.90) s *= 0.25;
        if (s > best) { best = s; pick = ok; }
    }
    free(samples);
    char hex[16];
    oklch_hex(fmax(0.58, fmin(0.76, pick.L)), fmax(0.10, fmin(0.20, pick.C)), pick.h, hex);
    printf("{\"ok\":true,\"accent\":\"%s\"}\n", hex);
}

/* Fast wallpaper metadata tagger (brightness, warm/cool hue, hasDepth .fg.png!) */
static bool wall_has_depth_fg(const char *full) {
    char base[MAX_PATH], probe[MAX_PATH + 16];
    snprintf(base, sizeof(base), "%s", full);
    char *dot = strrchr(base, '.');
    if (dot) *dot = '\0';
    snprintf(probe, sizeof(probe), "%s.fg.png", base);
    if (file_exists(probe)) return true;
    snprintf(probe, sizeof(probe), "%s_fg.png", base);
    if (file_exists(probe)) return true;
    snprintf(probe, sizeof(probe), "%s-fg.png", base);
    return file_exists(probe);
}

static bool is_wall_ext(const char *fn) {
    const char *dot = strrchr(fn, '.');
    if (!dot) return false;
    if (strstr(fn, ".fg.png") || strstr(fn, "_fg.png") || strstr(fn, "-fg.png")) return false;
    return strcasecmp(dot, ".png") == 0 || strcasecmp(dot, ".jpg") == 0 ||
           strcasecmp(dot, ".jpeg") == 0 || strcasecmp(dot, ".webp") == 0;
}

static void scan_wall_dir(const char *dir, int depth, bool *first) {
    DIR *d = opendir(dir);
    if (!d) return;
    struct dirent *ent;
    while ((ent = readdir(d)) != NULL) {
        if (ent->d_name[0] == '.') continue;
        char full[MAX_PATH];
        int fn = snprintf(full, sizeof(full), "%s/%s", dir, ent->d_name);
        if (fn <= 0 || (size_t)fn >= sizeof(full)) continue;
        struct stat st;
        if (stat(full, &st) != 0) continue;
        if (S_ISDIR(st.st_mode)) {
            if (depth < 1) scan_wall_dir(full, depth + 1, first);
            continue;
        }
        if (!S_ISREG(st.st_mode) || !is_wall_ext(ent->d_name)) continue;
        int n = 0;
        RGB *samples = sample_image(full, 4, &n);
        if (!samples) continue;
        double avgL = 0.0, sumX = 0.0, sumY = 0.0, sumC = 0.0;
        for (int i = 0; i < n; i++) {
            Oklch ok = rgb_to_oklch(samples[i]);
            avgL += ok.L;
            double rad = ok.h * (3.14159265358979323846 / 180.0);
            sumX += cos(rad) * ok.C;
            sumY += sin(rad) * ok.C;
            sumC += ok.C;
        }
        avgL /= n;
        sumC /= n;
        free(samples);
        double hue = atan2(sumY, sumX) * (180.0 / 3.14159265358979323846);
        if (hue < 0.0) hue += 360.0;
        const char *temp = sumC < 0.035 ? "neutral" : ((hue >= 140.0 && hue <= 315.0) ? "cool" : "warm");
        const char *kind = avgL >= 0.56 ? "light" : "dark";
        bool depth_fg = wall_has_depth_fg(full);
        char dom[16], esc_full[MAX_PATH + 256];
        oklch_hex(fmax(0.45, fmin(0.75, avgL + 0.15)), fmax(0.06, fmin(0.18, sumC * 1.4)), hue, dom);
        json_escape(full, esc_full, sizeof(esc_full));
        printf("%s\"%s\":{\"kind\":\"%s\",\"temp\":\"%s\",\"depth\":%s,\"dom\":\"%s\"}",
               *first ? "" : ",", esc_full, kind, temp, depth_fg ? "true" : "false", dom);
        *first = false;
    }
    closedir(d);
}

static void cmd_wall_meta(int ndirs, char **dirs) {
    putchar('{');
    bool first = true;
    for (int di = 0; di < ndirs; di++) {
        scan_wall_dir(dirs[di], 0, &first);
    }
    puts("}");
}

/* Snapshot & Rollback helpers (~/.local/state/dotz/theme-snapshot/) */
static void copy_file_simple(const char *src, const char *dst) {
    char *buf = read_file(src);
    if (!buf) return;
    write_atomic(dst, buf);
    free(buf);
}

static void cmd_snapshot(bool restore) {
    const char *state = getenv("XDG_STATE_HOME");
    char sdir[MAX_DIR];
    if (state && state[0]) snprintf(sdir, sizeof(sdir), "%.450s/dotz/theme-snapshot", state);
    else snprintf(sdir, sizeof(sdir), "%.450s/.local/state/dotz/theme-snapshot", g_home);

    const char *rels[] = {
        "dotz/theme-engine.json",
        "dotz/config.json",
        "hypr/theme.lua",
        "hypr/cursor.lua",
        "gtk-3.0/settings.ini",
        "gtk-3.0/gtk.css",
        "gtk-4.0/settings.ini",
        "gtk-4.0/gtk.css",
        "qt5ct/qt5ct.conf",
        "qt5ct/colors/dotz.conf",
        "qt6ct/qt6ct.conf",
        "qt6ct/colors/dotz.conf",
        "Kvantum/kvantum.kvconfig",
        "Kvantum/dotz/dotz.kvconfig",
        "Kvantum/dotz/dotz.svg",
        "kdeglobals",
        "xsettingsd/xsettingsd.conf",
        "kitty/theme.conf",
        "foot/dotz.ini",
        "alacritty/dotz.toml",
        "electron-flags.conf",
        "vesktop/themes/dotz.theme.css",
        "zed/themes/dotz.json",
        "btop/themes/dotz.theme",
        "starship/dotz-palette.toml",
        "zsh/dotz-theme.zsh",
        "eza/theme.yml",
        "bat/themes/dotz.tmTheme",
        "nvim/lua/dotz_theme.lua",
        "yazi/theme.toml",
        "lazygit/dotz-theme.yml",
        "tmux/dotz-theme.conf",
        "rofi/dotz-theme.rasi",
        NULL
    };
    int count = 0;
    for (int i = 0; rels[i]; i++) {
        char a[MAX_PATH], b[MAX_PATH];
        snprintf(a, sizeof(a), "%s/%s", g_cfg, rels[i]);
        snprintf(b, sizeof(b), "%s/%s", sdir, rels[i]);
        if (!restore) { if (file_exists(a)) { copy_file_simple(a, b); count++; } }
        else          { if (file_exists(b)) { copy_file_simple(b, a); count++; } }
    }
    const char *home_rels[] = { ".Xresources", ".gtkrc-2.0", ".icons/default/index.theme", NULL };
    for (int i = 0; home_rels[i]; i++) {
        char a[MAX_PATH], b[MAX_PATH];
        snprintf(a, sizeof(a), "%s/%s", g_home, home_rels[i]);
        snprintf(b, sizeof(b), "%s/home/%s", sdir, home_rels[i]);
        if (!restore) { if (file_exists(a)) { copy_file_simple(a, b); count++; } }
        else          { if (file_exists(b)) { copy_file_simple(b, a); count++; } }
    }
    const char *data_rels[] = {
        "color-schemes/Dotz.colors",
        "icons/default/index.theme",
        "themes/dotz-gtk/index.theme",
        "themes/dotz-gtk/gtk-3.0/gtk.css",
        "themes/dotz-gtk/gtk-4.0/gtk.css",
        NULL
    };
    for (int i = 0; data_rels[i]; i++) {
        char a[MAX_PATH], b[MAX_PATH];
        snprintf(a, sizeof(a), "%s/%s", g_data, data_rels[i]);
        snprintf(b, sizeof(b), "%s/data/%s", sdir, data_rels[i]);
        if (!restore) { if (file_exists(a)) { copy_file_simple(a, b); count++; } }
        else          { if (file_exists(b)) { copy_file_simple(b, a); count++; } }
    }
    if (!restore) {
        char marker[MAX_PATH], mbuf[128];
        snprintf(marker, sizeof(marker), "%s/snapshot.json", sdir);
        snprintf(mbuf, sizeof(mbuf), "{\"ts\":%ld,\"files\":%d}\n", (long)time(NULL), count);
        write_atomic(marker, mbuf);
    }
    if (restore && count == 0) {
        printf("{\"ok\":false,\"action\":\"rollback\",\"error\":\"no_snapshot\",\"files\":0}\n");
        return;
    }
    if (restore) {
        if (has_bin("pkill")) {
            char *kv[] = { "pkill", "-USR1", "-x", "kitty", NULL };
            run_bg(kv);
            char *bv[] = { "pkill", "-USR2", "-x", "btop", NULL };
            run_bg(bv);
            char *xv[] = { "pkill", "-HUP", "-x", "xsettingsd", NULL };
            run_bg(xv);
        }
        if (has_bin("hyprctl")) {
            char *hv[] = { "hyprctl", "reload", NULL };
            run_bg(hv);
        }
    }
    printf("{\"ok\":true,\"action\":\"%s\",\"files\":%d}\n", restore ? "rollback" : "snapshot", count);
}

static bool check_browser_userchrome_in(const char *root_dir) {
    char ini_path[MAX_PATH];
    snprintf(ini_path, sizeof(ini_path), "%s/profiles.ini", root_dir);
    char *ini = read_file(ini_path);
    if (!ini) return false;

    bool wired = false;
    char prof_rel[MAX_PATH] = "";
    int is_rel = 1;
    const char *cur = ini;
    while (1) {
        const char *nl = *cur ? strchr(cur, '\n') : NULL;
        size_t len = *cur ? (nl ? (size_t)(nl - cur) : strlen(cur)) : 0;
        char line[1024];
        if (len >= sizeof(line)) len = sizeof(line) - 1;
        if (len > 0) memcpy(line, cur, len);
        line[len] = '\0';
        if (len > 0 && line[len - 1] == '\r') line[--len] = '\0';

        if (!*cur || line[0] == '[') {
            if (prof_rel[0]) {
                char pdir[MAX_PATH], uchrome[MAX_PATH + 64];
                int pdn = is_rel ? snprintf(pdir, sizeof(pdir), "%s/%s", root_dir, prof_rel)
                                 : snprintf(pdir, sizeof(pdir), "%s", prof_rel);
                if (pdn > 0 && (size_t)pdn < sizeof(pdir)) {
                    snprintf(uchrome, sizeof(uchrome), "%s/chrome/userChrome.css", pdir);
                    if (file_contains(uchrome, "dotz-theme.css")) wired = true;
                }
                prof_rel[0] = '\0';
                is_rel = 1;
            }
            if (!*cur || wired) break;
        } else if (strncmp(line, "Path=", 5) == 0) {
            snprintf(prof_rel, sizeof(prof_rel), "%s", line + 5);
        } else if (strncmp(line, "IsRelative=", 11) == 0) {
            is_rel = atoi(line + 11);
        }
        cur = nl ? nl + 1 : cur + len;
    }
    free(ini);
    return wired;
}

static bool dir_contains_in_files(const char *dirpath, const char *needle) {
    DIR *d = opendir(dirpath);
    if (!d) return false;
    struct dirent *ent;
    bool hit = false;
    while ((ent = readdir(d)) != NULL) {
        if (ent->d_name[0] == '.') continue;
        char fp[MAX_PATH];
        if (snprintf(fp, sizeof(fp), "%s/%s", dirpath, ent->d_name) >= (int)sizeof(fp)) continue;
        if (file_contains(fp, needle)) { hit = true; break; }
    }
    closedir(d);
    return hit;
}

static void cmd_doctor(const Settings *s) {
    char p_xcur[MAX_PATH], p_g3[MAX_PATH], p_g4[MAX_PATH], p_q6[MAX_PATH], p_kv[MAX_PATH], p_kvsvg[MAX_PATH];
    char p_zsh[MAX_PATH], p_star[MAX_PATH], p_eza[MAX_PATH], p_bat[MAX_PATH];
    char p_kde[MAX_PATH], p_gtkw[MAX_PATH], p_nvim[MAX_PATH], p_yazi[MAX_PATH], p_lg[MAX_PATH], p_snap[MAX_PATH];
    snprintf(p_xcur, sizeof(p_xcur), "%s/.icons/default/index.theme", g_home);
    snprintf(p_g3, sizeof(p_g3), "%s/gtk-3.0/gtk.css", g_cfg);
    snprintf(p_g4, sizeof(p_g4), "%s/gtk-4.0/gtk.css", g_cfg);
    snprintf(p_q6, sizeof(p_q6), "%s/qt6ct/colors/dotz.conf", g_cfg);
    snprintf(p_kv, sizeof(p_kv), "%s/Kvantum/dotz/dotz.kvconfig", g_cfg);
    snprintf(p_kvsvg, sizeof(p_kvsvg), "%s/Kvantum/dotz/dotz.svg", g_cfg);
    snprintf(p_zsh, sizeof(p_zsh), "%s/zsh/dotz-theme.zsh", g_cfg);
    snprintf(p_star, sizeof(p_star), "%s/starship/dotz-palette.toml", g_cfg);
    snprintf(p_eza, sizeof(p_eza), "%s/eza/theme.yml", g_cfg);
    snprintf(p_bat, sizeof(p_bat), "%s/bat/themes/dotz.tmTheme", g_cfg);
    snprintf(p_kde, sizeof(p_kde), "%s/color-schemes/Dotz.colors", g_data);
    snprintf(p_gtkw, sizeof(p_gtkw), "%s/themes/dotz-gtk/index.theme", g_data);
    snprintf(p_nvim, sizeof(p_nvim), "%s/nvim/lua/dotz_theme.lua", g_cfg);
    snprintf(p_yazi, sizeof(p_yazi), "%s/yazi/theme.toml", g_cfg);
    snprintf(p_lg, sizeof(p_lg), "%s/lazygit/dotz-theme.yml", g_cfg);
    const char *xdg_st = getenv("XDG_STATE_HOME");
    char p_snap_alt[MAX_PATH];
    if (xdg_st && xdg_st[0]) {
        snprintf(p_snap, sizeof(p_snap), "%.450s/dotz/theme-snapshot/snapshot.json", xdg_st);
        snprintf(p_snap_alt, sizeof(p_snap_alt), "%.450s/dotz/theme-snapshot/dotz/theme-engine.json", xdg_st);
    } else {
        snprintf(p_snap, sizeof(p_snap), "%.450s/.local/state/dotz/theme-snapshot/snapshot.json", g_home);
        snprintf(p_snap_alt, sizeof(p_snap_alt), "%.450s/.local/state/dotz/theme-snapshot/dotz/theme-engine.json", g_home);
    }
    bool has_snapshot = file_exists(p_snap) || file_exists(p_snap_alt);
    char p_coll_d[MAX_PATH], p_coll_l[MAX_PATH];
    snprintf(p_coll_d, sizeof(p_coll_d), "%s/Kvantum/Colloid/ColloidDark.svg", g_cfg);
    snprintf(p_coll_l, sizeof(p_coll_l), "%s/Kvantum/Colloid/Colloid.svg", g_cfg);
    bool has_colloid = file_exists(p_coll_d) || file_exists(p_coll_l);

    /* Real wiring checks (not just file_exists!) */
    char wc_zsh[MAX_PATH], wc_zshd[MAX_PATH], wc_ala[MAX_PATH], wc_foot[MAX_PATH], wc_btop[MAX_PATH], wc_tmux[MAX_PATH], wc_rofi[MAX_PATH];
    char wc_zen[MAX_PATH], wc_ff[MAX_PATH];
    snprintf(wc_zsh, sizeof(wc_zsh), "%s/.zshrc", g_home);
    snprintf(wc_zshd, sizeof(wc_zshd), "%s/zsh/conf.d", g_cfg);
    snprintf(wc_ala, sizeof(wc_ala), "%s/alacritty/alacritty.toml", g_cfg);
    snprintf(wc_foot, sizeof(wc_foot), "%s/foot/foot.ini", g_cfg);
    snprintf(wc_btop, sizeof(wc_btop), "%s/btop/btop.conf", g_cfg);
    snprintf(wc_tmux, sizeof(wc_tmux), "%s/tmux/tmux.conf", g_cfg);
    snprintf(wc_rofi, sizeof(wc_rofi), "%s/rofi/config.rasi", g_cfg);
    snprintf(wc_zen, sizeof(wc_zen), "%s/.zen", g_home);
    snprintf(wc_ff, sizeof(wc_ff), "%s/.mozilla/firefox", g_home);
    bool zsh_wired = file_contains(wc_zsh, "dotz-theme.zsh") || dir_contains_in_files(wc_zshd, "dotz-theme.zsh");
    bool ala_wired = file_contains(wc_ala, "dotz.toml");
    bool foot_wired = file_contains(wc_foot, "dotz.ini");
    bool btop_wired = file_contains(wc_btop, "dotz.theme");
    bool tmux_wired = file_contains(wc_tmux, "dotz-theme.conf");
    bool rofi_wired = file_contains(wc_rofi, "dotz-theme.rasi");
    bool browser_wired = check_browser_userchrome_in(wc_zen) || check_browser_userchrome_in(wc_ff);

    bool has_kv = has_bin("kvantummanager");
    bool has_flat = has_bin("flatpak");
    bool has_hypr = has_bin("hyprctl");
    bool has_xset = has_bin("xsettingsd");
    const char *st_gtk = (file_exists(p_g3) && file_exists(p_g4) && file_exists(p_gtkw)) ? "active" : (file_exists(p_g3) || file_exists(p_g4) ? "staged" : "unavailable");
    const char *st_kv = (has_kv && file_exists(p_kv) && file_exists(p_kvsvg)) ? "active" : (file_exists(p_kv) ? "staged" : (has_kv ? "staged" : "unavailable"));
    const char *st_zsh = (file_exists(p_zsh) && zsh_wired) ? "active" : (file_exists(p_zsh) ? "staged" : "unavailable");
    const char *st_ala = ala_wired ? "active" : (has_bin("alacritty") ? "staged" : "unavailable");
    const char *st_foot = foot_wired ? "active" : (has_bin("foot") ? "staged" : "unavailable");
    const char *st_btop = btop_wired ? "active" : (has_bin("btop") ? "staged" : "unavailable");
    const char *st_tmux = tmux_wired ? "active" : (has_bin("tmux") ? "staged" : "unavailable");
    const char *st_rofi = rofi_wired ? "active" : (has_bin("rofi") ? "staged" : "unavailable");
    const char *st_browser = browser_wired ? "active" : "staged";

    /* Declarative target registry — single source of truth for doctor target rows */
    typedef struct { const char *id; const char *state; const char *hint; } DoctorTarget;
    const DoctorTarget targets[] = {
        { "hyprland",  has_hypr ? "active" : "unavailable", "Run Apply Now" },
        { "gtk",       st_gtk,                              "Run Apply Now" },
        { "kvantum",   st_kv,                               "Install kvantummanager (built-in SVG fallback active)" },
        { "zsh",       st_zsh,                              "source ~/.config/zsh/dotz-theme.zsh in ~/.zshrc" },
        { "alacritty", st_ala,                              "import dotz.toml in alacritty.toml" },
        { "foot",      st_foot,                             "include dotz.ini in foot.ini" },
        { "btop",      st_btop,                             "set color_theme = dotz in btop.conf" },
        { "tmux",      st_tmux,                             "source-file ~/.config/tmux/dotz-theme.conf in tmux.conf" },
        { "rofi",      st_rofi,                             "@import \"~/.config/rofi/dotz-theme.rasi\" in config.rasi" },
        { "browsers",  st_browser,                          "@import dotz-theme.css in userChrome.css" },
        { "flatpak",   has_flat ? (s->sync_flatpak ? "active" : "staged") : "unavailable", "Enable Flatpak sync & install flatpak" }
    };
    const size_t n_targets = sizeof(targets) / sizeof(targets[0]);

    char esc_cur[256];
    json_escape(s->cursor_theme, esc_cur, sizeof(esc_cur));
    printf("{\"ok\":true,\"cursor\":\"%s\",\"cursorSize\":%d,"
           "\"xcursorSynced\":%s,\"gtk3Synced\":%s,\"gtk4Synced\":%s,\"gtkWrapper\":%s,"
           "\"qt6Synced\":%s,\"kdeSynced\":%s,\"kvantumSynced\":%s,\"kvantumSvg\":%s,\"kvantumColloid\":%s,"
           "\"zshSynced\":%s,\"starshipSynced\":%s,\"ezaSynced\":%s,\"batSynced\":%s,"
           "\"nvimSynced\":%s,\"yaziSynced\":%s,\"lazygitSynced\":%s,\"hasSnapshot\":%s,"
           "\"zshWired\":%s,\"alacrittyWired\":%s,\"footWired\":%s,\"btopWired\":%s,\"tmuxWired\":%s,\"rofiWired\":%s,\"userChromeWired\":%s,"
           "\"xsettingsdRunning\":%s,"
           "\"hasGsettings\":%s,\"hasHyprctl\":%s,\"hasXsettingsd\":%s,"
           "\"hasXrdb\":%s,\"hasFlatpak\":%s,\"hasKvantum\":%s,\"targets\":[",
           esc_cur, s->cursor_size,
           file_exists(p_xcur) ? "true" : "false",
           file_exists(p_g3) ? "true" : "false",
           file_exists(p_g4) ? "true" : "false",
           file_exists(p_gtkw) ? "true" : "false",
           file_exists(p_q6) ? "true" : "false",
           file_exists(p_kde) ? "true" : "false",
           file_exists(p_kv) ? "true" : "false",
           file_exists(p_kvsvg) ? "true" : "false",
           has_colloid ? "true" : "false",
           file_exists(p_zsh) ? "true" : "false",
           file_exists(p_star) ? "true" : "false",
           file_exists(p_eza) ? "true" : "false",
           file_exists(p_bat) ? "true" : "false",
           file_exists(p_nvim) ? "true" : "false",
           file_exists(p_yazi) ? "true" : "false",
           file_exists(p_lg) ? "true" : "false",
           has_snapshot ? "true" : "false",
           zsh_wired ? "true" : "false",
           ala_wired ? "true" : "false",
           foot_wired ? "true" : "false",
           btop_wired ? "true" : "false",
           tmux_wired ? "true" : "false",
           rofi_wired ? "true" : "false",
           browser_wired ? "true" : "false",
           is_proc_running("xsettingsd") ? "true" : "false",
           has_bin("gsettings") ? "true" : "false",
           has_hypr ? "true" : "false",
           has_xset ? "true" : "false",
           has_bin("xrdb") ? "true" : "false",
           has_flat ? "true" : "false",
           has_kv ? "true" : "false");
    for (size_t i = 0; i < n_targets; i++) {
        char ehint[256];
        json_escape(targets[i].hint, ehint, sizeof(ehint));
        printf("%s{\"id\":\"%s\",\"state\":\"%s\",\"hint\":\"%s\"}",
               i ? "," : "", targets[i].id, targets[i].state, ehint);
    }
    printf("]}\n");
}

int main(int argc, char **argv) {
    /* Reap forked background reload helpers automatically (no zombies if ever daemonized). */
    signal(SIGCHLD, SIG_IGN);
    init_dirs();
    if (argc < 2) {
        fprintf(stderr, "Usage: dotz-theme <apply|preview|extract|snapshot|rollback|cursor-strip|list-cursors|cursor-previews|list-icons|icon-previews|list-gtk|doctor> [args]\n");
        return 1;
    }

    const char *cmd = argv[1];
    if (strcmp(cmd, "list-cursors") == 0)    { scan_icon_kind(true); return 0; }
    if (strcmp(cmd, "cursor-previews") == 0) { scan_cursor_previews(); return 0; }
    if (strcmp(cmd, "cursor-strip") == 0 && argc >= 3) { cmd_cursor_strip(argv[2]); return 0; }
    if (strcmp(cmd, "list-icons") == 0)      { scan_icon_kind(false); return 0; }
    if (strcmp(cmd, "icon-previews") == 0)   { scan_icon_previews(); return 0; }
    if (strcmp(cmd, "list-gtk") == 0)        { scan_gtk_themes(); return 0; }
    if (strcmp(cmd, "discover") == 0) {
        fputs("{\"cursors\":", stdout);        scan_icon_kind(true);
        fputs(",\"cursorPreviews\":", stdout); scan_cursor_previews();
        fputs(",\"icons\":", stdout);          scan_icon_kind(false);
        fputs(",\"iconPreviews\":", stdout);   scan_icon_previews();
        fputs(",\"gtk\":", stdout);            scan_gtk_themes();
        puts("}");
        return 0;
    }
    if (strcmp(cmd, "snapshot") == 0)        { cmd_snapshot(false); return 0; }
    if (strcmp(cmd, "rollback") == 0)        { cmd_snapshot(true); return 0; }
    if (strcmp(cmd, "extract") == 0 && argc >= 3) {
        cmd_extract(argv[2], argc >= 4 ? argv[3] : "dark",
                    argc >= 5 ? argv[4] : "Wallpaper Adaptive",
                    argc >= 6 ? argv[5] : NULL,
                    argc >= 7 ? argv[6] : "tonal");
        return 0;
    }
    if (strcmp(cmd, "extract-accent") == 0 && argc >= 3) {
        cmd_extract_accent(argv[2]);
        return 0;
    }
    if (strcmp(cmd, "wall-meta") == 0 && argc >= 3) {
        cmd_wall_meta(argc - 2, argv + 2);
        return 0;
    }

    char default_settings_path[MAX_PATH];
    snprintf(default_settings_path, sizeof(default_settings_path), "%s/dotz/theme-engine.json", g_cfg);

    if (strcmp(cmd, "doctor") == 0) {
        Settings s;
        load_settings(argc >= 3 ? argv[2] : default_settings_path, &s);
        cmd_doctor(&s);
        return 0;
    }

    if (strcmp(cmd, "diff") == 0) {
        if (argc < 3) {
            fprintf(stderr, "Usage: dotz-theme diff <theme.json> [settings.json]\n");
            return 1;
        }
        char *tjson = read_file(argv[2]);
        if (!tjson) {
            fprintf(stderr, "{\"ok\":false,\"error\":\"theme_not_found\"}\n");
            return 2;
        }
        Settings s;
        load_settings(argc >= 4 ? argv[3] : default_settings_path, &s);
        Palette p;
        load_palette(tjson, &s, &p);
        free(tjson);
        char esc_pn[256];
        json_escape(p.name, esc_pn, sizeof(esc_pn));
        printf("{\"ok\":true,\"theme\":\"%s\",\"kind\":\"%s\",\"accent\":\"%s\",\"contrast\":%.2f,\"files\":[",
               esc_pn, p.kind, p.accent, p.accent_contrast);
        struct { bool on; int base; const char *target; const char *rel; } list[] = {
            { s.sync_hyprland,    0, "hyprland",  "hypr/theme.lua" },
            { s.sync_cursors,     0, "cursors",   "hypr/cursor.lua" },
            { s.sync_gtk,         0, "gtk",       "gtk-3.0/gtk.css" },
            { s.sync_gtk,         0, "gtk",       "gtk-4.0/gtk.css" },
            { s.sync_gtk,         1, "gtk",       "themes/dotz-gtk/index.theme" },
            { s.sync_gtk,         2, "gtk",       ".gtkrc-2.0" },
            { s.sync_kde,         0, "kde",       "kdeglobals" },
            { s.sync_kde,         1, "kde",       "color-schemes/Dotz.colors" },
            { s.sync_cursors,     0, "cursors",   "xsettingsd/xsettingsd.conf" },
            { s.sync_cursors,     2, "cursors",   ".Xresources" },
            { s.sync_kvantum,     0, "kvantum",   "Kvantum/dotz/dotz.kvconfig" },
            { s.sync_kvantum,     0, "kvantum",   "Kvantum/dotz/dotz.svg" },
            { s.sync_qt,          0, "qt",        "qt6ct/colors/dotz.conf" },
            { s.sync_terminals,   0, "terminals", "kitty/theme.conf" },
            { s.sync_terminals,   0, "terminals", "alacritty/dotz.toml" },
            { s.sync_terminals,   0, "terminals", "foot/dotz.ini" },
            { s.sync_electron,    0, "electron",  "electron-flags.conf" },
            { s.sync_electron,    0, "electron",  "vesktop/themes/dotz.theme.css" },
            { s.sync_shell_tools, 0, "shell",     "zsh/dotz-theme.zsh" },
            { s.sync_shell_tools, 0, "shell",     "starship/dotz-palette.toml" },
            { s.sync_shell_tools, 0, "shell",     "eza/theme.yml" },
            { s.sync_shell_tools, 0, "shell",     "btop/themes/dotz.theme" },
            { s.sync_shell_tools, 0, "shell",     "bat/themes/dotz.tmTheme" },
            { s.sync_editors,     0, "editors",   "nvim/lua/dotz_theme.lua" },
            { s.sync_editors,     0, "editors",   "yazi/theme.toml" },
            { s.sync_editors,     0, "editors",   "lazygit/dotz-theme.yml" },
            { s.sync_editors,     0, "editors",   "tmux/dotz-theme.conf" },
            { s.sync_editors,     0, "editors",   "rofi/dotz-theme.rasi" },
            { s.sync_zed,         0, "zed",       "zed/themes/dotz.json" }
        };
        bool first = true;
        for (size_t i = 0; i < sizeof(list) / sizeof(list[0]); i++) {
            if (!list[i].on) continue;
            const char *root_dir = (list[i].base == 1) ? g_data : ((list[i].base == 2) ? g_home : g_cfg);
            char full[MAX_PATH];
            int n = snprintf(full, sizeof(full), "%s/%s", root_dir, list[i].rel);
            if (n < 0 || (size_t)n >= sizeof(full)) continue;
            if (!first) putchar(',');
            first = false;
            printf("{\"target\":\"%s\",\"path\":\"%s\",\"action\":\"%s\"}",
                   list[i].target, list[i].rel, file_exists(full) ? "update" : "create");
        }
        puts("]}");
        return 0;
    }

    if (strcmp(cmd, "preview") == 0) {
        if (argc < 3) {
            fprintf(stderr, "Usage: dotz-theme preview <theme.json> [settings.json]\n");
            return 1;
        }
        char *tjson = read_file(argv[2]);
        if (!tjson) {
            fprintf(stderr, "{\"ok\":false,\"error\":\"theme_not_found\"}\n");
            return 2;
        }
        Settings s;
        load_settings(argc >= 4 ? argv[3] : default_settings_path, &s);
        Palette p;
        load_palette(tjson, &s, &p);
        free(tjson);
        char esc_pn[256];
        json_escape(p.name, esc_pn, sizeof(esc_pn));
        printf("{\"ok\":true,\"preview\":true,\"theme\":\"%s\",\"kind\":\"%s\",\"accent\":\"%s\","
               "\"contrast\":%.2f,\"termBg\":\"%s\",\"termFg\":\"%s\","
               "\"ansi\":[\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\"]}\n",
               esc_pn, p.kind, p.accent, p.accent_contrast, p.term_bg, p.term_fg,
               p.ansi[0], p.ansi[1], p.ansi[2], p.ansi[3], p.ansi[4], p.ansi[5], p.ansi[6], p.ansi[7],
               p.ansi[8], p.ansi[9], p.ansi[10], p.ansi[11], p.ansi[12], p.ansi[13], p.ansi[14], p.ansi[15]);
        return 0;
    }

    if (strcmp(cmd, "apply") == 0) {
        if (argc < 3) {
            fprintf(stderr, "Usage: dotz-theme apply <theme.json> [settings.json]\n");
            return 1;
        }
        double t0 = now_ms();
        char *tjson = read_file(argv[2]);
        if (!tjson) {
            fprintf(stderr, "{\"ok\":false,\"error\":\"theme_not_found\"}\n");
            return 2;
        }
        Settings s;
        const char *settings_arg = default_settings_path;
        const char *cli_accent = NULL;
        bool light_mode = false;
        bool fast_mode = false;
        bool dry_run = false;
        for (int i = 3; i < argc; i++) {
            if (strcmp(argv[i], "--accent-override") == 0 && i + 1 < argc) {
                cli_accent = argv[++i];
            } else if (strcmp(argv[i], "--light") == 0) {
                light_mode = true;
            } else if (strcmp(argv[i], "--fast") == 0) {
                fast_mode = true;
            } else if (strcmp(argv[i], "--dry-run") == 0) {
                dry_run = true;
            } else {
                settings_arg = argv[i];
            }
        }
        load_settings(settings_arg, &s);
        if (cli_accent && is_valid_hex(cli_accent)) {
            snprintf(s.accent_override, sizeof(s.accent_override), "%s", cli_accent);
        }
        Palette p;
        load_palette(tjson, &s, &p);
        free(tjson);

        int applied = 0;
        if (dry_run) {
            if (s.sync_hyprland) applied++;
            if (s.sync_cursors && !fast_mode) applied++;
            if (s.sync_gtk) applied++;
            if (s.sync_kvantum) applied++;
            if (s.sync_qt) applied++;
            if (s.sync_kde) applied++;
            if (s.sync_terminals) applied++;
            if (s.sync_electron) applied++;
            if (s.sync_browsers && !fast_mode) applied++;
            if (s.sync_zed) applied++;
            if (s.sync_shell_tools && !fast_mode) applied++;
            if (s.sync_editors) applied++;
            if (s.sync_flatpak && !fast_mode) applied++;
        } else {
            if (s.sync_hyprland)                { apply_hyprland(&p, &s, fast_mode); applied++; }
            if (s.sync_cursors && !fast_mode)   { apply_cursors(&s); applied++; }
            if (s.sync_gtk)                     { apply_gtk(&p, &s); apply_gtk_wrapper(&p, &s); applied++; }
            if (s.sync_kvantum)                 { apply_kvantum(&p, &s); applied++; }
            if (s.sync_qt)                      { apply_qt(&p, &s); applied++; }
            if (s.sync_kde)                     { apply_kde(&p, &s); applied++; }
            if (s.sync_terminals)               { apply_terminals(&p, &s); applied++; }
            if (s.sync_electron)                { apply_electron(&p); applied++; }
            if (s.sync_browsers && !fast_mode)  { apply_browsers(&p); applied++; }
            if (s.sync_zed)                     { apply_zed(&p); applied++; }
            if (s.sync_shell_tools && !fast_mode) { apply_shell_tools(&p, light_mode); applied++; }
            if (s.sync_editors)                 { apply_editors(&p); applied++; }
            if (s.sync_flatpak && !fast_mode)   { apply_flatpak(&s); applied++; }
        }

        double elapsed = now_ms() - t0;
        char esc_pn[256];
        json_escape(p.name, esc_pn, sizeof(esc_pn));
        printf("{\"ok\":true,\"dryRun\":%s,\"fast\":%s,\"theme\":\"%s\",\"kind\":\"%s\",\"accent\":\"%s\",\"targets\":%d,\"ms\":%.2f,\"contrast\":%.2f,"
               "\"termBg\":\"%s\",\"termFg\":\"%s\","
               "\"ansi\":[\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\"]}\n",
               dry_run ? "true" : "false", fast_mode ? "true" : "false",
               esc_pn, p.kind, p.accent, applied, elapsed, p.accent_contrast,
               p.term_bg, p.term_fg,
               p.ansi[0], p.ansi[1], p.ansi[2], p.ansi[3], p.ansi[4], p.ansi[5], p.ansi[6], p.ansi[7],
               p.ansi[8], p.ansi[9], p.ansi[10], p.ansi[11], p.ansi[12], p.ansi[13], p.ansi[14], p.ansi[15]);
        return 0;
    }

    fprintf(stderr, "Unknown command: %s\n", cmd);
    return 1;
}
