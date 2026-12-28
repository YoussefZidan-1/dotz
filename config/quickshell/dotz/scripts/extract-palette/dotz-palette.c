/*
 * dotz-palette: Native C11 wallpaper palette & optimal clock placement analyzer.
 *
 * Replaces extract-palette.py (eliminates ~250ms Python/NumPy/Pillow cold start
 * and ~40MB RSS peak). Decodes PNG, JPEG, and WebP directly via libpng/libjpeg/libwebp,
 * extracts 6 crisp contrast-scored palette swatches, computes 96x54 luminance &
 * edge-energy maps, inspects optional foreground cutout alpha, picks up to 4
 * spatially distinct spots, and prints the exact JSON schema Depth.qml consumes.
 */
#include <math.h>
#include <png.h>
#include <setjmp.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <jpeglib.h>
#include <webp/decode.h>

#define GRID_W 96
#define GRID_H 54
#define MAX_PIXELS (16384UL * 16384UL)

typedef struct {
    int w, h;
    unsigned char *rgba; /* 4 bytes per pixel */
} Image;

typedef struct {
    uint8_t r, g, b;
} RGB;

typedef struct {
    double x, y, scale, overlap, sky_lum, score;
    char label[24];
} Spot;

static void img_free(Image *im) {
    if (im && im->rgba) {
        free(im->rgba);
        im->rgba = NULL;
    }
}

static bool has_magic_png(const unsigned char *buf, size_t n) {
    static const unsigned char sig[8] = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};
    return n >= 8 && memcmp(buf, sig, 8) == 0;
}

static bool has_magic_jpeg(const unsigned char *buf, size_t n) {
    return n >= 3 && buf[0] == 0xFF && buf[1] == 0xD8 && buf[2] == 0xFF;
}

static bool has_magic_webp(const unsigned char *buf, size_t n) {
    return n >= 12 && memcmp(buf, "RIFF", 4) == 0 && memcmp(buf + 8, "WEBP", 4) == 0;
}

static unsigned char *slurp_file(const char *path, size_t *out_n) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    if (fseek(f, 0, SEEK_END) != 0) { fclose(f); return NULL; }
    long sz = ftell(f);
    if (sz <= 0 || sz > 128L * 1024L * 1024L) { fclose(f); return NULL; }
    if (fseek(f, 0, SEEK_SET) != 0) { fclose(f); return NULL; }
    unsigned char *buf = malloc((size_t)sz);
    if (!buf) { fclose(f); return NULL; }
    size_t got = fread(buf, 1, (size_t)sz, f);
    fclose(f);
    if (got != (size_t)sz) { free(buf); return NULL; }
    *out_n = got;
    return buf;
}

static bool decode_png(const char *path, Image *out) {
    FILE *f = fopen(path, "rb");
    if (!f) return false;
    png_structp png = png_create_read_struct(PNG_LIBPNG_VER_STRING, NULL, NULL, NULL);
    if (!png) { fclose(f); return false; }
    png_infop info = png_create_info_struct(png);
    if (!info) { png_destroy_read_struct(&png, NULL, NULL); fclose(f); return false; }
    if (setjmp(png_jmpbuf(png))) {
        png_destroy_read_struct(&png, &info, NULL);
        fclose(f);
        return false;
    }
    png_init_io(png, f);
    png_read_info(png, info);
    png_uint_32 w = png_get_image_width(png, info);
    png_uint_32 h = png_get_image_height(png, info);
    if (w == 0 || h == 0 || (unsigned long)w * h > MAX_PIXELS) {
        png_destroy_read_struct(&png, &info, NULL);
        fclose(f);
        return false;
    }
    int bit_depth = png_get_bit_depth(png, info);
    int color_type = png_get_color_type(png, info);
    if (bit_depth == 16) png_set_strip_16(png);
    if (color_type == PNG_COLOR_TYPE_PALETTE) png_set_palette_to_rgb(png);
    if (color_type == PNG_COLOR_TYPE_GRAY && bit_depth < 8) png_set_expand_gray_1_2_4_to_8(png);
    if (png_get_valid(png, info, PNG_INFO_tRNS)) png_set_tRNS_to_alpha(png);
    if (color_type == PNG_COLOR_TYPE_RGB || color_type == PNG_COLOR_TYPE_GRAY || color_type == PNG_COLOR_TYPE_PALETTE)
        png_set_filler(png, 0xFF, PNG_FILLER_AFTER);
    if (color_type == PNG_COLOR_TYPE_GRAY || color_type == PNG_COLOR_TYPE_GRAY_ALPHA)
        png_set_gray_to_rgb(png);
    png_read_update_info(png, info);

    unsigned char *rgba = malloc((size_t)w * (size_t)h * 4);
    png_bytep *rows = malloc((size_t)h * sizeof(png_bytep));
    if (!rgba || !rows) {
        free(rgba);
        free(rows);
        png_destroy_read_struct(&png, &info, NULL);
        fclose(f);
        return false;
    }
    for (png_uint_32 y = 0; y < h; y++) rows[y] = rgba + (size_t)y * (size_t)w * 4;
    png_read_image(png, rows);
    free(rows);
    png_destroy_read_struct(&png, &info, NULL);
    fclose(f);
    out->w = (int)w;
    out->h = (int)h;
    out->rgba = rgba;
    return true;
}

struct PalJpegErr {
    struct jpeg_error_mgr pub;
    jmp_buf env;
};

static void pal_jpeg_err_exit(j_common_ptr cinfo) {
    longjmp(((struct PalJpegErr *)cinfo->err)->env, 1);
}

static bool decode_jpeg(const unsigned char *buf, size_t n, Image *out) {
    struct jpeg_decompress_struct cinfo;
    struct PalJpegErr jerr;
    unsigned char *rgba = NULL;
    unsigned char *row = NULL;
    cinfo.err = jpeg_std_error(&jerr.pub);
    jerr.pub.error_exit = pal_jpeg_err_exit;
    if (setjmp(jerr.env)) {
        free(rgba);
        free(row);
        jpeg_destroy_decompress(&cinfo);
        return false;
    }
    jpeg_create_decompress(&cinfo);
    jpeg_mem_src(&cinfo, buf, (unsigned long)n);
    if (jpeg_read_header(&cinfo, TRUE) != JPEG_HEADER_OK) {
        jpeg_destroy_decompress(&cinfo);
        return false;
    }
    cinfo.out_color_space = JCS_RGB;
    /* Fast DCT downscale for large 4K/8K wallpapers */
    if (cinfo.image_width >= 1536 && cinfo.image_height >= 864) {
        cinfo.scale_num = 1;
        cinfo.scale_denom = 4;
    } else if (cinfo.image_width >= 768 && cinfo.image_height >= 432) {
        cinfo.scale_num = 1;
        cinfo.scale_denom = 2;
    }
    jpeg_start_decompress(&cinfo);
    int w = (int)cinfo.output_width;
    int h = (int)cinfo.output_height;
    if (w <= 0 || h <= 0 || (unsigned long)w * h > MAX_PIXELS) {
        jpeg_destroy_decompress(&cinfo);
        return false;
    }
    rgba = malloc((size_t)w * (size_t)h * 4);
    row = malloc((size_t)w * 3);
    if (!rgba || !row) {
        free(rgba);
        free(row);
        jpeg_destroy_decompress(&cinfo);
        return false;
    }
    while (cinfo.output_scanline < cinfo.output_height) {
        int y = (int)cinfo.output_scanline;
        JSAMPROW ptr = row;
        jpeg_read_scanlines(&cinfo, &ptr, 1);
        unsigned char *dst = rgba + (size_t)y * (size_t)w * 4;
        for (int x = 0; x < w; x++) {
            dst[x * 4 + 0] = row[x * 3 + 0];
            dst[x * 4 + 1] = row[x * 3 + 1];
            dst[x * 4 + 2] = row[x * 3 + 2];
            dst[x * 4 + 3] = 255;
        }
    }
    free(row);
    jpeg_finish_decompress(&cinfo);
    jpeg_destroy_decompress(&cinfo);
    out->w = w;
    out->h = h;
    out->rgba = rgba;
    return true;
}

static bool decode_webp(const unsigned char *buf, size_t n, Image *out) {
    int w = 0, h = 0;
    uint8_t *dec = WebPDecodeRGBA(buf, n, &w, &h);
    if (!dec || w <= 0 || h <= 0) {
        if (dec) WebPFree(dec);
        return false;
    }
    size_t bytes = (size_t)w * (size_t)h * 4;
    unsigned char *rgba = malloc(bytes);
    if (!rgba) {
        WebPFree(dec);
        return false;
    }
    memcpy(rgba, dec, bytes);
    WebPFree(dec);
    out->w = w;
    out->h = h;
    out->rgba = rgba;
    return true;
}

static bool load_image(const char *path, Image *out) {
    memset(out, 0, sizeof(*out));
    if (!path || !path[0]) return false;
    size_t n = 0;
    unsigned char *buf = slurp_file(path, &n);
    if (!buf) return false;
    bool ok = false;
    if (has_magic_png(buf, n)) {
        free(buf);
        buf = NULL;
        ok = decode_png(path, out);
    } else if (has_magic_jpeg(buf, n)) {
        ok = decode_jpeg(buf, n, out);
    } else if (has_magic_webp(buf, n)) {
        ok = decode_webp(buf, n, out);
    }
    free(buf);
    return ok;
}

static void rgb_to_hsv(RGB c, double *s, double *v) {
    double r = c.r / 255.0, g = c.g / 255.0, b = c.b / 255.0;
    double mx = fmax(r, fmax(g, b));
    double mn = fmin(r, fmin(g, b));
    *v = mx;
    *s = (mx > 1e-6) ? (mx - mn) / mx : 0.0;
}

static double color_dist(RGB a, RGB b) {
    double dr = (double)a.r - b.r;
    double dg = (double)a.g - b.g;
    double db = (double)a.b - b.b;
    return sqrt(dr * dr + dg * dg + db * db);
}

static double lum_rgb(RGB c) {
    return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) / 255.0;
}

static void hex_rgb(RGB c, char out[8]) {
    snprintf(out, 8, "#%02X%02X%02X", c.r, c.g, c.b);
}

static void spot_label(double x, double y, char out[24]) {
    const char *vert = (y < 0.28) ? "TOP" : ((y < 0.60) ? "MID" : "LOW");
    if (x < 0.36)
        snprintf(out, 24, "%s LEFT", vert);
    else if (x > 0.64)
        snprintf(out, 24, "%s RIGHT", vert);
    else
        snprintf(out, 24, "%s", vert);
}

static int cmp_spot_desc(const void *a, const void *b) {
    const Spot *sa = (const Spot *)a;
    const Spot *sb = (const Spot *)b;
    if (sb->score > sa->score) return 1;
    if (sb->score < sa->score) return -1;
    return 0;
}

typedef struct {
    uint64_t cnt;
    uint64_t sr, sg, sb;
    double score;
    RGB avg;
} Bucket;

static int cmp_bucket_desc(const void *a, const void *b) {
    const Bucket *ba = (const Bucket *)a;
    const Bucket *bb = (const Bucket *)b;
    if (bb->score > ba->score) return 1;
    if (bb->score < ba->score) return -1;
    return 0;
}

static void sample_grid(const Image *im, double grid_rgb[GRID_H][GRID_W][3], double lum[GRID_H][GRID_W], double energy[GRID_H][GRID_W]) {
    for (int gy = 0; gy < GRID_H; gy++) {
        int sy = (int)((gy + 0.5) * im->h / GRID_H);
        if (sy >= im->h) sy = im->h - 1;
        for (int gx = 0; gx < GRID_W; gx++) {
            int sx = (int)((gx + 0.5) * im->w / GRID_W);
            if (sx >= im->w) sx = im->w - 1;
            const unsigned char *p = im->rgba + ((size_t)sy * (size_t)im->w + (size_t)sx) * 4;
            grid_rgb[gy][gx][0] = p[0];
            grid_rgb[gy][gx][1] = p[1];
            grid_rgb[gy][gx][2] = p[2];
            lum[gy][gx] = (0.299 * p[0] + 0.587 * p[1] + 0.114 * p[2]) / 255.0;
        }
    }
    for (int gy = 0; gy < GRID_H; gy++) {
        for (int gx = 0; gx < GRID_W; gx++) {
            double dx = 0.0, dy = 0.0;
            if (gx > 0) {
                dx = (fabs(grid_rgb[gy][gx][0] - grid_rgb[gy][gx - 1][0]) +
                      fabs(grid_rgb[gy][gx][1] - grid_rgb[gy][gx - 1][1]) +
                      fabs(grid_rgb[gy][gx][2] - grid_rgb[gy][gx - 1][2])) / (3.0 * 255.0);
            }
            if (gy > 0) {
                dy = (fabs(grid_rgb[gy][gx][0] - grid_rgb[gy - 1][gx][0]) +
                      fabs(grid_rgb[gy][gx][1] - grid_rgb[gy - 1][gx][1]) +
                      fabs(grid_rgb[gy][gx][2] - grid_rgb[gy - 1][gx][2])) / (3.0 * 255.0);
            }
            double e = dx + dy;
            if (e > 1.0) e = 1.0;
            energy[gy][gx] = e;
        }
    }
}

static void extract_palette(const Image *im, RGB picked[6]) {
    /* 16^3 = 4096 fast color buckets (zero heap fragmentation, < 1 ms!) */
    Bucket *buckets = calloc(4096, sizeof(Bucket));
    if (!buckets) {
        RGB fb[6] = {{255,255,255},{248,224,0},{40,216,255},{216,24,0},{0,168,56},{0,40,216}};
        memcpy(picked, fb, sizeof(fb));
        return;
    }
    int step_y = im->h > 160 ? im->h / 160 : 1;
    int step_x = im->w > 160 ? im->w / 160 : 1;
    for (int y = 0; y < im->h; y += step_y) {
        for (int x = 0; x < im->w; x += step_x) {
            const unsigned char *p = im->rgba + ((size_t)y * (size_t)im->w + (size_t)x) * 4;
            int idx = ((p[0] >> 4) << 8) | ((p[1] >> 4) << 4) | (p[2] >> 4);
            buckets[idx].cnt++;
            buckets[idx].sr += p[0];
            buckets[idx].sg += p[1];
            buckets[idx].sb += p[2];
        }
    }
    int n_used = 0;
    for (int i = 0; i < 4096; i++) {
        if (buckets[i].cnt == 0) continue;
        RGB avg = {
            (uint8_t)(buckets[i].sr / buckets[i].cnt),
            (uint8_t)(buckets[i].sg / buckets[i].cnt),
            (uint8_t)(buckets[i].sb / buckets[i].cnt)
        };
        double s = 0.0, v = 0.0;
        rgb_to_hsv(avg, &s, &v);
        buckets[n_used] = buckets[i];
        buckets[n_used].avg = avg;
        buckets[n_used].score = (double)buckets[i].cnt * (1.0 + s * 1.45) * (v < 0.14 ? 0.45 : 1.0);
        n_used++;
    }
    qsort(buckets, (size_t)n_used, sizeof(Bucket), cmp_bucket_desc);

    int np = 0;
    for (int i = 0; i < n_used && np < 6; i++) {
        bool distinct = true;
        for (int j = 0; j < np; j++) {
            if (color_dist(buckets[i].avg, picked[j]) < 48.0) { distinct = false; break; }
        }
        if (distinct) picked[np++] = buckets[i].avg;
    }
    RGB fallbacks[4] = {{255,255,255},{248,224,0},{40,216,255},{216,24,0}};
    for (int f = 0; f < 4 && np < 6; f++) {
        bool distinct = true;
        for (int j = 0; j < np; j++) {
            if (color_dist(fallbacks[f], picked[j]) < 40.0) { distinct = false; break; }
        }
        if (distinct) picked[np++] = fallbacks[f];
    }
    while (np < 6) {
        picked[np] = fallbacks[np % 4];
        np++;
    }
    free(buckets);
}

static void pick_contrast_accent(const RGB picked[6], double target_lum, const char *skip_hex, char out[8]) {
    double best_sc = -1.0;
    RGB best = {255, 255, 255};
    bool found = false;
    for (int i = 0; i < 6; i++) {
        char hx[8];
        hex_rgb(picked[i], hx);
        if (skip_hex && skip_hex[0] && strcasecmp(hx, skip_hex) == 0) continue;
        double lum = lum_rgb(picked[i]);
        double s = 0.0, v = 0.0;
        rgb_to_hsv(picked[i], &s, &v);
        double sc = fabs(lum - target_lum) * 2.1 + s * 1.0;
        if (sc > best_sc) {
            best_sc = sc;
            best = picked[i];
            found = true;
        }
    }
    if (found) hex_rgb(best, out);
    else snprintf(out, 8, "%s", (target_lum < 0.62) ? "#FFFFFF" : "#0028D8");
}

static int analyze_spots(const char *fg_path, bool has_maps, double lum[GRID_H][GRID_W], double energy[GRID_H][GRID_W], Spot out_spots[4], char analysis[192]) {
    if (!has_maps) {
        out_spots[0].x = 0.50; out_spots[0].y = 0.22; out_spots[0].scale = 1.0;
        out_spots[0].overlap = 0.0; out_spots[0].sky_lum = 0.5;
        snprintf(out_spots[0].label, sizeof(out_spots[0].label), "TOP");
        snprintf(analysis, 192, "Standard layout");
        return 1;
    }

    float fg[GRID_H][GRID_W];
    memset(fg, 0, sizeof(fg));
    bool has_fg = false;
    double subj_cx = 0.5;

    if (fg_path && fg_path[0]) {
        Image fgim;
        if (load_image(fg_path, &fgim)) {
            double total_fg = 0.0, wx_sum = 0.0;
            for (int gy = 0; gy < GRID_H; gy++) {
                int sy = (int)((gy + 0.5) * fgim.h / GRID_H);
                if (sy >= fgim.h) sy = fgim.h - 1;
                for (int gx = 0; gx < GRID_W; gx++) {
                    int sx = (int)((gx + 0.5) * fgim.w / GRID_W);
                    if (sx >= fgim.w) sx = fgim.w - 1;
                    unsigned char a = fgim.rgba[((size_t)sy * (size_t)fgim.w + (size_t)sx) * 4 + 3];
                    if (a > 110) {
                        fg[gy][gx] = 1.0f;
                        total_fg += 1.0;
                        wx_sum += (double)gx;
                    }
                }
            }
            double area = (double)GRID_H * (double)GRID_W;
            if (total_fg >= 0.04 * area && total_fg <= 0.88 * area) {
                has_fg = true;
                subj_cx = (wx_sum / total_fg) / (double)GRID_W;
            }
            img_free(&fgim);
        }
    }

    const int bw = 32, bh = 12;
    Spot cands[512];
    int nc = 0;

    for (int cy = 9; cy < 34; cy += 2) {
        int y0 = cy - bh / 2; if (y0 < 0) y0 = 0;
        int y1 = cy + bh / 2; if (y1 > GRID_H) y1 = GRID_H;
        int y_mid = y0 + (int)((y1 - y0) * 0.66);
        if (y1 <= y0 || y_mid <= y0) continue;

        for (int cx = 18; cx < 79; cx += 3) {
            if (nc >= 512) break;
            int x0 = cx - bw / 2; if (x0 < 0) x0 = 0;
            int x1 = cx + bw / 2; if (x1 > GRID_W) x1 = GRID_W;
            if (x1 <= x0) continue;

            double sum_e = 0.0, sum_l = 0.0, sum_up = 0.0, sum_lo = 0.0, sum_tot = 0.0;
            int cnt_all = 0, cnt_up = 0, cnt_lo = 0;
            for (int y = y0; y < y1; y++) {
                for (int x = x0; x < x1; x++) {
                    sum_e += energy[y][x];
                    sum_tot += fg[y][x];
                    cnt_all++;
                    if (y < y_mid) { sum_l += lum[y][x]; sum_up += fg[y][x]; cnt_up++; }
                    else { sum_lo += fg[y][x]; cnt_lo++; }
                }
            }
            double local_e = sum_e / cnt_all;
            double local_l = sum_l / cnt_up;
            double calm = (1.0 - fmin(1.0, local_e * 6.0)) * 1.4;
            double top_pref = 1.0 - ((double)cy / GRID_H) * 0.9;
            double sc = 0.0, scale = 1.0, total = 0.0;

            if (has_fg) {
                double upper = sum_up / cnt_up;
                double lower = (cnt_lo > 0) ? (sum_lo / cnt_lo) : 0.0;
                total = sum_tot / cnt_all;
                if (upper > 0.38) continue;
                double readab = (1.0 - upper) * 2.5;
                double overlap_bonus = 1.2 - fabs(lower - 0.25) * 2.2;
                double balance = 0.35 * (1.0 - fabs((double)cx / GRID_W - 0.5));
                sc = readab + overlap_bonus + calm + top_pref * 0.6 + balance;
                scale = (upper < 0.05 && local_e < 0.04) ? 1.12 : ((upper < 0.16) ? 0.98 : 0.90);
            } else {
                double center_b = 0.45 * (1.0 - fabs((double)cx / GRID_W - 0.5));
                sc = calm * 2.0 + top_pref * 0.8 + center_b;
                scale = (local_e < 0.05) ? 1.04 : 0.94;
            }

            Spot sp;
            sp.x = round(((double)cx / GRID_W) * 1000.0) / 1000.0;
            sp.y = round(((double)cy / GRID_H) * 1000.0) / 1000.0;
            sp.scale = round(scale * 100.0) / 100.0;
            sp.overlap = round(total * 100.0) / 100.0;
            sp.sky_lum = round(local_l * 1000.0) / 1000.0;
            sp.score = sc;
            spot_label(sp.x, sp.y, sp.label);
            cands[nc++] = sp;
        }
    }

    qsort(cands, (size_t)nc, sizeof(Spot), cmp_spot_desc);
    int n_out = 0;
    for (int i = 0; i < nc && n_out < 4; i++) {
        bool far = true;
        for (int j = 0; j < n_out; j++) {
            double dx = cands[i].x - out_spots[j].x;
            double dy = cands[i].y - out_spots[j].y;
            if (sqrt(dx * dx + dy * dy) < 0.26) { far = false; break; }
        }
        if (far) out_spots[n_out++] = cands[i];
    }
    if (n_out == 0) {
        out_spots[0].x = 0.50; out_spots[0].y = 0.22; out_spots[0].scale = 1.0;
        out_spots[0].overlap = 0.0; out_spots[0].sky_lum = 0.5;
        snprintf(out_spots[0].label, sizeof(out_spots[0].label), "TOP");
        n_out = 1;
    }

    const Spot *best = &out_spots[0];
    const char *side = (subj_cx < 0.42) ? "left-weighted" : ((subj_cx > 0.58) ? "right-weighted" : "centered");
    const char *tone = (best->sky_lum < 0.36) ? "dark" : ((best->sky_lum > 0.68) ? "bright" : "balanced");
    if (has_fg) {
        snprintf(analysis, 192, "Subject %s • Best: %s (%d%% depth) • %s sky",
                 side, best->label, (int)(best->overlap * 100.0), tone);
    } else {
        snprintf(analysis, 192, "Calmest area: %s • %s backdrop (no cutout)",
                 best->label, tone);
    }
    return n_out;
}

int main(int argc, char **argv) {
    if (argc < 2 || !argv[1][0]) {
        puts("{\"palette\":[],\"bestSpot\":{\"x\":0.5,\"y\":0.22,\"scale\":1.0,\"overlap\":0.0,\"skyLum\":0.5,\"label\":\"TOP\"},\"spots\":[],\"suggestions\":[],\"analysis\":\"\"}");
        return 0;
    }
    const char *bg_path = argv[1];
    const char *fg_path = (argc >= 3) ? argv[2] : "";

    RGB picked[6] = {{255,255,255},{248,224,0},{40,216,255},{216,24,0},{0,168,56},{0,40,216}};
    double grid_rgb[GRID_H][GRID_W][3];
    double lum[GRID_H][GRID_W];
    double energy[GRID_H][GRID_W];
    bool has_maps = false;

    Image bg;
    if (load_image(bg_path, &bg)) {
        extract_palette(&bg, picked);
        sample_grid(&bg, grid_rgb, lum, energy);
        has_maps = true;
        img_free(&bg);
    }

    Spot spots[4];
    char analysis[192];
    int n_spots = analyze_spots(fg_path, has_maps, lum, energy, spots, analysis);
    const Spot *best = &spots[0];
    const Spot *alt = (n_spots > 1) ? &spots[1] : best;
    double sky_lum = best->sky_lum;

    char pal_hex[6][8];
    for (int i = 0; i < 6; i++) hex_rgb(picked[i], pal_hex[i]);
    char accent1[8], accent2[8];
    pick_contrast_accent(picked, sky_lum, "", accent1);
    pick_contrast_accent(picked, sky_lum, accent1, accent2);
    const char *hi_text = (sky_lum < 0.66) ? "#FFFFFF" : "#0B1240";
    const char *hi_outline = (sky_lum < 0.80) ? "#000000" : "#FFFFFF";
    const char *card_bg = (sky_lum >= 0.42) ? "#0B1240" : "#000000";

    double pop_y = (best->y + 0.03 < 0.55) ? (best->y + 0.03) : 0.55;
    double pop_sc = round(((best->scale + 0.12 < 1.5) ? (best->scale + 0.12) : 1.5) * 100.0) / 100.0;
    double clean_sc = round(((best->scale - 0.06 > 0.85) ? (best->scale - 0.06) : 0.85) * 100.0) / 100.0;

    printf("{\"palette\":[\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\"],",
           pal_hex[0], pal_hex[1], pal_hex[2], pal_hex[3], pal_hex[4], pal_hex[5]);
    printf("\"bestSpot\":{\"x\":%.3f,\"y\":%.3f,\"scale\":%.2f,\"overlap\":%.2f,\"skyLum\":%.3f,\"label\":\"%s\"},",
           best->x, best->y, best->scale, best->overlap, best->sky_lum, best->label);
    fputs("\"spots\":[", stdout);
    for (int i = 0; i < n_spots; i++) {
        if (i > 0) putchar(',');
        printf("{\"x\":%.3f,\"y\":%.3f,\"scale\":%.2f,\"overlap\":%.2f,\"skyLum\":%.3f,\"label\":\"%s\"}",
               spots[i].x, spots[i].y, spots[i].scale, spots[i].overlap, spots[i].sky_lum, spots[i].label);
    }
    printf("],\"skyLuminance\":%.3f,\"suggestions\":[", round(sky_lum * 1000.0) / 1000.0);
    printf("{\"id\":\"auto_best\",\"name\":\"AUTO BEST\",\"desc\":\"%s • 3D\",\"x\":%.3f,\"y\":%.3f,\"scale\":%.2f,\"color\":\"%s\",\"autoShade\":true,\"outlineColor\":\"%s\",\"outlineWidth\":3.2,\"shadeSteps\":3,\"shadeX\":2,\"shadeY\":4,\"shadowEnabled\":true,\"shadowColor\":\"#000000\",\"shadowBlur\":10,\"shadowOffsetX\":3,\"shadowOffsetY\":6,\"bgEnabled\":false,\"rotation\":0,\"letterSpacing\":4,\"morphDigits\":true},",
           best->label, best->x, best->y, best->scale, hi_text, hi_outline);
    printf("{\"id\":\"accent_pop\",\"name\":\"ACCENT POP\",\"desc\":\"Wallpaper tint\",\"x\":%.3f,\"y\":%.3f,\"scale\":%.2f,\"color\":\"%s\",\"autoShade\":true,\"outlineColor\":\"#000000\",\"outlineWidth\":3.8,\"shadeSteps\":4,\"shadeX\":3,\"shadeY\":5,\"shadowEnabled\":true,\"shadowColor\":\"%s\",\"shadowBlur\":14,\"shadowOffsetX\":0,\"shadowOffsetY\":4,\"bgEnabled\":false,\"rotation\":-2,\"letterSpacing\":5,\"morphDigits\":true},",
           best->x, pop_y, pop_sc, accent1, accent2);
    printf("{\"id\":\"frost_card\",\"name\":\"FROST CARD\",\"desc\":\"%s • Card\",\"x\":%.3f,\"y\":%.3f,\"scale\":0.90,\"color\":\"#FFFFFF\",\"autoShade\":true,\"outlineColor\":\"#000000\",\"outlineWidth\":2.0,\"shadeSteps\":2,\"shadeX\":1,\"shadeY\":2,\"shadowEnabled\":true,\"shadowColor\":\"#000000\",\"shadowBlur\":8,\"shadowOffsetX\":2,\"shadowOffsetY\":3,\"bgEnabled\":true,\"bgColor\":\"%s\",\"bgOpacity\":0.64,\"bgRadius\":8,\"bgBlur\":10,\"bgPadding\":20,\"bgSlant\":12,\"rotation\":0,\"letterSpacing\":4,\"morphDigits\":true},",
           alt->label, alt->x, alt->y, card_bg);
    printf("{\"id\":\"clean_min\",\"name\":\"CLEAN SKY\",\"desc\":\"Minimal crisp\",\"x\":%.3f,\"y\":%.3f,\"scale\":%.2f,\"color\":\"%s\",\"autoShade\":false,\"outlineColor\":\"%s\",\"outlineWidth\":2.2,\"shadowEnabled\":true,\"shadowColor\":\"#000000\",\"shadowBlur\":12,\"shadowOffsetX\":0,\"shadowOffsetY\":4,\"bgEnabled\":false,\"rotation\":0,\"letterSpacing\":6,\"morphDigits\":true}",
           best->x, best->y, clean_sc, hi_text, hi_outline);
    fputs("],\"analysis\":\"", stdout);
    for (const unsigned char *p = (const unsigned char *)analysis; *p; p++) {
        switch (*p) {
            case '"':  fputs("\\\"", stdout); break;
            case '\\': fputs("\\\\", stdout); break;
            case '\b': fputs("\\b", stdout);  break;
            case '\f': fputs("\\f", stdout);  break;
            case '\n': fputs("\\n", stdout);  break;
            case '\r': fputs("\\r", stdout);  break;
            case '\t': fputs("\\t", stdout);  break;
            default:
                if (*p < 0x20) printf("\\u%04x", (unsigned)*p);
                else putchar((int)*p);
                break;
        }
    }
    fputs("\"}\n", stdout);
    return 0;
}
