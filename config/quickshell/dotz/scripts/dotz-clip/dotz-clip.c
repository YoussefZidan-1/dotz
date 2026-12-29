/*
 * dotz-clip: Native C11 clipboard image, thumbnail, dominant-color, OCR, QR, and prune helper.
 *
 * Replaces clip-helper.py in the hot path (eliminates ~150ms Python/Pillow cold start
 * and ~45MB RSS peak on every copied image/screenshot). Uses only the standard dotz C11
 * dependencies: libpng, libjpeg, libwebp, libsodium, and -lm.
 *
 * Subcommands:
 *   dotz-clip save-image <mime>   Read PNG/JPEG/WebP bytes from stdin, save 0600 PNG + thumb.
 *   dotz-clip ocr <image_path>    Extract text locally via `tesseract` (no shell).
 *   dotz-clip qr <out_path>       Read text from stdin, write 0600 QR PNG via `qrencode`.
 *   dotz-clip prune               Read JSON array of active paths from stdin, delete orphans.
 */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <png.h>
#include <poll.h>
#include <signal.h>
#include <sodium.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include <jpeglib.h>
#include <setjmp.h>
#include <webp/decode.h>

#define MAX_IMAGE_BYTES (25UL * 1024UL * 1024UL)
#define MAX_STDIN_TEXT  (2UL * 1024UL * 1024UL)
#define MAX_PIXELS      (40UL * 1000UL * 1000UL)
#define THUMB_MAX_W     480
#define THUMB_MAX_H     360

typedef struct {
    int w, h;
    bool has_alpha;
    unsigned char *rgba; /* 4 bytes per pixel */
} Image;

static void img_free(Image *im) {
    if (im && im->rgba) {
        free(im->rgba);
        im->rgba = NULL;
    }
    if (im) {
        im->w = 0;
        im->h = 0;
        im->has_alpha = false;
    }
}

static void json_print_escaped(const char *s, size_t n) {
    putchar('"');
    for (size_t i = 0; i < n; i++) {
        unsigned char c = (unsigned char)s[i];
        switch (c) {
            case '"':  fputs("\\\"", stdout); break;
            case '\\': fputs("\\\\", stdout); break;
            case '\b': fputs("\\b", stdout);  break;
            case '\f': fputs("\\f", stdout);  break;
            case '\n': fputs("\\n", stdout);  break;
            case '\r': fputs("\\r", stdout);  break;
            case '\t': fputs("\\t", stdout);  break;
            default:
                if (c < 0x20) {
                    printf("\\u%04x", (unsigned)c);
                } else {
                    putchar((int)c);
                }
                break;
        }
    }
    putchar('"');
}

static bool mkdir_p_0700(const char *path) {
    char tmp[1024];
    int len = snprintf(tmp, sizeof(tmp), "%s", path);
    if (len <= 0 || (size_t)len >= sizeof(tmp)) return false;
    for (char *p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = '\0';
            if (mkdir(tmp, 0700) != 0 && errno != EEXIST) return false;
            *p = '/';
        }
    }
    return mkdir(tmp, 0700) == 0 || errno == EEXIST;
}

static bool get_dirs(char *data_dir, size_t dsz, char *thumb_dir, size_t tsz) {
    const char *xdg_data = getenv("XDG_DATA_HOME");
    const char *xdg_cache = getenv("XDG_CACHE_HOME");
    const char *home = getenv("HOME");
    if (!home) home = "";
    int n1, n2;
    if (xdg_data && xdg_data[0]) {
        n1 = snprintf(data_dir, dsz, "%s/dotz/clipboard-images", xdg_data);
    } else {
        n1 = snprintf(data_dir, dsz, "%s/.local/share/dotz/clipboard-images", home);
    }
    if (xdg_cache && xdg_cache[0]) {
        n2 = snprintf(thumb_dir, tsz, "%s/dotz/clipboard-thumbs", xdg_cache);
    } else {
        n2 = snprintf(thumb_dir, tsz, "%s/.cache/dotz/clipboard-thumbs", home);
    }
    return n1 > 0 && (size_t)n1 < dsz && n2 > 0 && (size_t)n2 < tsz;
}

static unsigned char *read_stream_all(FILE *fp, size_t max_bytes, size_t *out_len) {
    size_t cap = 65536, len = 0;
    unsigned char *buf = malloc(cap);
    if (!buf) return NULL;
    for (;;) {
        if (len >= cap) {
            if (cap >= max_bytes) {
                free(buf);
                return NULL;
            }
            size_t ncap = cap * 2;
            if (ncap > max_bytes) ncap = max_bytes;
            unsigned char *nb = realloc(buf, ncap);
            if (!nb) { free(buf); return NULL; }
            buf = nb;
            cap = ncap;
        }
        size_t want = cap - len;
        size_t got = fread(buf + len, 1, want, fp);
        len += got;
        if (got < want) {
            if (ferror(fp)) { free(buf); return NULL; }
            break;
        }
    }
    if (len >= max_bytes) {
        int ch = fgetc(fp);
        if (ch != EOF) { free(buf); return NULL; }
    }
    *out_len = len;
    return buf;
}

static bool has_magic_png(const unsigned char *b, size_t n) {
    static const unsigned char sig[8] = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};
    return n >= 8 && memcmp(b, sig, 8) == 0;
}

static bool has_magic_jpeg(const unsigned char *b, size_t n) {
    return n >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;
}

static bool has_magic_webp(const unsigned char *b, size_t n) {
    return n >= 12 && memcmp(b, "RIFF", 4) == 0 && memcmp(b + 8, "WEBP", 4) == 0;
}

static bool has_svg_head(const unsigned char *b, size_t n) {
    size_t i = 0;
    while (i < n && i < 64 && (b[i] == ' ' || b[i] == '\t' || b[i] == '\r' || b[i] == '\n')) i++;
    if (n - i >= 4 && strncasecmp((const char *)b + i, "<svg", 4) == 0) return true;
    if (n - i >= 5 && strncasecmp((const char *)b + i, "<?xml", 5) == 0) return true;
    return false;
}

/* ---- In-memory PNG decoder ---- */
typedef struct {
    const unsigned char *data;
    size_t size;
    size_t pos;
} MemReader;

static void png_mem_read(png_structp png_ptr, png_bytep out, png_size_t count) {
    MemReader *r = (MemReader *)png_get_io_ptr(png_ptr);
    if (!r || r->pos + count > r->size) {
        png_error(png_ptr, "unexpected EOF");
        return;
    }
    memcpy(out, r->data + r->pos, count);
    r->pos += count;
}

static bool decode_png_mem(const unsigned char *data, size_t size, Image *out) {
    png_structp png = png_create_read_struct(PNG_LIBPNG_VER_STRING, NULL, NULL, NULL);
    if (!png) return false;
    png_infop info = png_create_info_struct(png);
    if (!info) { png_destroy_read_struct(&png, NULL, NULL); return false; }
    png_bytep *rows = NULL;
    unsigned char *rgba = NULL;
    MemReader mr = {data, size, 0};

    if (setjmp(png_jmpbuf(png))) {
        free(rows);
        free(rgba);
        png_destroy_read_struct(&png, &info, NULL);
        return false;
    }

    png_set_read_fn(png, &mr, png_mem_read);
    png_read_info(png, info);

    png_uint_32 w = png_get_image_width(png, info);
    png_uint_32 h = png_get_image_height(png, info);
    int ctype = png_get_color_type(png, info);
    int bdepth = png_get_bit_depth(png, info);
    if (w == 0 || h == 0 || (unsigned long)w * (unsigned long)h > MAX_PIXELS) {
        png_destroy_read_struct(&png, &info, NULL);
        return false;
    }

    bool has_alpha = (ctype & PNG_COLOR_MASK_ALPHA) != 0 || png_get_valid(png, info, PNG_INFO_tRNS);
    if (bdepth == 16) png_set_strip_16(png);
    if (ctype == PNG_COLOR_TYPE_PALETTE) png_set_palette_to_rgb(png);
    if (ctype == PNG_COLOR_TYPE_GRAY && bdepth < 8) png_set_expand_gray_1_2_4_to_8(png);
    if (png_get_valid(png, info, PNG_INFO_tRNS)) png_set_tRNS_to_alpha(png);
    if (ctype == PNG_COLOR_TYPE_GRAY || ctype == PNG_COLOR_TYPE_GRAY_ALPHA) png_set_gray_to_rgb(png);
    if (ctype == PNG_COLOR_TYPE_RGB || ctype == PNG_COLOR_TYPE_GRAY || ctype == PNG_COLOR_TYPE_PALETTE) {
        png_set_filler(png, 0xFF, PNG_FILLER_AFTER);
    }
    png_read_update_info(png, info);

    size_t rowbytes = (size_t)w * 4;
    rgba = malloc(rowbytes * (size_t)h);
    rows = malloc(sizeof(png_bytep) * (size_t)h);
    if (!rgba || !rows) {
        free(rows);
        free(rgba);
        png_destroy_read_struct(&png, &info, NULL);
        return false;
    }
    for (png_uint_32 y = 0; y < h; y++) rows[y] = rgba + (size_t)y * rowbytes;
    png_read_image(png, rows);
    free(rows);
    png_destroy_read_struct(&png, &info, NULL);

    out->w = (int)w;
    out->h = (int)h;
    out->has_alpha = has_alpha;
    out->rgba = rgba;
    return true;
}

/* ---- In-memory JPEG decoder ---- */
struct JpegErr {
    struct jpeg_error_mgr pub;
    jmp_buf env;
};

static void jpeg_err_exit(j_common_ptr cinfo) {
    struct JpegErr *err = (struct JpegErr *)cinfo->err;
    longjmp(err->env, 1);
}

static bool decode_jpeg_mem(const unsigned char *data, size_t size, Image *out) {
    struct jpeg_decompress_struct cinfo;
    struct JpegErr jerr;
    unsigned char *rgba = NULL;
    unsigned char *rowbuf = NULL;

    cinfo.err = jpeg_std_error(&jerr.pub);
    jerr.pub.error_exit = jpeg_err_exit;
    if (setjmp(jerr.env)) {
        free(rowbuf);
        free(rgba);
        jpeg_destroy_decompress(&cinfo);
        return false;
    }

    jpeg_create_decompress(&cinfo);
    jpeg_mem_src(&cinfo, data, size);
    if (jpeg_read_header(&cinfo, TRUE) != JPEG_HEADER_OK) {
        jpeg_destroy_decompress(&cinfo);
        return false;
    }
    cinfo.out_color_space = JCS_RGB;
    jpeg_start_decompress(&cinfo);

    unsigned long w = cinfo.output_width;
    unsigned long h = cinfo.output_height;
    if (w == 0 || h == 0 || w * h > MAX_PIXELS) {
        jpeg_destroy_decompress(&cinfo);
        return false;
    }

    rgba = malloc(w * h * 4);
    rowbuf = malloc(w * 3);
    if (!rgba || !rowbuf) {
        free(rowbuf);
        free(rgba);
        jpeg_destroy_decompress(&cinfo);
        return false;
    }

    while (cinfo.output_scanline < h) {
        unsigned long y = cinfo.output_scanline;
        JSAMPROW ptrs[1] = {rowbuf};
        jpeg_read_scanlines(&cinfo, ptrs, 1);
        unsigned char *dst = rgba + y * w * 4;
        for (unsigned long x = 0; x < w; x++) {
            dst[x * 4 + 0] = rowbuf[x * 3 + 0];
            dst[x * 4 + 1] = rowbuf[x * 3 + 1];
            dst[x * 4 + 2] = rowbuf[x * 3 + 2];
            dst[x * 4 + 3] = 255;
        }
    }
    jpeg_finish_decompress(&cinfo);
    jpeg_destroy_decompress(&cinfo);
    free(rowbuf);

    out->w = (int)w;
    out->h = (int)h;
    out->has_alpha = false;
    out->rgba = rgba;
    return true;
}

/* ---- In-memory WebP decoder ---- */
static bool decode_webp_mem(const unsigned char *data, size_t size, Image *out) {
    int w = 0, h = 0;
    if (!WebPGetInfo(data, size, &w, &h)) return false;
    if (w <= 0 || h <= 0 || (unsigned long)w * (unsigned long)h > MAX_PIXELS) return false;
    unsigned char *raw = WebPDecodeRGBA(data, size, &w, &h);
    if (!raw) return false;
    size_t n = (size_t)w * (size_t)h;
    unsigned char *rgba = malloc(n * 4);
    if (!rgba) { WebPFree(raw); return false; }
    memcpy(rgba, raw, n * 4);
    WebPFree(raw);

    bool has_alpha = false;
    for (size_t i = 0; i < n; i++) {
        if (rgba[i * 4 + 3] < 250) { has_alpha = true; break; }
    }
    out->w = w;
    out->h = h;
    out->has_alpha = has_alpha;
    out->rgba = rgba;
    return true;
}

/* ---- Atomic 0600 PNG writer ---- */
static bool write_png_atomic(const char *out_path, const Image *im) {
    char tmp_path[1100];
    char dir[1024];
    int dn = snprintf(dir, sizeof(dir), "%s", out_path);
    if (dn <= 0 || (size_t)dn >= sizeof(dir)) return false;
    char *slash = strrchr(dir, '/');
    if (slash) *slash = '\0';
    else strcpy(dir, ".");

    int tn = snprintf(tmp_path, sizeof(tmp_path), "%s/.dotz-clip-XXXXXX", dir);
    if (tn <= 0 || (size_t)tn >= sizeof(tmp_path)) return false;

    int fd = mkstemp(tmp_path);
    if (fd < 0) return false;
    (void)fchmod(fd, 0600);
    FILE *fp = fdopen(fd, "wb");
    if (!fp) { close(fd); unlink(tmp_path); return false; }

    png_structp png = png_create_write_struct(PNG_LIBPNG_VER_STRING, NULL, NULL, NULL);
    if (!png) { fclose(fp); unlink(tmp_path); return false; }
    png_infop info = png_create_info_struct(png);
    if (!info) { png_destroy_write_struct(&png, NULL); fclose(fp); unlink(tmp_path); return false; }

    unsigned char *rgb_row = NULL;
    if (setjmp(png_jmpbuf(png))) {
        free(rgb_row);
        png_destroy_write_struct(&png, &info);
        fclose(fp);
        unlink(tmp_path);
        return false;
    }

    png_init_io(png, fp);
    png_set_compression_level(png, 4);
    int ctype = im->has_alpha ? PNG_COLOR_TYPE_RGB_ALPHA : PNG_COLOR_TYPE_RGB;
    png_set_IHDR(png, info, (png_uint_32)im->w, (png_uint_32)im->h, 8, ctype,
                 PNG_INTERLACE_NONE, PNG_COMPRESSION_TYPE_DEFAULT, PNG_FILTER_TYPE_DEFAULT);
    png_write_info(png, info);

    if (im->has_alpha) {
        for (int y = 0; y < im->h; y++) {
            png_write_row(png, im->rgba + (size_t)y * (size_t)im->w * 4);
        }
    } else {
        rgb_row = malloc((size_t)im->w * 3);
        if (!rgb_row) { png_error(png, "oom"); }
        for (int y = 0; y < im->h; y++) {
            const unsigned char *src = im->rgba + (size_t)y * (size_t)im->w * 4;
            for (int x = 0; x < im->w; x++) {
                rgb_row[x * 3 + 0] = src[x * 4 + 0];
                rgb_row[x * 3 + 1] = src[x * 4 + 1];
                rgb_row[x * 3 + 2] = src[x * 4 + 2];
            }
            png_write_row(png, rgb_row);
        }
        free(rgb_row);
        rgb_row = NULL;
    }
    png_write_end(png, NULL);
    png_destroy_write_struct(&png, &info);

    if (fclose(fp) != 0) { unlink(tmp_path); return false; }
    if (rename(tmp_path, out_path) != 0) { unlink(tmp_path); return false; }
    return true;
}

/* ---- Bilinear/area downscale preserving aspect ratio ---- */
static bool make_thumbnail(const Image *src, int max_w, int max_h, Image *dst) {
    int dw = src->w, dh = src->h;
    if (dw > max_w || dh > max_h) {
        double sx = (double)max_w / (double)dw;
        double sy = (double)max_h / (double)dh;
        double s = sx < sy ? sx : sy;
        dw = (int)floor((double)dw * s + 0.5);
        dh = (int)floor((double)dh * s + 0.5);
        if (dw < 1) dw = 1;
        if (dh < 1) dh = 1;
    }
    unsigned char *rgba = malloc((size_t)dw * (size_t)dh * 4);
    if (!rgba) return false;

    double rx = (double)src->w / (double)dw;
    double ry = (double)src->h / (double)dh;
    for (int y = 0; y < dh; y++) {
        int y0 = (int)floor((double)y * ry);
        int y1 = (int)ceil((double)(y + 1) * ry);
        if (y1 > src->h) y1 = src->h;
        if (y1 <= y0) y1 = y0 + 1;
        for (int x = 0; x < dw; x++) {
            int x0 = (int)floor((double)x * rx);
            int x1 = (int)ceil((double)(x + 1) * rx);
            if (x1 > src->w) x1 = src->w;
            if (x1 <= x0) x1 = x0 + 1;
            unsigned long sr = 0, sg = 0, sb = 0, sa = 0, cnt = 0;
            for (int yy = y0; yy < y1; yy++) {
                const unsigned char *row = src->rgba + (size_t)yy * (size_t)src->w * 4;
                for (int xx = x0; xx < x1; xx++) {
                    sr += row[xx * 4 + 0];
                    sg += row[xx * 4 + 1];
                    sb += row[xx * 4 + 2];
                    sa += row[xx * 4 + 3];
                    cnt++;
                }
            }
            unsigned char *o = rgba + ((size_t)y * (size_t)dw + (size_t)x) * 4;
            o[0] = (unsigned char)(sr / cnt);
            o[1] = (unsigned char)(sg / cnt);
            o[2] = (unsigned char)(sb / cnt);
            o[3] = (unsigned char)(sa / cnt);
        }
    }
    dst->w = dw;
    dst->h = dh;
    dst->has_alpha = src->has_alpha;
    dst->rgba = rgba;
    return true;
}

/* ---- Dominant color via 4096-bin (4-bit/channel) histogram ---- */
static void dominant_color_hex(const Image *im, char out[8]) {
    unsigned int bins[4096];
    memset(bins, 0, sizeof(bins));
    unsigned long sum_r[4096];
    unsigned long sum_g[4096];
    unsigned long sum_b[4096];
    memset(sum_r, 0, sizeof(sum_r));
    memset(sum_g, 0, sizeof(sum_g));
    memset(sum_b, 0, sizeof(sum_b));

    int step_x = im->w > 64 ? im->w / 64 : 1;
    int step_y = im->h > 64 ? im->h / 64 : 1;
    for (int y = 0; y < im->h; y += step_y) {
        const unsigned char *row = im->rgba + (size_t)y * (size_t)im->w * 4;
        for (int x = 0; x < im->w; x += step_x) {
            if (row[x * 4 + 3] < 64) continue;
            unsigned int r = row[x * 4 + 0];
            unsigned int g = row[x * 4 + 1];
            unsigned int b = row[x * 4 + 2];
            unsigned int k = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
            bins[k]++;
            sum_r[k] += r;
            sum_g[k] += g;
            sum_b[k] += b;
        }
    }
    unsigned int best_k = 0, best_c = 0;
    for (unsigned int k = 0; k < 4096; k++) {
        if (bins[k] > best_c) { best_c = bins[k]; best_k = k; }
    }
    if (best_c == 0) {
        out[0] = '\0';
        return;
    }
    snprintf(out, 8, "#%02X%02X%02X",
             (unsigned)(sum_r[best_k] / best_c),
             (unsigned)(sum_g[best_k] / best_c),
             (unsigned)(sum_b[best_k] / best_c));
}

static bool ci_contains(const char *hay, size_t hlen, const char *needle) {
    size_t nl = strlen(needle);
    if (nl > hlen) return false;
    for (size_t i = 0; i <= hlen - nl; i++) {
        if (strncasecmp(hay + i, needle, nl) == 0) return true;
    }
    return false;
}

static bool ci_starts_with(const char *s, size_t rem, const char *prefix) {
    size_t pl = strlen(prefix);
    return rem >= pl && strncasecmp(s, prefix, pl) == 0;
}

static bool has_external_ref(const char *s, size_t len) {
    for (size_t i = 0; i < len; i++) {
        /* Reject href = ["']? (http:|https:|file:|ftp:|//) */
        if (i + 4 <= len && strncasecmp(s + i, "href", 4) == 0 &&
            (i == 0 || !((unsigned char)s[i - 1] == '-' || (unsigned char)s[i - 1] == '_'))) {
            size_t j = i + 4;
            while (j < len && (s[j] == ' ' || s[j] == '\t' || s[j] == '\r' || s[j] == '\n')) j++;
            if (j < len && s[j] == '=') {
                j++;
                while (j < len && (s[j] == ' ' || s[j] == '\t' || s[j] == '\r' || s[j] == '\n')) j++;
                if (j < len && (s[j] == '"' || s[j] == '\'')) j++;
                while (j < len && (s[j] == ' ' || s[j] == '\t' || s[j] == '\r' || s[j] == '\n')) j++;
                const char *v = s + j;
                size_t rem = len - j;
                if (ci_starts_with(v, rem, "http:") || ci_starts_with(v, rem, "https:") ||
                    ci_starts_with(v, rem, "file:") || ci_starts_with(v, rem, "ftp:") ||
                    ci_starts_with(v, rem, "//")) {
                    return true;
                }
            }
        }
        /* Reject url( ["']? (http:|https:|file:|ftp:|//) */
        if (i + 3 <= len && strncasecmp(s + i, "url", 3) == 0 &&
            (i == 0 || !((s[i - 1] >= 'a' && s[i - 1] <= 'z') || (s[i - 1] >= 'A' && s[i - 1] <= 'Z') ||
                         (s[i - 1] >= '0' && s[i - 1] <= '9') || s[i - 1] == '-' || s[i - 1] == '_'))) {
            size_t j = i + 3;
            while (j < len && (s[j] == ' ' || s[j] == '\t' || s[j] == '\r' || s[j] == '\n')) j++;
            if (j < len && s[j] == '(') {
                j++;
                while (j < len && (s[j] == ' ' || s[j] == '\t' || s[j] == '\r' || s[j] == '\n')) j++;
                if (j < len && (s[j] == '"' || s[j] == '\'')) j++;
                while (j < len && (s[j] == ' ' || s[j] == '\t' || s[j] == '\r' || s[j] == '\n')) j++;
                const char *v = s + j;
                size_t rem = len - j;
                if (ci_starts_with(v, rem, "http:") || ci_starts_with(v, rem, "https:") ||
                    ci_starts_with(v, rem, "file:") || ci_starts_with(v, rem, "ftp:") ||
                    ci_starts_with(v, rem, "//")) {
                    return true;
                }
            }
        }
    }
    return false;
}

static bool has_doctype_system(const char *s, size_t len) {
    for (size_t i = 0; i + 9 <= len; i++) {
        if (strncasecmp(s + i, "<!doctype", 9) != 0) continue;
        size_t j = i + 9;
        int depth = 1;
        while (j < len && depth > 0) {
            if (s[j] == '<') depth++;
            else if (s[j] == '>') depth--;
            else if (depth == 1 && j + 6 <= len && strncasecmp(s + j, "system", 6) == 0) {
                char prev = s[j - 1];
                char next = (j + 6 < len) ? s[j + 6] : '>';
                bool left_ws = (prev == ' ' || prev == '\t' || prev == '\r' || prev == '\n');
                bool right_ws = (next == ' ' || next == '\t' || next == '\r' || next == '\n' || next == '"' || next == '\'');
                if (left_ws && right_ws) return true;
            }
            j++;
        }
    }
    return false;
}

static bool is_safe_svg(const unsigned char *data, size_t len) {
    if (!data || len < 20 || len > 2UL * 1024UL * 1024UL) return false;
    size_t i = 0;
    while (i < len && i < 64 && (data[i] == ' ' || data[i] == '\t' || data[i] == '\r' || data[i] == '\n')) i++;
    const char *s = (const char *)data + i;
    size_t rem = len - i;
    if (!(rem >= 4 && strncasecmp(s, "<svg", 4) == 0) &&
        !(rem >= 5 && strncasecmp(s, "<?xml", 5) == 0 && ci_contains(s, rem < 1024 ? rem : 1024, "<svg"))) {
        return false;
    }
    if (ci_contains((const char *)data, len, "<!entity")) return false;
    if (has_doctype_system((const char *)data, len)) return false;
    if (has_external_ref((const char *)data, len)) return false;
    return true;
}

static unsigned char *read_fd_timeout(int fd, size_t max_bytes, int timeout_sec, size_t *out_len, bool *timed_out) {
    if (timed_out) *timed_out = false;
    if (out_len) *out_len = 0;
    int fl = fcntl(fd, F_GETFL, 0);
    if (fl >= 0) (void)fcntl(fd, F_SETFL, fl | O_NONBLOCK);

    struct timespec start, now;
    clock_gettime(CLOCK_MONOTONIC, &start);
    long deadline_ms = (long)timeout_sec * 1000L;

    size_t cap = 16384, len = 0;
    unsigned char *buf = malloc(cap);
    if (!buf) return NULL;

    for (;;) {
        clock_gettime(CLOCK_MONOTONIC, &now);
        long elapsed_ms = (now.tv_sec - start.tv_sec) * 1000L + (now.tv_nsec - start.tv_nsec) / 1000000L;
        long remain_ms = deadline_ms - elapsed_ms;
        if (remain_ms <= 0) {
            if (timed_out) *timed_out = true;
            free(buf);
            return NULL;
        }
        struct pollfd pfd;
        pfd.fd = fd;
        pfd.events = POLLIN;
        pfd.revents = 0;
        int pr = poll(&pfd, 1, (int)(remain_ms > 250 ? 250 : remain_ms));
        if (pr < 0) {
            if (errno == EINTR) continue;
            free(buf);
            return NULL;
        }
        if (pr == 0) continue;
        if (len + 4096 > cap) {
            if (cap >= max_bytes) { free(buf); return NULL; }
            size_t ncap = cap * 2;
            if (ncap > max_bytes) ncap = max_bytes;
            unsigned char *nb = realloc(buf, ncap);
            if (!nb) { free(buf); return NULL; }
            buf = nb;
            cap = ncap;
        }
        size_t want = cap - len;
        if (want == 0) { free(buf); return NULL; }
        ssize_t got = read(fd, buf + len, want);
        if (got > 0) {
            len += (size_t)got;
        } else if (got == 0) {
            break;
        } else if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) {
            continue;
        } else {
            free(buf);
            return NULL;
        }
    }
    if (out_len) *out_len = len;
    return buf;
}

static int waitpid_timeout(pid_t pid, int timeout_sec, bool *timed_out) {
    if (timed_out) *timed_out = false;
    int status = 0;
    long waited_ms = 0;
    long limit_ms = (long)timeout_sec * 1000L;
    for (;;) {
        pid_t r = waitpid(pid, &status, WNOHANG);
        if (r == pid) return status;
        if (r < 0) return -1;
        if (waited_ms >= limit_ms) {
            if (timed_out) *timed_out = true;
            kill(pid, SIGKILL);
            waitpid(pid, &status, 0);
            return -1;
        }
        struct timespec ts = {0, 20000000L}; /* 20ms */
        nanosleep(&ts, NULL);
        waited_ms += 20;
    }
}

/* ---- Optional SVG -> PNG via rsvg-convert (temp file stdin prevents pipe deadlock!) ---- */
static unsigned char *rasterize_svg_via_rsvg(const unsigned char *svg, size_t len, size_t *out_len) {
    if (!is_safe_svg(svg, len)) return NULL;
    char in_tmp[] = "/tmp/.dotz-svg-XXXXXX";
    int in_fd = mkstemp(in_tmp);
    if (in_fd < 0) return NULL;
    (void)fchmod(in_fd, 0600);
    size_t off = 0;
    while (off < len) {
        ssize_t w = write(in_fd, svg + off, len - off);
        if (w <= 0) { close(in_fd); unlink(in_tmp); return NULL; }
        off += (size_t)w;
    }
    (void)lseek(in_fd, 0, SEEK_SET);

    int out_p[2];
    if (pipe(out_p) != 0) { close(in_fd); unlink(in_tmp); return NULL; }

    pid_t pid = fork();
    if (pid < 0) {
        close(in_fd); unlink(in_tmp); close(out_p[0]); close(out_p[1]);
        return NULL;
    }
    if (pid == 0) {
        dup2(in_fd, STDIN_FILENO);
        dup2(out_p[1], STDOUT_FILENO);
        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) { dup2(devnull, STDERR_FILENO); close(devnull); }
        close(in_fd); close(out_p[0]); close(out_p[1]);
        char *argv[] = {"rsvg-convert", "-f", "png", NULL};
        execvp("rsvg-convert", argv);
        _exit(127);
    }
    close(in_fd);
    close(out_p[1]);

    bool read_to = false;
    unsigned char *png = read_fd_timeout(out_p[0], MAX_IMAGE_BYTES, 5, out_len, &read_to);
    close(out_p[0]);
    if (read_to) {
        kill(pid, SIGKILL);
        waitpid(pid, NULL, 0);
        unlink(in_tmp);
        free(png);
        return NULL;
    }
    bool to = false;
    int status = waitpid_timeout(pid, 5, &to);
    unlink(in_tmp);
    if (to || status < 0 || !WIFEXITED(status) || WEXITSTATUS(status) != 0 || !png || *out_len < 32) {
        free(png);
        return NULL;
    }
    return png;
}

static int cmd_save_image(const char *mime) {
    char data_dir[1024], thumb_dir[1024];
    if (!get_dirs(data_dir, sizeof(data_dir), thumb_dir, sizeof(thumb_dir))) {
        puts("{\"ok\":false,\"error\":\"bad_dirs\"}");
        return 1;
    }
    if (!mkdir_p_0700(data_dir) || !mkdir_p_0700(thumb_dir)) {
        puts("{\"ok\":false,\"error\":\"mkdir_failed\"}");
        return 1;
    }

    size_t raw_len = 0;
    unsigned char *raw = read_stream_all(stdin, MAX_IMAGE_BYTES, &raw_len);
    if (!raw || raw_len < 16) {
        free(raw);
        puts("{\"ok\":false,\"error\":\"empty_or_too_large\"}");
        return 0;
    }

    if ((mime && strstr(mime, "svg")) || has_svg_head(raw, raw_len)) {
        size_t png_len = 0;
        unsigned char *svg_png = rasterize_svg_via_rsvg(raw, raw_len, &png_len);
        if (svg_png) {
            free(raw);
            raw = svg_png;
            raw_len = png_len;
        }
    }

    const char *fmt = "PNG";
    Image im = {0, 0, false, NULL};
    bool decoded = false;
    if (has_magic_png(raw, raw_len)) {
        fmt = "PNG";
        decoded = decode_png_mem(raw, raw_len, &im);
    } else if (has_magic_jpeg(raw, raw_len)) {
        fmt = "JPEG";
        decoded = decode_jpeg_mem(raw, raw_len, &im);
    } else if (has_magic_webp(raw, raw_len)) {
        fmt = "WEBP";
        decoded = decode_webp_mem(raw, raw_len, &im);
    }

    if (!decoded) {
        free(raw);
        puts("{\"ok\":false,\"error\":\"unsupported_format\"}");
        return 0;
    }

    unsigned char hash[crypto_hash_sha256_BYTES];
    crypto_hash_sha256(hash, raw, raw_len);
    free(raw);

    char hex[21];
    for (int i = 0; i < 10; i++) {
        snprintf(hex + i * 2, 3, "%02x", hash[i]);
    }
    hex[20] = '\0';

    char img_path[1100], thumb_path[1100];
    int ipn = snprintf(img_path, sizeof(img_path), "%s/img-%s.png", data_dir, hex);
    int tpn = snprintf(thumb_path, sizeof(thumb_path), "%s/thumb-%s.png", thumb_dir, hex);
    if (ipn <= 0 || (size_t)ipn >= sizeof(img_path) || tpn <= 0 || (size_t)tpn >= sizeof(thumb_path)) {
        img_free(&im);
        puts("{\"ok\":false,\"error\":\"path_overflow\"}");
        return 1;
    }

    struct stat st;
    if (stat(img_path, &st) != 0) {
        if (!write_png_atomic(img_path, &im)) {
            img_free(&im);
            puts("{\"ok\":false,\"error\":\"write_img_failed\"}");
            return 1;
        }
    }

    if (stat(thumb_path, &st) != 0) {
        Image thumb = {0, 0, false, NULL};
        if (make_thumbnail(&im, THUMB_MAX_W, THUMB_MAX_H, &thumb)) {
            (void)write_png_atomic(thumb_path, &thumb);
            img_free(&thumb);
        }
    }

    char dom[8];
    dominant_color_hex(&im, dom);

    unsigned long fbytes = 0;
    if (stat(img_path, &st) == 0 && st.st_size > 0) fbytes = (unsigned long)st.st_size;

    fputs("{\"ok\":true,\"hash\":", stdout);
    json_print_escaped(hex, strlen(hex));
    fputs(",\"imagePath\":", stdout);
    json_print_escaped(img_path, strlen(img_path));
    fputs(",\"thumbPath\":", stdout);
    json_print_escaped(thumb_path, strlen(thumb_path));
    printf(",\"width\":%d,\"height\":%d,\"bytes\":%lu,\"format\":", im.w, im.h, fbytes);
    json_print_escaped(fmt, strlen(fmt));
    printf(",\"hasAlpha\":%s,\"dominantColor\":", im.has_alpha ? "true" : "false");
    json_print_escaped(dom, strlen(dom));
    puts("}");

    img_free(&im);
    return 0;
}

static int cmd_ocr(const char *image_path) {
    if (!image_path || !image_path[0]) {
        puts("{\"ok\":false,\"error\":\"file_missing\"}");
        return 0;
    }
    struct stat st;
    if (stat(image_path, &st) != 0) {
        puts("{\"ok\":false,\"error\":\"file_missing\"}");
        return 0;
    }

    int out_p[2];
    if (pipe(out_p) != 0) {
        puts("{\"ok\":false,\"error\":\"pipe_failed\"}");
        return 1;
    }
    pid_t pid = fork();
    if (pid < 0) {
        close(out_p[0]); close(out_p[1]);
        puts("{\"ok\":false,\"error\":\"fork_failed\"}");
        return 1;
    }
    if (pid == 0) {
        dup2(out_p[1], STDOUT_FILENO);
        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) { dup2(devnull, STDERR_FILENO); close(devnull); }
        close(out_p[0]); close(out_p[1]);
        char *argv[] = {"tesseract", (char *)image_path, "stdout", "--psm", "3", NULL};
        execvp("tesseract", argv);
        _exit(127);
    }
    close(out_p[1]);

    size_t len = 0;
    bool read_to = false;
    unsigned char *txt = read_fd_timeout(out_p[0], MAX_STDIN_TEXT, 15, &len, &read_to);
    close(out_p[0]);
    if (read_to) {
        kill(pid, SIGKILL);
        waitpid(pid, NULL, 0);
        free(txt);
        puts("{\"ok\":false,\"error\":\"ocr_timeout\"}");
        return 0;
    }
    bool to = false;
    int status = waitpid_timeout(pid, 15, &to);
    if (to) {
        free(txt);
        puts("{\"ok\":false,\"error\":\"ocr_timeout\"}");
        return 0;
    }
    if (status < 0 || !WIFEXITED(status)) {
        free(txt);
        puts("{\"ok\":false,\"error\":\"ocr_failed\"}");
        return 0;
    }
    if (WEXITSTATUS(status) == 127) {
        free(txt);
        puts("{\"ok\":false,\"error\":\"tesseract_missing\"}");
        return 0;
    }
    if (WEXITSTATUS(status) != 0) {
        free(txt);
        puts("{\"ok\":false,\"error\":\"ocr_failed\"}");
        return 0;
    }

    size_t start = 0, end = len;
    if (txt) {
        while (start < end && (txt[start] == ' ' || txt[start] == '\t' || txt[start] == '\r' || txt[start] == '\n')) start++;
        while (end > start && (txt[end - 1] == ' ' || txt[end - 1] == '\t' || txt[end - 1] == '\r' || txt[end - 1] == '\n')) end--;
    }
    fputs("{\"ok\":true,\"text\":", stdout);
    json_print_escaped(txt ? (const char *)txt + start : "", end - start);
    puts("}");
    free(txt);
    return 0;
}

static int cmd_qr(const char *out_path) {
    if (!out_path || !out_path[0]) {
        puts("{\"ok\":false,\"error\":\"bad_path\"}");
        return 0;
    }
    size_t len = 0;
    unsigned char *payload = read_stream_all(stdin, 4096, &len);
    if (!payload || len == 0) {
        free(payload);
        puts("{\"ok\":false,\"error\":\"empty\"}");
        return 0;
    }

    char dir[1024], tmp_path[1100];
    int dn = snprintf(dir, sizeof(dir), "%s", out_path);
    if (dn <= 0 || (size_t)dn >= sizeof(dir)) { free(payload); return 1; }
    char *slash = strrchr(dir, '/');
    if (slash) {
        *slash = '\0';
        (void)mkdir_p_0700(dir);
    } else {
        strcpy(dir, "/tmp");
    }

    int tn = snprintf(tmp_path, sizeof(tmp_path), "%s/.dotz-qr-XXXXXX", dir);
    if (tn <= 0 || (size_t)tn >= sizeof(tmp_path)) { free(payload); return 1; }
    int fd = mkstemp(tmp_path);
    if (fd < 0) { free(payload); puts("{\"ok\":false,\"error\":\"mkstemp_failed\"}"); return 1; }
    (void)fchmod(fd, 0600);
    close(fd);

    int in_p[2];
    if (pipe(in_p) != 0) { unlink(tmp_path); free(payload); return 1; }
    pid_t pid = fork();
    if (pid < 0) { close(in_p[0]); close(in_p[1]); unlink(tmp_path); free(payload); return 1; }
    if (pid == 0) {
        dup2(in_p[0], STDIN_FILENO);
        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) { dup2(devnull, STDOUT_FILENO); dup2(devnull, STDERR_FILENO); close(devnull); }
        close(in_p[0]); close(in_p[1]);
        char *argv[] = {"qrencode", "-s", "8", "-m", "2", "-t", "PNG", "-o", tmp_path, NULL};
        execvp("qrencode", argv);
        _exit(127);
    }
    close(in_p[0]);
    size_t sent = 0;
    while (sent < len) {
        ssize_t w = write(in_p[1], payload + sent, len - sent);
        if (w < 0) {
            if (errno == EINTR) continue;
            if (errno == EPIPE) break;
            break;
        }
        if (w == 0) break;
        sent += (size_t)w;
    }
    close(in_p[1]);
    free(payload);

    bool to = false;
    int status = waitpid_timeout(pid, 5, &to);
    if (to || status < 0 || !WIFEXITED(status) || WEXITSTATUS(status) != 0) {
        unlink(tmp_path);
        puts("{\"ok\":false,\"error\":\"qrencode_failed\"}");
        return 0;
    }
    if (rename(tmp_path, out_path) != 0) {
        unlink(tmp_path);
        puts("{\"ok\":false,\"error\":\"rename_failed\"}");
        return 1;
    }
    fputs("{\"ok\":true,\"path\":", stdout);
    json_print_escaped(out_path, strlen(out_path));
    puts("}");
    return 0;
}

static int prune_dir(const char *dir, const char *keep_buf, size_t keep_len) {
    DIR *dp = opendir(dir);
    if (!dp) return 0;
    int removed = 0;
    struct dirent *de;
    while ((de = readdir(dp)) != NULL) {
        const char *name = de->d_name;
        if (strncmp(name, "img-", 4) != 0 && strncmp(name, "thumb-", 6) != 0) continue;
        /* Exact delimited basename match ("<name>" or "/<name>") prevents substring collisions */
        bool keep = false;
        if (keep_buf && keep_len > 0) {
            size_t nlen = strlen(name);
            const char *p = keep_buf;
            while ((p = strstr(p, name)) != NULL) {
                bool left_ok = (p > keep_buf) && (p[-1] == '"' || p[-1] == '/');
                bool right_ok = (p[nlen] == '"');
                if (left_ok && right_ok) { keep = true; break; }
                p += nlen;
            }
        }
        if (!keep) {
            char full[1280];
            int n = snprintf(full, sizeof(full), "%s/%s", dir, name);
            if (n > 0 && (size_t)n < sizeof(full) && unlink(full) == 0) removed++;
        }
    }
    closedir(dp);
    return removed;
}

static int cmd_prune(void) {
    char data_dir[1024], thumb_dir[1024];
    if (!get_dirs(data_dir, sizeof(data_dir), thumb_dir, sizeof(thumb_dir))) {
        puts("{\"ok\":false,\"error\":\"bad_dirs\"}");
        return 1;
    }
    size_t len = 0;
    unsigned char *raw = read_stream_all(stdin, MAX_STDIN_TEXT, &len);
    char *keep = malloc(len + 1);
    if (!keep) { free(raw); return 1; }
    if (raw && len > 0) memcpy(keep, raw, len);
    keep[len] = '\0';
    free(raw);

    int removed = prune_dir(data_dir, keep, len) + prune_dir(thumb_dir, keep, len);
    free(keep);
    printf("{\"ok\":true,\"removed\":%d}\n", removed);
    return 0;
}

int main(int argc, char **argv) {
    (void)signal(SIGPIPE, SIG_IGN);
    if (sodium_init() < 0) {
        puts("{\"ok\":false,\"error\":\"sodium_init\"}");
        return 1;
    }
    if (argc < 2) {
        puts("{\"ok\":false,\"error\":\"usage\"}");
        return 1;
    }
    if (strcmp(argv[1], "save-image") == 0) {
        return cmd_save_image(argc >= 3 ? argv[2] : "image/png");
    }
    if (strcmp(argv[1], "ocr") == 0) {
        return cmd_ocr(argc >= 3 ? argv[2] : "");
    }
    if (strcmp(argv[1], "qr") == 0) {
        return cmd_qr(argc >= 3 ? argv[2] : "");
    }
    if (strcmp(argv[1], "prune") == 0) {
        return cmd_prune();
    }
    puts("{\"ok\":false,\"error\":\"unknown_cmd\"}");
    return 1;
}
