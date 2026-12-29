/*
 * dotz_img.h — Shared PNG / JPEG / WebP magic detection & safe helper primitives.
 * Header-only; keeps image-format sniffing consistent across all native dotz helpers.
 */
#ifndef DOTZ_IMG_H
#define DOTZ_IMG_H

#include <stdbool.h>
#include <stddef.h>
#include <string.h>

static inline bool dotz_has_magic_png(const unsigned char *b, size_t n) {
    static const unsigned char sig[8] = { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A };
    return b && n >= 8 && memcmp(b, sig, 8) == 0;
}

static inline bool dotz_has_magic_jpeg(const unsigned char *b, size_t n) {
    return b && n >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;
}

static inline bool dotz_has_magic_webp(const unsigned char *b, size_t n) {
    return b && n >= 12 && memcmp(b, "RIFF", 4) == 0 && memcmp(b + 8, "WEBP", 4) == 0;
}

#ifdef DOTZ_IMG_ENABLE_PNG_MEM
#include <png.h>
typedef struct {
    const unsigned char *data;
    size_t size;
    size_t pos;
} DotzPngMem;

static inline void dotz_png_mem_read(png_structp png_ptr, png_bytep out, png_size_t count) {
    DotzPngMem *m = (DotzPngMem *)png_get_io_ptr(png_ptr);
    if (!m || m->pos + count > m->size) {
        png_error(png_ptr, "truncated png");
        return;
    }
    memcpy(out, m->data + m->pos, count);
    m->pos += count;
}
#endif

#ifdef DOTZ_IMG_ENABLE_JPEG_ERR
#include <setjmp.h>
#include <jpeglib.h>
typedef struct {
    struct jpeg_error_mgr pub;
    jmp_buf env;
} DotzJpegErr;

static inline void dotz_jpeg_err_exit(j_common_ptr cinfo) {
    DotzJpegErr *e = (DotzJpegErr *)cinfo->err;
    longjmp(e->env, 1);
}
#endif

#endif /* DOTZ_IMG_H */
