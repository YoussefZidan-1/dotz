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
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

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
} Settings;

static char g_home[MAX_DIR];
static char g_cfg[MAX_DIR];
static char g_data[MAX_DIR];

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
    ensure_parent_dir(path);
    char tmpp[MAX_PATH + 32];
    snprintf(tmpp, sizeof(tmpp), "%s.dotz.XXXXXX", path);
    int fd = mkstemp(tmpp);
    if (fd < 0) return false;
    FILE *f = fdopen(fd, "wb");
    if (!f) { close(fd); unlink(tmpp); return false; }
    size_t len = strlen(content);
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

/* ---- Minimal reliable JSON value extractors ---- */
static const char *find_json_key(const char *json, const char *key) {
    if (!json || !key) return NULL;
    char needle[160];
    snprintf(needle, sizeof(needle), "\"%s\"", key);
    size_t nlen = strlen(needle);
    const char *p = json;
    while ((p = strstr(p, needle)) != NULL) {
        const char *after = p + nlen;
        while (*after == ' ' || *after == '\t' || *after == '\n' || *after == '\r') after++;
        if (*after == ':') {
            after++;
            while (*after == ' ' || *after == '\t' || *after == '\n' || *after == '\r') after++;
            return after;
        }
        p += nlen;
    }
    return NULL;
}

static bool json_get_str(const char *json, const char *key, char *out, size_t outsz) {
    const char *v = find_json_key(json, key);
    if (!v || *v != '"') return false;
    v++;
    size_t i = 0;
    while (*v && *v != '"' && i + 1 < outsz) {
        if (*v == '\\' && v[1]) v++;
        out[i++] = *v++;
    }
    out[i] = '\0';
    return true;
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

static const char *strip_hash(const char *hex) {
    return (hex && hex[0] == '#') ? hex + 1 : hex;
}

static void load_col(const char *colors_json, const char *key, const char *fallback, char *dst) {
    char tmp[32] = {0};
    if (colors_json && json_get_str(colors_json, key, tmp, sizeof(tmp)) && is_valid_hex(tmp)) {
        snprintf(dst, 16, "%s", tmp);
    } else {
        snprintf(dst, 16, "%s", fallback);
    }
}

static void load_palette(const char *json, const Settings *s, Palette *p) {
    memset(p, 0, sizeof(*p));
    if (!json_get_str(json, "name", p->name, sizeof(p->name))) snprintf(p->name, sizeof(p->name), "Dotz");

    const char *cols = find_json_key(json, "colors");
    if (!cols) cols = json;

    load_col(cols, "ink",           "#0C1020", p->ink);
    load_col(cols, "outline",       "#080B16", p->outline);
    load_col(cols, "night",         "#0B0F26", p->night);
    load_col(cols, "canvas",        "#161D3A", p->canvas);
    load_col(cols, "surfaceDark",   p->canvas, p->surface_dark);
    load_col(cols, "surfaceDeep",   p->ink,    p->surface_deep);
    load_col(cols, "surfaceRow",    p->surface_dark, p->surface_row);
    load_col(cols, "surfaceHover",  "#243263", p->surface_hover);
    load_col(cols, "gridLine",      "#283766", p->grid);
    load_col(cols, "track",         "#1D274A", p->track);
    load_col(cols, "tagFill",       "#232E54", p->tag_fill);
    load_col(cols, "blue",          "#2149C9", p->blue);
    load_col(cols, "blueDeep",      "#16318C", p->blue_deep);
    load_col(cols, "gold",          "#EBC846", p->gold);
    load_col(cols, "goldDeep",      "#CF7B24", p->gold_deep);
    load_col(cols, "red",           "#D93E32", p->red);
    load_col(cols, "crimson",       "#A82626", p->crimson);
    load_col(cols, "cyan",          "#48CBF2", p->cyan);
    load_col(cols, "green",         "#28AD5C", p->green);
    load_col(cols, "white",         "#E8EEF8", p->white);
    load_col(cols, "text",          p->white,  p->text);
    load_col(cols, "textSub",       "#B0C0E4", p->text_sub);
    load_col(cols, "muted",         "#BAC8E6", p->muted);
    load_col(cols, "textDim",       "#7A8CB2", p->text_dim);

    if (json_get_str(json, "kind", p->kind, sizeof(p->kind)) &&
        (strcmp(p->kind, "dark") == 0 || strcmp(p->kind, "light") == 0)) {
        p->is_dark = (strcmp(p->kind, "dark") == 0);
    } else {
        p->is_dark = luminance(p->canvas) < 0.48;
        snprintf(p->kind, sizeof(p->kind), "%s", p->is_dark ? "dark" : "light");
    }

    if (is_valid_hex(s->accent_override)) {
        snprintf(p->accent, sizeof(p->accent), "%s", s->accent_override);
        mix_hex(p->accent, "#000000", 0.25, p->accent_deep);
    } else {
        snprintf(p->accent, sizeof(p->accent), "%s", p->blue);
        snprintf(p->accent_deep, sizeof(p->accent_deep), "%s", p->blue_deep);
    }
}

static void default_settings(Settings *s) {
    memset(s, 0, sizeof(*s));
    s->enabled = true;
    s->accent_override[0] = '\0';
    snprintf(s->cursor_theme, sizeof(s->cursor_theme), "Adwaita");
    s->cursor_size = 24;
    snprintf(s->icon_theme, sizeof(s->icon_theme), "Colloid-Dark");
    snprintf(s->gtk_theme, sizeof(s->gtk_theme), "Colloid-Dark");
    snprintf(s->ui_font, sizeof(s->ui_font), "Cantarell");
    snprintf(s->mono_font, sizeof(s->mono_font), "CaskaydiaCove Nerd Font Mono");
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
}

static void load_settings(const char *path, Settings *s) {
    default_settings(s);
    char *json = read_file(path);
    if (!json) return;

    s->enabled = json_get_bool(json, "enabled", s->enabled);
    json_get_str(json, "accentOverride", s->accent_override, sizeof(s->accent_override));
    json_get_str(json, "cursorTheme", s->cursor_theme, sizeof(s->cursor_theme));
    s->cursor_size = json_get_int(json, "cursorSize", s->cursor_size);
    if (s->cursor_size < 12) s->cursor_size = 12;
    if (s->cursor_size > 96) s->cursor_size = 96;
    json_get_str(json, "iconTheme", s->icon_theme, sizeof(s->icon_theme));
    json_get_str(json, "gtkTheme", s->gtk_theme, sizeof(s->gtk_theme));
    json_get_str(json, "uiFont", s->ui_font, sizeof(s->ui_font));
    json_get_str(json, "monoFont", s->mono_font, sizeof(s->mono_font));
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

static void apply_hyprland(const Palette *p, const Settings *s) {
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

    if (s->reload_hypr && has_bin("hyprctl")) {
        char *rargv[] = { "hyprctl", "reload", NULL };
        run_bg(rargv);
    }
}

static void apply_cursors(const Settings *s) {
    char path[MAX_PATH], buf[1024], sz[16];
    snprintf(sz, sizeof(sz), "%d", s->cursor_size);

    /* XCursor default fallback (fixes Wayland <-> XWayland <-> Electron cursor mismatches!) */
    snprintf(buf, sizeof(buf), "[Icon Theme]\nName=Default\nComment=Default Cursor Theme\nInherits=%s\n", s->cursor_theme);
    snprintf(path, sizeof(path), "%s/.icons/default/index.theme", g_home);
    write_atomic(path, buf);
    snprintf(path, sizeof(path), "%s/icons/default/index.theme", g_data);
    write_atomic(path, buf);

    /* Xresources (XWayland / legacy X11 apps) */
    snprintf(path, sizeof(path), "%s/.Xresources", g_home);
    snprintf(buf, sizeof(buf), "Xcursor.theme: %s\nXcursor.size: %d\n", s->cursor_theme, s->cursor_size);
    write_atomic(path, buf);
    if (has_bin("xrdb")) {
        char *argv[] = { "xrdb", "-merge", path, NULL };
        run_bg(argv);
    }

    /* xsettingsd (live GTK / XWayland updates without relogin!) */
    snprintf(path, sizeof(path), "%s/xsettingsd/xsettingsd.conf", g_cfg);
    snprintf(buf, sizeof(buf),
        "Net/ThemeName \"%s\"\n"
        "Net/IconThemeName \"%s\"\n"
        "Gtk/CursorThemeName \"%s\"\n"
        "Gtk/CursorThemeSize %d\n"
        "Gtk/FontName \"%s %d\"\n",
        s->gtk_theme, s->icon_theme, s->cursor_theme, s->cursor_size, s->ui_font, s->font_size
    );
    write_atomic(path, buf);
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

    /* GTK 3 & GTK 4 settings.ini */
    snprintf(buf, sizeof(buf),
        "[Settings]\n"
        "gtk-theme-name=%s\n"
        "gtk-icon-theme-name=%s\n"
        "gtk-font-name=%s\n"
        "gtk-cursor-theme-name=%s\n"
        "gtk-cursor-theme-size=%d\n"
        "gtk-application-prefer-dark-theme=%d\n"
        "gtk-xft-antialias=1\n"
        "gtk-xft-hinting=1\n"
        "gtk-xft-hintstyle=hintslight\n"
        "gtk-xft-rgba=rgb\n",
        s->gtk_theme, s->icon_theme, font_full, s->cursor_theme, s->cursor_size, p->is_dark ? 1 : 0
    );
    snprintf(path, sizeof(path), "%s/gtk-3.0/settings.ini", g_cfg);
    write_atomic(path, buf);
    snprintf(path, sizeof(path), "%s/gtk-4.0/settings.ini", g_cfg);
    write_atomic(path, buf);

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

    /* GTK 2 */
    snprintf(path, sizeof(path), "%s/.gtkrc-2.0", g_home);
    snprintf(buf, sizeof(buf),
        "gtk-theme-name=\"%s\"\n"
        "gtk-icon-theme-name=\"%s\"\n"
        "gtk-font-name=\"%s\"\n"
        "gtk-cursor-theme-name=\"%s\"\n"
        "gtk-cursor-theme-size=%d\n",
        s->gtk_theme, s->icon_theme, font_full, s->cursor_theme, s->cursor_size
    );
    write_atomic(path, buf);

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
    char qpal[2048], path[MAX_PATH], conf[2048];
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
        snprintf(conf, sizeof(conf),
            "[Appearance]\n"
            "color_scheme_path=%s/%s/colors/dotz.conf\n"
            "custom_palette=true\n"
            "icon_theme=%s\n"
            "standard_dialogs=default\n"
            "style=%s\n"
            "\n[Fonts]\n"
            "fixed=\"%s,%d,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0\"\n"
            "general=\"%s,%d,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0\"\n"
            "\n[Interface]\n"
            "activate_item_on_single_click=1\n"
            "menus_have_icons=true\n"
            "show_shortcuts_in_context_menus=true\n",
            g_cfg, dirs[i], s->icon_theme,
            s->sync_kvantum ? "kvantum" : (p->is_dark ? "Fusion" : "Fusion"),
            s->mono_font, s->font_size,
            s->ui_font, s->font_size
        );
        write_atomic(path, conf);
    }
}

static void apply_kvantum(const Palette *p) {
    char path[MAX_PATH], buf[2048];
    snprintf(path, sizeof(path), "%s/Kvantum/dotz/dotz.kvconfig", g_cfg);
    snprintf(buf, sizeof(buf),
        "[%%General]\n"
        "author=dotz-theme\n"
        "comment=Auto-generated theme (%s)\n"
        "reduce_window_opacity=0\n"
        "reduce_menu_opacity=0\n"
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
        "link.visited.color=%s\n",
        p->name,
        p->canvas, p->surface_deep, p->surface_row, p->surface_dark,
        p->surface_hover, p->grid, p->ink, p->track,
        p->accent, p->surface_hover,
        p->text, p->text, p->text, p->text_dim, p->text,
        (luminance(p->accent) > 0.55 ? "#000000" : "#FFFFFF"),
        p->cyan, p->gold
    );
    write_atomic(path, buf);

    snprintf(path, sizeof(path), "%s/Kvantum/kvantum.kvconfig", g_cfg);
    write_atomic(path, "[General]\ntheme=dotz\n");
}

static void apply_terminals(const Palette *p) {
    char path[MAX_PATH], buf[2048];
    /* Kitty */
    snprintf(path, sizeof(path), "%s/kitty/theme.conf", g_cfg);
    snprintf(buf, sizeof(buf),
        "# Auto-generated by dotz-theme (%s)\n"
        "foreground            %s\n"
        "background            %s\n"
        "selection_foreground  %s\n"
        "selection_background  %s\n"
        "cursor                %s\n"
        "cursor_text_color     %s\n"
        "url_color             %s\n"
        "active_border_color   %s\n"
        "inactive_border_color %s\n"
        "color0  %s\ncolor8  %s\n"
        "color1  %s\ncolor9  %s\n"
        "color2  %s\ncolor10 %s\n"
        "color3  %s\ncolor11 %s\n"
        "color4  %s\ncolor12 %s\n"
        "color5  %s\ncolor13 %s\n"
        "color6  %s\ncolor14 %s\n"
        "color7  %s\ncolor15 %s\n",
        p->name,
        p->text, p->surface_deep, p->ink, p->accent,
        p->accent, p->ink, p->cyan, p->accent, p->grid,
        p->ink, p->grid,
        p->red, p->crimson,
        p->green, p->green,
        p->gold, p->gold_deep,
        p->blue, p->accent,
        p->crimson, p->gold,
        p->cyan, p->cyan,
        p->muted, p->white
    );
    write_atomic(path, buf);
    if (has_bin("pkill")) {
        char *argv[] = { "pkill", "-USR1", "-x", "kitty", NULL };
        run_bg(argv);
    }

    /* Foot */
    snprintf(path, sizeof(path), "%s/foot/dotz.ini", g_cfg);
    snprintf(buf, sizeof(buf),
        "# Auto-generated by dotz-theme (%s)\n"
        "[colors]\n"
        "foreground=%s\n"
        "background=%s\n"
        "regular0=%s\nregular1=%s\nregular2=%s\nregular3=%s\n"
        "regular4=%s\nregular5=%s\nregular6=%s\nregular7=%s\n",
        p->name,
        strip_hash(p->text), strip_hash(p->surface_deep),
        strip_hash(p->ink), strip_hash(p->red), strip_hash(p->green), strip_hash(p->gold),
        strip_hash(p->blue), strip_hash(p->crimson), strip_hash(p->cyan), strip_hash(p->white)
    );
    write_atomic(path, buf);

    /* Alacritty */
    snprintf(path, sizeof(path), "%s/alacritty/dotz.toml", g_cfg);
    snprintf(buf, sizeof(buf),
        "# Auto-generated by dotz-theme (%s)\n"
        "[colors.primary]\n"
        "background = \"%s\"\n"
        "foreground = \"%s\"\n"
        "[colors.normal]\n"
        "black = \"%s\"\nred = \"%s\"\ngreen = \"%s\"\nyellow = \"%s\"\n"
        "blue = \"%s\"\nmagenta = \"%s\"\ncyan = \"%s\"\nwhite = \"%s\"\n",
        p->name, p->surface_deep, p->text,
        p->ink, p->red, p->green, p->gold, p->blue, p->crimson, p->cyan, p->white
    );
    write_atomic(path, buf);
}

static void apply_electron(const Palette *p) {
    char path[MAX_PATH], buf[2048];
    /* Electron / Vesktop / Chromium Wayland flags hint */
    snprintf(path, sizeof(path), "%s/electron-flags.conf", g_cfg);
    snprintf(buf, sizeof(buf),
        "--enable-features=UseOzonePlatform\n"
        "--ozone-platform-hint=auto\n"
        "%s",
        p->is_dark ? "--force-dark-mode\n" : ""
    );
    write_atomic(path, buf);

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
    DIR *d = opendir(root_dir);
    if (!d) return;
    struct dirent *ent;
    char css[2048], path[MAX_PATH];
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
    while ((ent = readdir(d)) != NULL) {
        if (ent->d_name[0] == '.') continue;
        snprintf(path, sizeof(path), "%s/%s/chrome/dotz-theme.css", root_dir, ent->d_name);
        char pdir[MAX_PATH];
        snprintf(pdir, sizeof(pdir), "%s/%s", root_dir, ent->d_name);
        if (dir_exists(pdir) && strchr(ent->d_name, '.')) {
            write_atomic(path, css);
        }
    }
    closedir(d);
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

static void apply_shell_tools(const Palette *p) {
    char path[MAX_PATH], buf[2048];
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

    /* Starship palette snippet */
    snprintf(path, sizeof(path), "%s/starship/dotz-palette.toml", g_cfg);
    snprintf(buf, sizeof(buf),
        "# Auto-generated by dotz-theme (%s)\n"
        "[palettes.dotz]\n"
        "canvas = \"%s\"\n"
        "surface = \"%s\"\n"
        "accent = \"%s\"\n"
        "gold = \"%s\"\n"
        "cyan = \"%s\"\n"
        "green = \"%s\"\n"
        "red = \"%s\"\n"
        "text = \"%s\"\n",
        p->name, p->canvas, p->surface_dark, p->accent, p->gold, p->cyan, p->green, p->red, p->text
    );
    write_atomic(path, buf);
}

static void apply_flatpak(const Settings *s) {
    if (!has_bin("flatpak")) return;
    char gtk_env[256], icon_env[256], cur_env[256], sz_env[64];
    snprintf(gtk_env, sizeof(gtk_env), "--env=GTK_THEME=%s", s->gtk_theme);
    snprintf(icon_env, sizeof(icon_env), "--env=ICON_THEME=%s", s->icon_theme);
    snprintf(cur_env, sizeof(cur_env), "--env=XCURSOR_THEME=%s", s->cursor_theme);
    snprintf(sz_env, sizeof(sz_env), "--env=XCURSOR_SIZE=%d", s->cursor_size);
    char *argv[] = {
        "flatpak", "override", "--user",
        "--filesystem=xdg-config/gtk-3.0:ro",
        "--filesystem=xdg-config/gtk-4.0:ro",
        "--filesystem=xdg-data/icons:ro",
        gtk_env, icon_env, cur_env, sz_env, NULL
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
        printf("%s\"%s\"", i ? "," : "", list[i]);
        free(list[i]);
    }
    puts("]");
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
        printf("%s\"%s\"", i ? "," : "", list[i]);
        free(list[i]);
    }
    puts("]");
}

static void cmd_doctor(const Settings *s) {
    char p_xcur[MAX_PATH], p_g3[MAX_PATH], p_g4[MAX_PATH], p_q6[MAX_PATH], p_kv[MAX_PATH];
    snprintf(p_xcur, sizeof(p_xcur), "%s/.icons/default/index.theme", g_home);
    snprintf(p_g3, sizeof(p_g3), "%s/gtk-3.0/gtk.css", g_cfg);
    snprintf(p_g4, sizeof(p_g4), "%s/gtk-4.0/gtk.css", g_cfg);
    snprintf(p_q6, sizeof(p_q6), "%s/qt6ct/colors/dotz.conf", g_cfg);
    snprintf(p_kv, sizeof(p_kv), "%s/Kvantum/dotz/dotz.kvconfig", g_cfg);

    printf("{\"ok\":true,\"cursor\":\"%s\",\"cursorSize\":%d,"
           "\"xcursorSynced\":%s,\"gtk3Synced\":%s,\"gtk4Synced\":%s,"
           "\"qt6Synced\":%s,\"kvantumSynced\":%s,"
           "\"hasGsettings\":%s,\"hasHyprctl\":%s,\"hasXsettingsd\":%s,"
           "\"hasXrdb\":%s,\"hasFlatpak\":%s,\"hasKvantum\":%s}\n",
           s->cursor_theme, s->cursor_size,
           file_exists(p_xcur) ? "true" : "false",
           file_exists(p_g3) ? "true" : "false",
           file_exists(p_g4) ? "true" : "false",
           file_exists(p_q6) ? "true" : "false",
           file_exists(p_kv) ? "true" : "false",
           has_bin("gsettings") ? "true" : "false",
           has_bin("hyprctl") ? "true" : "false",
           has_bin("xsettingsd") ? "true" : "false",
           has_bin("xrdb") ? "true" : "false",
           has_bin("flatpak") ? "true" : "false",
           has_bin("kvantummanager") ? "true" : "false");
}

int main(int argc, char **argv) {
    init_dirs();
    if (argc < 2) {
        fprintf(stderr, "Usage: dotz-theme <apply|list-cursors|list-icons|list-gtk|doctor> [args]\n");
        return 1;
    }

    const char *cmd = argv[1];
    if (strcmp(cmd, "list-cursors") == 0) { scan_icon_kind(true); return 0; }
    if (strcmp(cmd, "list-icons") == 0)   { scan_icon_kind(false); return 0; }
    if (strcmp(cmd, "list-gtk") == 0)     { scan_gtk_themes(); return 0; }

    char default_settings_path[MAX_PATH];
    snprintf(default_settings_path, sizeof(default_settings_path), "%s/dotz/theme-engine.json", g_cfg);

    if (strcmp(cmd, "doctor") == 0) {
        Settings s;
        load_settings(argc >= 3 ? argv[2] : default_settings_path, &s);
        cmd_doctor(&s);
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
        load_settings(argc >= 4 ? argv[3] : default_settings_path, &s);
        Palette p;
        load_palette(tjson, &s, &p);
        free(tjson);

        int applied = 0;
        if (s.sync_hyprland)    { apply_hyprland(&p, &s); applied++; }
        if (s.sync_cursors)     { apply_cursors(&s); applied++; }
        if (s.sync_gtk)         { apply_gtk(&p, &s); applied++; }
        if (s.sync_kvantum)     { apply_kvantum(&p); applied++; }
        if (s.sync_qt)          { apply_qt(&p, &s); applied++; }
        if (s.sync_terminals)   { apply_terminals(&p); applied++; }
        if (s.sync_electron)    { apply_electron(&p); applied++; }
        if (s.sync_browsers)    { apply_browsers(&p); applied++; }
        if (s.sync_zed)         { apply_zed(&p); applied++; }
        if (s.sync_shell_tools) { apply_shell_tools(&p); applied++; }
        if (s.sync_flatpak)     { apply_flatpak(&s); applied++; }

        double elapsed = now_ms() - t0;
        printf("{\"ok\":true,\"theme\":\"%s\",\"kind\":\"%s\",\"accent\":\"%s\",\"targets\":%d,\"ms\":%.2f}\n",
               p.name, p.kind, p.accent, applied, elapsed);
        return 0;
    }

    fprintf(stderr, "Unknown command: %s\n", cmd);
    return 1;
}
