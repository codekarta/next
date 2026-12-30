/* PDFium page rasterizer. Loads the vendored shared library at run time. */
#if !defined(_WIN32) && !defined(_DEFAULT_SOURCE)
#define _DEFAULT_SOURCE
#endif
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#else
#include <dlfcn.h>
#include <unistd.h>
#ifdef __APPLE__
#include <mach-o/dyld.h>
#endif
#endif

typedef void *FPDF_DOCUMENT;
typedef void *FPDF_PAGE;
typedef void *FPDF_BITMAP;

typedef void (*fn_init)(void);
typedef FPDF_DOCUMENT (*fn_load)(const char *, const char *);
typedef void (*fn_close_doc)(FPDF_DOCUMENT);
typedef int (*fn_page_count)(FPDF_DOCUMENT);
typedef FPDF_PAGE (*fn_load_page)(FPDF_DOCUMENT, int);
typedef void (*fn_close_page)(FPDF_PAGE);
typedef double (*fn_page_width)(FPDF_PAGE);
typedef double (*fn_page_height)(FPDF_PAGE);
typedef FPDF_BITMAP (*fn_bmp_create)(int, int, int);
typedef int (*fn_bmp_fill)(FPDF_BITMAP, int, int, int, int, unsigned long);
typedef void (*fn_render)(FPDF_BITMAP, FPDF_PAGE, int, int, int, int, int, int);
typedef void *(*fn_bmp_buf)(FPDF_BITMAP);
typedef int (*fn_bmp_stride)(FPDF_BITMAP);
typedef void (*fn_bmp_destroy)(FPDF_BITMAP);

static fn_init p_init;
static fn_load p_load;
static fn_close_doc p_close_doc;
static fn_page_count p_page_count;
static fn_load_page p_load_page;
static fn_close_page p_close_page;
static fn_page_width p_page_width;
static fn_page_height p_page_height;
static fn_bmp_create p_bmp_create;
static fn_bmp_fill p_bmp_fill;
static fn_render p_render;
static fn_bmp_buf p_bmp_buf;
static fn_bmp_stride p_bmp_stride;
static fn_bmp_destroy p_bmp_destroy;

static int g_ready = 0;
static int g_tried = 0;

static int file_exists(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return 0;
    fclose(f);
    return 1;
}

static int join2(char *out, size_t cap, const char *a, const char *b) {
    size_t na = strlen(a);
    size_t nb = strlen(b);
    if (na + nb + 2 > cap) return 0;
    memcpy(out, a, na);
    if (na > 0 && a[na - 1] != '/' && a[na - 1] != '\\') {
        out[na++] = '/';
    }
    memcpy(out + na, b, nb + 1);
    return 1;
}

static const char *lib_name(void) {
#ifdef _WIN32
    return "pdfium.dll";
#elif defined(__APPLE__)
    return "libpdfium.dylib";
#else
    return "libpdfium.so";
#endif
}

static int try_load(const char *path) {
#ifdef _WIN32
    HMODULE h = LoadLibraryA(path);
    if (!h) return 0;
#define SYM(dst, name) do { dst = (void *)GetProcAddress(h, name); if (!dst) return 0; } while (0)
#else
    void *h = dlopen(path, RTLD_NOW);
    if (!h) return 0;
#define SYM(dst, name) do { dst = dlsym(h, name); if (!dst) return 0; } while (0)
#endif
    SYM(p_init, "FPDF_InitLibrary");
    SYM(p_load, "FPDF_LoadDocument");
    SYM(p_close_doc, "FPDF_CloseDocument");
    SYM(p_page_count, "FPDF_GetPageCount");
    SYM(p_load_page, "FPDF_LoadPage");
    SYM(p_close_page, "FPDF_ClosePage");
    SYM(p_page_width, "FPDF_GetPageWidth");
    SYM(p_page_height, "FPDF_GetPageHeight");
    SYM(p_bmp_create, "FPDFBitmap_Create");
    SYM(p_bmp_fill, "FPDFBitmap_FillRect");
    SYM(p_render, "FPDF_RenderPageBitmap");
    SYM(p_bmp_buf, "FPDFBitmap_GetBuffer");
    SYM(p_bmp_stride, "FPDFBitmap_GetStride");
    SYM(p_bmp_destroy, "FPDFBitmap_Destroy");
#undef SYM
    p_init();
    g_ready = 1;
    return 1;
}

static int try_dir_lib(const char *dir) {
    char path[4096];
    char nested[4096];
    if (!dir || !dir[0]) return 0;
    if (join2(path, sizeof path, dir, lib_name()) && file_exists(path) && try_load(path)) return 1;
    if (join2(nested, sizeof nested, dir, "lib") && join2(path, sizeof path, nested, lib_name()) && file_exists(path) && try_load(path)) return 1;
    if (join2(nested, sizeof nested, dir, "vendor/pdfium/lib") && join2(path, sizeof path, nested, lib_name()) && file_exists(path) && try_load(path)) return 1;
    if (join2(nested, sizeof nested, dir, "view/vendor/pdfium/lib") && join2(path, sizeof path, nested, lib_name()) && file_exists(path) && try_load(path)) return 1;
    return 0;
}

static void exe_dir(char *out, size_t cap) {
    out[0] = 0;
#ifdef _WIN32
    DWORD n = GetModuleFileNameA(NULL, out, (DWORD)cap);
    if (n == 0 || n >= cap) { out[0] = 0; return; }
#elif defined(__APPLE__)
    uint32_t n = (uint32_t)cap;
    if (_NSGetExecutablePath(out, &n) != 0) { out[0] = 0; return; }
#else
    ssize_t n = readlink("/proc/self/exe", out, cap - 1);
    if (n <= 0) { out[0] = 0; return; }
    out[n] = 0;
#endif
    for (int i = (int)strlen(out) - 1; i >= 0; i--) {
        if (out[i] == '/' || out[i] == '\\') { out[i] = 0; return; }
    }
    out[0] = 0;
}

static int ensure_lib(void) {
    char dir[4096];
    const char *env;
    if (g_ready) return 1;
    if (g_tried) return 0;
    g_tried = 1;
    env = getenv("PDF_DRAW_LIB");
    if (env && env[0] && file_exists(env) && try_load(env)) return 1;
    env = getenv("TERMINAL_ROOT");
    if (try_dir_lib(env)) return 1;
    if (getcwd(dir, sizeof dir) && try_dir_lib(dir)) return 1;
    exe_dir(dir, sizeof dir);
    if (try_dir_lib(dir)) return 1;
    /* .blood/bin/view -> project root */
    if (dir[0]) {
        char parent[4096];
        if (join2(parent, sizeof parent, dir, "..") && try_dir_lib(parent)) return 1;
        if (join2(parent, sizeof parent, dir, "../..") && try_dir_lib(parent)) return 1;
    }
    return 0;
}

static int copy_path(const uint8_t *path, size_t path_len, char *out, size_t cap) {
    if (!path || path_len == 0 || path_len + 1 > cap) return 0;
    memcpy(out, path, path_len);
    out[path_len] = 0;
    return 1;
}

int pdf_draw_ready(void) {
    return ensure_lib() ? 1 : 0;
}

int pdf_draw_page_count(const uint8_t *path, size_t path_len) {
    char file[4096];
    FPDF_DOCUMENT doc;
    int n;
    if (!ensure_lib() || !copy_path(path, path_len, file, sizeof file)) return -1;
    doc = p_load(file, NULL);
    if (!doc) return -1;
    n = p_page_count(doc);
    p_close_doc(doc);
    return n;
}

int pdf_draw_render(
    const uint8_t *path, size_t path_len,
    int page, int max_w, int max_h,
    uint8_t *rgba, size_t rgba_len,
    int *out_w, int *out_h
) {
    char file[4096];
    FPDF_DOCUMENT doc;
    FPDF_PAGE pg;
    FPDF_BITMAP bmp;
    double pw, ph, sx, sy, scale;
    int w, h, stride, y, x;
    unsigned char *src;
    if (!ensure_lib() || !copy_path(path, path_len, file, sizeof file)) return -1;
    if (!rgba || !out_w || !out_h || max_w < 1 || max_h < 1 || page < 0) return -1;
    doc = p_load(file, NULL);
    if (!doc) return -1;
    if (page >= p_page_count(doc)) { p_close_doc(doc); return -1; }
    pg = p_load_page(doc, page);
    if (!pg) { p_close_doc(doc); return -1; }
    pw = p_page_width(pg);
    ph = p_page_height(pg);
    if (pw < 1) pw = 1;
    if (ph < 1) ph = 1;
    sx = (double)max_w / pw;
    sy = (double)max_h / ph;
    scale = sx < sy ? sx : sy;
    w = (int)(pw * scale + 0.5);
    h = (int)(ph * scale + 0.5);
    if (w < 1) w = 1;
    if (h < 1) h = 1;
    if ((size_t)w * (size_t)h * 4u > rgba_len) {
        p_close_page(pg);
        p_close_doc(doc);
        return -1;
    }
    bmp = p_bmp_create(w, h, 0);
    if (!bmp) {
        p_close_page(pg);
        p_close_doc(doc);
        return -1;
    }
    p_bmp_fill(bmp, 0, 0, w, h, 0xFFFFFFFFul);
    p_render(bmp, pg, 0, 0, w, h, 0, 0x01);
    src = (unsigned char *)p_bmp_buf(bmp);
    stride = p_bmp_stride(bmp);
    if (!src || stride < w * 4) {
        p_bmp_destroy(bmp);
        p_close_page(pg);
        p_close_doc(doc);
        return -1;
    }
    for (y = 0; y < h; y++) {
        unsigned char *row = src + y * stride;
        for (x = 0; x < w; x++) {
            size_t di = ((size_t)y * (size_t)w + (size_t)x) * 4u;
            rgba[di] = row[x * 4 + 2];
            rgba[di + 1] = row[x * 4 + 1];
            rgba[di + 2] = row[x * 4];
            rgba[di + 3] = 255;
        }
    }
    *out_w = w;
    *out_h = h;
    p_bmp_destroy(bmp);
    p_close_page(pg);
    p_close_doc(doc);
    return 0;
}
