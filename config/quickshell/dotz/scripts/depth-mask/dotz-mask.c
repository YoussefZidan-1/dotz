/*
 * dotz-mask: Native C11 color-aware border flood-fill cutout generator.
 *
 * Accelerates the `auto-edge` fast path of gen-depth-mask.py (PNG/JPEG/WebP -> RGBA PNG).
 * Runs in ~15-40 ms with zero Python/NumPy/Pillow startup overhead.
 *
 * Exit codes:
 *   0 - Clean cutout written to <out-png> (existing alpha preserved or flood-fill succeeded)
 *   1 - Not a clean smooth-backdrop illustration (caller should fall back to rembg neural matting)
 *   2 - Invalid usage / I/O error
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
#include <jpeglib.h>
#include <webp/decode.h>

#define MAX_PIXELS (16384UL * 16384UL)

typedef struct {
    int w, h;
    unsigned char *rgba;
} Image;

static void img_free(Image *im) {
    if (im && im->rgba) { free(im->rgba); im->rgba = NULL; }
}

static bool has_magic_png(const unsigned char *b, size_t n) {
    static const unsigned char sig[8] = {0x89,'P','N','G',0x0D,0x0A,0x1A,0x0A};
    return n >= 8 && memcmp(b, sig, 8) == 0;
}

static bool has_magic_jpeg(const unsigned char *b, size_t n) {
    return n >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;
}

static bool has_magic_webp(const unsigned char *b, size_t n) {
    return n >= 12 && memcmp(b, "RIFF", 4) == 0 && memcmp(b + 8, "WEBP", 4) == 0;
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
    int bd = png_get_bit_depth(png, info);
    int ct = png_get_color_type(png, info);
    if (bd == 16) png_set_strip_16(png);
    if (ct == PNG_COLOR_TYPE_PALETTE) png_set_palette_to_rgb(png);
    if (ct == PNG_COLOR_TYPE_GRAY && bd < 8) png_set_expand_gray_1_2_4_to_8(png);
    if (png_get_valid(png, info, PNG_INFO_tRNS)) png_set_tRNS_to_alpha(png);
    if (ct == PNG_COLOR_TYPE_RGB || ct == PNG_COLOR_TYPE_GRAY || ct == PNG_COLOR_TYPE_PALETTE)
        png_set_filler(png, 0xFF, PNG_FILLER_AFTER);
    if (ct == PNG_COLOR_TYPE_GRAY || ct == PNG_COLOR_TYPE_GRAY_ALPHA)
        png_set_gray_to_rgb(png);
    png_read_update_info(png, info);

    unsigned char *rgba = malloc((size_t)w * (size_t)h * 4);
    png_bytep *rows = malloc((size_t)h * sizeof(png_bytep));
    if (!rgba || !rows) {
        free(rgba); free(rows);
        png_destroy_read_struct(&png, &info, NULL);
        fclose(f);
        return false;
    }
    for (png_uint_32 y = 0; y < h; y++) rows[y] = rgba + (size_t)y * (size_t)w * 4;
    png_read_image(png, rows);
    free(rows);
    png_destroy_read_struct(&png, &info, NULL);
    fclose(f);
    out->w = (int)w; out->h = (int)h; out->rgba = rgba;
    return true;
}

struct MaskJpegErr {
    struct jpeg_error_mgr pub;
    jmp_buf env;
};

static void mask_jpeg_err_exit(j_common_ptr cinfo) {
    longjmp(((struct MaskJpegErr *)cinfo->err)->env, 1);
}

static bool decode_jpeg(const unsigned char *buf, size_t n, Image *out) {
    struct jpeg_decompress_struct cinfo;
    struct MaskJpegErr jerr;
    unsigned char *rgba = NULL;
    unsigned char *row = NULL;
    cinfo.err = jpeg_std_error(&jerr.pub);
    jerr.pub.error_exit = mask_jpeg_err_exit;
    if (setjmp(jerr.env)) {
        free(rgba); free(row);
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
    jpeg_start_decompress(&cinfo);
    int w = (int)cinfo.output_width, h = (int)cinfo.output_height;
    if (w <= 0 || h <= 0 || (unsigned long)w * h > MAX_PIXELS) {
        jpeg_destroy_decompress(&cinfo);
        return false;
    }
    rgba = malloc((size_t)w * (size_t)h * 4);
    row = malloc((size_t)w * 3);
    if (!rgba || !row) {
        free(rgba); free(row);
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
    out->w = w; out->h = h; out->rgba = rgba;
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
    if (!rgba) { WebPFree(dec); return false; }
    memcpy(rgba, dec, bytes);
    WebPFree(dec);
    out->w = w; out->h = h; out->rgba = rgba;
    return true;
}

static bool load_image(const char *path, Image *out) {
    memset(out, 0, sizeof(*out));
    size_t n = 0;
    unsigned char *buf = slurp_file(path, &n);
    if (!buf) return false;
    bool ok = false;
    if (has_magic_png(buf, n)) {
        free(buf); buf = NULL;
        ok = decode_png(path, out);
    } else if (has_magic_jpeg(buf, n)) {
        ok = decode_jpeg(buf, n, out);
    } else if (has_magic_webp(buf, n)) {
        ok = decode_webp(buf, n, out);
    }
    free(buf);
    return ok;
}

static bool write_png_rgba(const char *path, const Image *im) {
    FILE *f = fopen(path, "wb");
    if (!f) return false;
    png_structp png = png_create_write_struct(PNG_LIBPNG_VER_STRING, NULL, NULL, NULL);
    if (!png) { fclose(f); return false; }
    png_infop info = png_create_info_struct(png);
    if (!info) { png_destroy_write_struct(&png, NULL); fclose(f); return false; }
    if (setjmp(png_jmpbuf(png))) {
        png_destroy_write_struct(&png, &info);
        fclose(f);
        return false;
    }
    png_init_io(png, f);
    png_set_compression_level(png, 4); /* fast + compact */
    png_set_IHDR(png, info, (png_uint_32)im->w, (png_uint_32)im->h, 8,
                 PNG_COLOR_TYPE_RGBA, PNG_INTERLACE_NONE,
                 PNG_COMPRESSION_TYPE_DEFAULT, PNG_FILTER_TYPE_DEFAULT);
    png_write_info(png, info);
    png_bytep *rows = malloc((size_t)im->h * sizeof(png_bytep));
    if (!rows) { png_destroy_write_struct(&png, &info); fclose(f); return false; }
    for (int y = 0; y < im->h; y++) rows[y] = im->rgba + (size_t)y * (size_t)im->w * 4;
    png_write_image(png, rows);
    png_write_end(png, NULL);
    free(rows);
    png_destroy_write_struct(&png, &info);
    fclose(f);
    return true;
}

static bool resize_cap(Image *im, int max_w, int max_h) {
    if (max_w <= 0 || max_h <= 0 || (im->w <= max_w && im->h <= max_h)) return true;
    double sx = (double)max_w / im->w;
    double sy = (double)max_h / im->h;
    double sc = (sx < sy) ? sx : sy;
    int nw = (int)llround(im->w * sc); if (nw < 1) nw = 1;
    int nh = (int)llround(im->h * sc); if (nh < 1) nh = 1;
    unsigned char *dst = malloc((size_t)nw * (size_t)nh * 4);
    if (!dst) return false;

    if (sc < 0.5) {
        /* Box/area average downscale for >2x reductions to eliminate aliasing */
        for (int y = 0; y < nh; y++) {
            int y0 = (int)floor((double)y * im->h / nh);
            int y1 = (int)ceil((double)(y + 1) * im->h / nh);
            if (y1 > im->h) y1 = im->h;
            if (y1 <= y0) y1 = y0 + 1;
            for (int x = 0; x < nw; x++) {
                int x0 = (int)floor((double)x * im->w / nw);
                int x1 = (int)ceil((double)(x + 1) * im->w / nw);
                if (x1 > im->w) x1 = im->w;
                if (x1 <= x0) x1 = x0 + 1;
                unsigned long sr = 0, sg = 0, sb = 0, sa = 0, c = 0;
                for (int yy = y0; yy < y1; yy++) {
                    const unsigned char *row = im->rgba + (size_t)yy * (size_t)im->w * 4;
                    for (int xx = x0; xx < x1; xx++) {
                        sr += row[xx * 4 + 0]; sg += row[xx * 4 + 1];
                        sb += row[xx * 4 + 2]; sa += row[xx * 4 + 3];
                        c++;
                    }
                }
                unsigned char *o = dst + ((size_t)y * nw + x) * 4;
                o[0] = (unsigned char)(sr / c); o[1] = (unsigned char)(sg / c);
                o[2] = (unsigned char)(sb / c); o[3] = (unsigned char)(sa / c);
            }
        }
    } else {
        for (int y = 0; y < nh; y++) {
            double fy = ((y + 0.5) * im->h / nh) - 0.5;
            if (fy < 0) fy = 0;
            int y0 = (int)fy;
            int y1 = (y0 + 1 < im->h) ? y0 + 1 : y0;
            double wy = fy - y0;
            for (int x = 0; x < nw; x++) {
                double fx = ((x + 0.5) * im->w / nw) - 0.5;
                if (fx < 0) fx = 0;
                int x0 = (int)fx;
                int x1 = (x0 + 1 < im->w) ? x0 + 1 : x0;
                double wx = fx - x0;

                const unsigned char *p00 = im->rgba + ((size_t)y0 * im->w + x0) * 4;
                const unsigned char *p10 = im->rgba + ((size_t)y0 * im->w + x1) * 4;
                const unsigned char *p01 = im->rgba + ((size_t)y1 * im->w + x0) * 4;
                const unsigned char *p11 = im->rgba + ((size_t)y1 * im->w + x1) * 4;
                unsigned char *o = dst + ((size_t)y * nw + x) * 4;
                for (int c = 0; c < 4; c++) {
                    double top = p00[c] * (1.0 - wx) + p10[c] * wx;
                    double bot = p01[c] * (1.0 - wx) + p11[c] * wx;
                    double v = top * (1.0 - wy) + bot * wy;
                    if (v < 0) v = 0;
                    if (v > 255) v = 255;
                    o[c] = (unsigned char)(v + 0.5);
                }
            }
        }
    }
    free(im->rgba);
    im->rgba = dst;
    im->w = nw;
    im->h = nh;
    return true;
}

static int cmp_int(const void *a, const void *b) {
    return (*(const int *)a) - (*(const int *)b);
}

static inline int pix_l1(const unsigned char *p, const unsigned char *q) {
    return abs((int)p[0] - q[0]) + abs((int)p[1] - q[1]) + abs((int)p[2] - q[2]);
}

int main(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: dotz-mask <bg-path> <out-png> [max-w] [max-h]\n");
        return 2;
    }
    const char *bg_path = argv[1];
    const char *out_path = argv[2];
    int max_w = (argc >= 4) ? atoi(argv[3]) : 1920;
    int max_h = (argc >= 5) ? atoi(argv[4]) : 1080;

    Image im;
    if (!load_image(bg_path, &im)) return 1;

    size_t npix = (size_t)im.w * (size_t)im.h;
    /* Fast path: preserve genuine existing transparency (>=12% transparent & max alpha > 235) */
    size_t transp = 0;
    unsigned char max_a = 0;
    for (size_t i = 0; i < npix; i++) {
        unsigned char a = im.rgba[i * 4 + 3];
        if (a < 20) transp++;
        if (a > max_a) max_a = a;
    }
    if ((double)transp / (double)npix >= 0.12 && max_a > 235) {
        bool ok = resize_cap(&im, max_w, max_h) && write_png_rgba(out_path, &im);
        img_free(&im);
        return ok ? 0 : 1;
    }

    if (!resize_cap(&im, max_w, max_h)) { img_free(&im); return 1; }
    int w = im.w, h = im.h;
    npix = (size_t)w * (size_t)h;
    if (w < 64 || h < 64) { img_free(&im); return 1; }

    /* 1) Top-row smoothness check — busy photos exit fast for rembg */
    int *top_diffs = malloc((size_t)(w - 1) * sizeof(int));
    if (!top_diffs) { img_free(&im); return 1; }
    int smooth_cnt = 0;
    for (int x = 0; x < w - 1; x++) {
        int d = pix_l1(im.rgba + (size_t)x * 4, im.rgba + (size_t)(x + 1) * 4);
        top_diffs[x] = d;
        if (d < 18) smooth_cnt++;
    }
    qsort(top_diffs, (size_t)(w - 1), sizeof(int), cmp_int);
    int med_top = top_diffs[(w - 1) / 2];
    free(top_diffs);
    if (med_top > 10 || (double)smooth_cnt / (double)(w - 1) < 0.80) {
        img_free(&im);
        return 1;
    }

    enum { FL_INK = 1, FL_BARRIER = 2, FL_VISITED = 4, FL_BG = 8, FL_SPECK = 16 };
    int16_t *grad = calloc(npix, sizeof(int16_t));
    uint8_t *flags = calloc(npix, 1);
    int32_t *queue = malloc(npix * sizeof(int32_t));
    if (!grad || !flags || !queue) {
        free(grad); free(flags); free(queue);
        img_free(&im);
        return 1;
    }

    /* Compute max neighbor RGB L1 step gradient & ink mask */
    size_t ink_cnt = 0;
    for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
            size_t idx = (size_t)y * w + x;
            const unsigned char *p = im.rgba + idx * 4;
            int mx = p[0]; if (p[1] > mx) mx = p[1]; if (p[2] > mx) mx = p[2];
            int mn = p[0]; if (p[1] < mn) mn = p[1]; if (p[2] < mn) mn = p[2];
            if (mx < 90 && (mx - mn) < 55) { flags[idx] |= FL_INK; ink_cnt++; }

            if (x + 1 < w) {
                int16_t d = (int16_t)pix_l1(p, p + 4);
                if (d > grad[idx]) grad[idx] = d;
                if (d > grad[idx + 1]) grad[idx + 1] = d;
            }
            if (y + 1 < h) {
                int16_t d = (int16_t)pix_l1(p, p + (size_t)w * 4);
                if (d > grad[idx]) grad[idx] = d;
                if (d > grad[idx + w]) grad[idx + w] = d;
            }
        }
    }
    if ((double)ink_cnt / (double)npix < 0.004) {
        free(grad); free(flags); free(queue);
        img_free(&im);
        return 1;
    }
    for (size_t i = 0; i < npix; i++) {
        if ((flags[i] & FL_INK) || grad[i] > 30) flags[i] |= FL_BARRIER;
    }

    /* Sample top-edge median RGB & backdrop spread */
    int step = w / 32; if (step < 1) step = 1;
    int sr[128], sg[128], sb[128], ns = 0;
    for (int x = 0; x < w && ns < 128; x += step) {
        const unsigned char *p = im.rgba + (size_t)x * 4;
        sr[ns] = p[0]; sg[ns] = p[1]; sb[ns] = p[2]; ns++;
    }
    qsort(sr, (size_t)ns, sizeof(int), cmp_int);
    qsort(sg, (size_t)ns, sizeof(int), cmp_int);
    qsort(sb, (size_t)ns, sizeof(int), cmp_int);
    int mr = sr[ns / 2], mg = sg[ns / 2], mb = sb[ns / 2];
    int max_spread = 0;
    for (int x = 0; x < w; x += step) {
        const unsigned char *p = im.rgba + (size_t)x * 4;
        int d = abs((int)p[0] - mr) + abs((int)p[1] - mg) + abs((int)p[2] - mb);
        if (d > max_spread) max_spread = d;
    }
    double env_lim = (double)(max_spread + 110) * 1.9;
    if (env_lim < 240.0) env_lim = 240.0;

    /* 2) Seed top + left/right borders (stop above bottom 8% margin) */
    size_t qh = 0, qt = 0;
    for (int x = 0; x < w; x += 2) {
        size_t idx = (size_t)x;
        if (!(flags[idx] & (FL_VISITED | FL_INK)) && grad[idx] <= 24) {
            flags[idx] |= FL_VISITED; queue[qt++] = (int32_t)idx;
        }
    }
    int y_lim = (int)(h * 0.92);
    for (int y = 0; y < y_lim; y += 2) {
        size_t l = (size_t)y * w;
        size_t r = l + (size_t)(w - 1);
        if (!(flags[l] & (FL_VISITED | FL_INK)) && grad[l] <= 24) { flags[l] |= FL_VISITED; queue[qt++] = (int32_t)l; }
        if (!(flags[r] & (FL_VISITED | FL_INK)) && grad[r] <= 24) { flags[r] |= FL_VISITED; queue[qt++] = (int32_t)r; }
    }
    if (qt == 0) {
        free(grad); free(flags); free(queue);
        img_free(&im);
        return 1;
    }

    static const int dx[4] = {0, 0, -1, 1};
    static const int dy[4] = {-1, 1, 0, 0};
    size_t bg_cnt = 0;
    while (qh < qt) {
        int32_t cur = queue[qh++];
        flags[cur] |= FL_BG;
        bg_cnt++;
        int cy = cur / w, cx = cur % w;
        const unsigned char *cp = im.rgba + (size_t)cur * 4;
        for (int k = 0; k < 4; k++) {
            int ny = cy + dy[k], nx = cx + dx[k];
            if (ny < 0 || ny >= h || nx < 0 || nx >= w) continue;
            size_t ni = (size_t)ny * w + nx;
            if (flags[ni] & (FL_VISITED | FL_BARRIER)) continue;
            const unsigned char *np = im.rgba + ni * 4;
            if (pix_l1(np, cp) > 22) continue;
            int env = abs((int)np[0] - mr) + abs((int)np[1] - mg) + abs((int)np[2] - mb);
            if ((double)env > env_lim) continue;
            flags[ni] |= FL_VISITED;
            queue[qt++] = (int32_t)ni;
        }
    }

    /* 3) Plausibility & hard-edge boundary checks */
    double bg_frac = (double)bg_cnt / (double)npix;
    if (bg_frac < 0.14 || bg_frac > 0.84) {
        free(grad); free(flags); free(queue);
        img_free(&im);
        return 1;
    }
    size_t edge_cnt = 0, hard_cnt = 0;
    for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
            size_t i = (size_t)y * w + x;
            if (flags[i] & FL_BG) continue;
            bool touch = (y > 0 && (flags[i - w] & FL_BG)) || (y + 1 < h && (flags[i + w] & FL_BG)) ||
                         (x > 0 && (flags[i - 1] & FL_BG)) || (x + 1 < w && (flags[i + 1] & FL_BG));
            if (touch) {
                edge_cnt++;
                if (flags[i] & FL_BARRIER) hard_cnt++;
            }
        }
    }
    if (edge_cnt == 0 || (double)hard_cnt / (double)edge_cnt < 0.55) {
        free(grad); free(flags); free(queue);
        img_free(&im);
        return 1;
    }

    /* 3b) Remove isolated dithering/JPEG speckles inside backdrop (3 passes) */
    for (int pass = 0; pass < 3; pass++) {
        bool any = false;
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                size_t i = (size_t)y * w + x;
                flags[i] &= (uint8_t)~FL_SPECK;
                if (flags[i] & (FL_BG | FL_INK)) continue;
                int nb = 0;
                if (y > 0) nb += (flags[i - w] & FL_BG) ? 1 : 0;
                if (y + 1 < h) nb += (flags[i + w] & FL_BG) ? 1 : 0;
                if (x > 0) nb += (flags[i - 1] & FL_BG) ? 1 : 0;
                if (x + 1 < w) nb += (flags[i + 1] & FL_BG) ? 1 : 0;
                if (y > 1) nb += (flags[i - 2 * w] & FL_BG) ? 1 : 0;
                if (y + 2 < h) nb += (flags[i + 2 * w] & FL_BG) ? 1 : 0;
                if (x > 1) nb += (flags[i - 2] & FL_BG) ? 1 : 0;
                if (x + 2 < w) nb += (flags[i + 2] & FL_BG) ? 1 : 0;
                if (nb >= 5) { flags[i] |= FL_SPECK; any = true; }
            }
        }
        if (!any) break;
        for (size_t i = 0; i < npix; i++) {
            if (flags[i] & FL_SPECK) flags[i] |= FL_BG;
        }
    }

    /* 4) Final alpha channel + fringe drop + outer ink AA softening */
    for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
            size_t i = (size_t)y * w + x;
            unsigned char *p = im.rgba + i * 4;
            if (flags[i] & FL_BG) { p[3] = 0; continue; }
            bool touch = (y > 0 && (flags[i - w] & FL_BG)) || (y + 1 < h && (flags[i + w] & FL_BG)) ||
                         (x > 0 && (flags[i - 1] & FL_BG)) || (x + 1 < w && (flags[i + 1] & FL_BG));
            int mx = p[0]; if (p[1] > mx) mx = p[1]; if (p[2] > mx) mx = p[2];
            if (touch && !(flags[i] & FL_INK) && grad[i] <= 60 && mx >= 110) p[3] = 0;
            else p[3] = 255;
        }
    }
    uint8_t *alpha_copy = malloc(npix);
    if (alpha_copy) {
        for (size_t i = 0; i < npix; i++) alpha_copy[i] = im.rgba[i * 4 + 3];
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                size_t i = (size_t)y * w + x;
                if (alpha_copy[i] != 255) continue;
                bool z = (y > 0 && alpha_copy[i - w] == 0) || (y + 1 < h && alpha_copy[i + w] == 0) ||
                         (x > 0 && alpha_copy[i - 1] == 0) || (x + 1 < w && alpha_copy[i + 1] == 0);
                if (!z) continue;
                unsigned char *p = im.rgba + i * 4;
                int mx = p[0]; if (p[1] > mx) mx = p[1]; if (p[2] > mx) mx = p[2];
                if (mx >= 45 && mx < 140) {
                    int a = (int)llround(255.0 - (mx - 30) * 1.4);
                    if (a < 140) a = 140;
                    if (a > 255) a = 255;
                    p[3] = (unsigned char)a;
                }
            }
        }
        free(alpha_copy);
    }

    /* 5) Tight alpha bounding-box crop (saves VRAM, decode & alpha overdraw) */
    int min_x = w, min_y = h, max_x = -1, max_y = -1;
    for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
            size_t i = (size_t)y * w + x;
            if (im.rgba[i * 4 + 3] > 0) {
                if (x < min_x) min_x = x;
                if (x > max_x) max_x = x;
                if (y < min_y) min_y = y;
                if (y > max_y) max_y = y;
            }
        }
    }

    char rect_path[4096];
    int rect_len = snprintf(rect_path, sizeof(rect_path), "%s.rect.json", out_path);
    bool has_rect_path = (rect_len > 0 && rect_len < (int)sizeof(rect_path));
    bool ok = false;
    if (max_x >= min_x && max_y >= min_y) {
        if (min_x > 0) min_x--;
        if (min_y > 0) min_y--;
        if (max_x + 1 < w) max_x++;
        if (max_y + 1 < h) max_y++;
        int cw = max_x - min_x + 1;
        int ch = max_y - min_y + 1;
        double ratio = (double)((size_t)cw * (size_t)ch) / (double)((size_t)w * (size_t)h);
        if (ratio < 0.90) {
            unsigned char *cropped = malloc((size_t)cw * (size_t)ch * 4);
            if (cropped) {
                for (int y = 0; y < ch; y++) {
                    memcpy(cropped + (size_t)y * (size_t)cw * 4,
                           im.rgba + ((size_t)(min_y + y) * (size_t)w + (size_t)min_x) * 4,
                           (size_t)cw * 4);
                }
                Image cim = { .w = cw, .h = ch, .rgba = cropped };
                ok = write_png_rgba(out_path, &cim);
                free(cropped);
                if (ok && has_rect_path) {
                    FILE *rf = fopen(rect_path, "wb");
                    if (rf) {
                        fprintf(rf, "{\"x\":%.6f,\"y\":%.6f,\"w\":%.6f,\"h\":%.6f,\"srcW\":%d,\"srcH\":%d}\n",
                                (double)min_x / (double)w,
                                (double)min_y / (double)h,
                                (double)cw / (double)w,
                                (double)ch / (double)h,
                                w, h);
                        fclose(rf);
                    }
                }
            }
        }
    }
    if (!ok) {
        if (has_rect_path) remove(rect_path);
        ok = write_png_rgba(out_path, &im);
    }
    free(grad); free(flags); free(queue);
    img_free(&im);
    return ok ? 0 : 1;
}
