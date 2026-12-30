/* TrueType text rasterizer for Markdown headings and diagram labels, plus a
 * launcher for web links. Reads simple and composite `glyf` outlines from
 * .ttf and .ttc files and fills them with exact-area antialiasing. */
#if !defined(_WIN32) && !defined(_DEFAULT_SOURCE)
#define _DEFAULT_SOURCE
#endif
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define SLOTS 6
#define MAX_FONT (96u * 1024u * 1024u)

typedef struct {
    uint8_t *data;
    size_t len;
    size_t cmap, loca, glyf, hmtx;
    int cmap_fmt, long_loca, upem, nglyphs, nhmtx, ascent, descent;
} Font;

static Font fonts[SLOTS];

static unsigned u16at(const Font *f, size_t o) {
    if (o + 2 > f->len) return 0;
    return ((unsigned)f->data[o] << 8) | f->data[o + 1];
}
static int i16at(const Font *f, size_t o) {
    unsigned v = u16at(f, o);
    return v >= 0x8000 ? (int)v - 0x10000 : (int)v;
}
static size_t u32at(const Font *f, size_t o) {
    return ((size_t)u16at(f, o) << 16) | u16at(f, o + 2);
}

static size_t table(const Font *f, size_t base, const char *tag) {
    unsigned n = u16at(f, base + 4);
    for (unsigned i = 0; i < n; i++) {
        size_t rec = base + 12 + (size_t)i * 16;
        if (rec + 16 > f->len) return 0;
        if (memcmp(f->data + rec, tag, 4) == 0) {
            size_t off = u32at(f, rec + 8);
            return off < f->len ? off : 0;
        }
    }
    return 0;
}

static int open_font(Font *f, int index) {
    size_t base = 0;
    if (f->len < 64) return 0;
    if (memcmp(f->data, "ttcf", 4) == 0) {
        if ((size_t)index >= u32at(f, 8)) return 0;
        base = u32at(f, 12 + (size_t)index * 4);
    } else if (index != 0) {
        return 0;
    }
    size_t head = table(f, base, "head"), hhea = table(f, base, "hhea");
    size_t maxp = table(f, base, "maxp"), cmap = table(f, base, "cmap");
    f->loca = table(f, base, "loca");
    f->glyf = table(f, base, "glyf");
    f->hmtx = table(f, base, "hmtx");
    if (!head || !hhea || !maxp || !cmap || !f->loca || !f->glyf || !f->hmtx) return 0;
    f->upem = (int)u16at(f, head + 18);
    f->long_loca = i16at(f, head + 50) != 0;
    f->nglyphs = (int)u16at(f, maxp + 4);
    f->ascent = i16at(f, hhea + 4);
    f->descent = i16at(f, hhea + 6);
    f->nhmtx = (int)u16at(f, hhea + 34);
    if (f->upem < 16 || f->nhmtx < 1 || f->nglyphs < 1) return 0;
    unsigned n = u16at(f, cmap + 2);
    for (unsigned i = 0; i < n; i++) {
        size_t rec = cmap + 4 + (size_t)i * 8;
        unsigned plat = u16at(f, rec), enc = u16at(f, rec + 2);
        size_t sub = cmap + u32at(f, rec + 4);
        unsigned fmt = u16at(f, sub);
        if (!(plat == 0 || (plat == 3 && (enc == 1 || enc == 10)))) continue;
        if (fmt == 12 || (fmt == 4 && f->cmap_fmt == 0)) {
            f->cmap = sub;
            f->cmap_fmt = (int)fmt;
        }
    }
    return f->cmap_fmt != 0;
}

static int glyph_of(const Font *f, uint32_t c) {
    size_t t = f->cmap;
    if (f->cmap_fmt == 12) {
        size_t lo = 0, hi = u32at(f, t + 12);
        while (lo < hi) {
            size_t mid = (lo + hi) / 2, g = t + 16 + mid * 12;
            size_t a = u32at(f, g), b = u32at(f, g + 4);
            if (c < a) hi = mid;
            else if (c > b) lo = mid + 1;
            else return (int)(u32at(f, g + 8) + (c - a));
        }
        return 0;
    }
    if (c > 0xffff) return 0;
    unsigned segs = u16at(f, t + 6) / 2;
    size_t ends = t + 14, starts = ends + segs * 2 + 2, deltas = starts + segs * 2, ranges = deltas + segs * 2;
    unsigned lo = 0, hi = segs;
    while (lo < hi) {
        unsigned mid = (lo + hi) / 2;
        if (u16at(f, ends + mid * 2) < c) lo = mid + 1;
        else hi = mid;
    }
    if (lo >= segs) return 0;
    unsigned start = u16at(f, starts + lo * 2);
    if (c < start) return 0;
    unsigned delta = u16at(f, deltas + lo * 2), range = u16at(f, ranges + lo * 2);
    if (!range) return (int)((c + delta) & 0xffff);
    unsigned g = u16at(f, ranges + lo * 2 + range + (c - start) * 2);
    return g ? (int)((g + delta) & 0xffff) : 0;
}

static int advance_of(const Font *f, int g) {
    if (g >= f->nhmtx) g = f->nhmtx - 1;
    return (int)u16at(f, f->hmtx + (size_t)g * 4);
}

/* ---- coverage accumulation ---- */

typedef struct {
    float *acc;
    int w, h;
    double x, y;
} Raster;

static void seg(Raster *r, double x0, double y0, double x1, double y1) {
    double dir = 1.0;
    if (y0 == y1) return;
    if (y0 > y1) {
        double t = x0; x0 = x1; x1 = t;
        t = y0; y0 = y1; y1 = t;
        dir = -1.0;
    }
    if (y1 <= 0 || y0 >= r->h) return;
    double dxdy = (x1 - x0) / (y1 - y0);
    double x = x0;
    if (y0 < 0) { x -= y0 * dxdy; y0 = 0; }
    if (y1 > r->h) y1 = r->h;
    for (int y = (int)y0; y < r->h && y < y1; y++) {
        float *row = r->acc + (size_t)y * (size_t)(r->w + 2);
        double top = y > y0 ? y : y0, bot = y + 1 < y1 ? y + 1 : y1;
        double dy = bot - top, xn = x + dxdy * dy, d = dy * dir;
        double xa = x < xn ? x : xn, xb = x < xn ? xn : x;
        if (xa < 0) xa = 0;
        if (xb < 0) xb = 0;
        if (xa > r->w) xa = r->w;
        if (xb > r->w) xb = r->w;
        double fl = floor(xa);
        int ia = (int)fl, ib = (int)ceil(xb);
        if (ib <= ia + 1) {
            double mid = 0.5 * (xa + xb) - fl;
            row[ia] += (float)(d - d * mid);
            row[ia + 1] += (float)(d * mid);
        } else {
            double s = 1.0 / (xb - xa), fa = xa - fl;
            double a0 = 0.5 * s * (1 - fa) * (1 - fa);
            double fb = xb - ceil(xb) + 1.0, am = 0.5 * s * fb * fb;
            row[ia] += (float)(d * a0);
            if (ib == ia + 2) {
                row[ia + 1] += (float)(d * (1 - a0 - am));
            } else {
                double a1 = s * (1.5 - fa);
                row[ia + 1] += (float)(d * (a1 - a0));
                for (int i = ia + 2; i < ib - 1; i++) row[i] += (float)(d * s);
                double a2 = a1 + (ib - ia - 3) * s;
                row[ib - 1] += (float)(d * (1 - a2 - am));
            }
            row[ib] += (float)(d * am);
        }
        x = xn;
    }
}

static void line_to(Raster *r, double x, double y) {
    seg(r, r->x, r->y, x, y);
    r->x = x;
    r->y = y;
}

static void quad_to(Raster *r, double cx, double cy, double x, double y) {
    double x0 = r->x, y0 = r->y;
    double devx = x0 - 2 * cx + x, devy = y0 - 2 * cy + y;
    double dev = devx * devx + devy * devy;
    int n = 1 + (int)floor(sqrt(sqrt(3.0 * dev)));
    if (n > 32) n = 32;
    for (int i = 1; i <= n; i++) {
        double t = (double)i / n, u = 1 - t;
        line_to(r, u * u * x0 + 2 * u * t * cx + t * t * x, u * u * y0 + 2 * u * t * cy + t * t * y);
    }
}

static void outline(const Font *f, Raster *r, int g, const double m[6], int depth) {
    size_t a, b;
    if (g < 0 || g >= f->nglyphs || depth > 6) return;
    if (f->long_loca) {
        a = u32at(f, f->loca + (size_t)g * 4);
        b = u32at(f, f->loca + (size_t)g * 4 + 4);
    } else {
        a = (size_t)u16at(f, f->loca + (size_t)g * 2) * 2;
        b = (size_t)u16at(f, f->loca + (size_t)g * 2 + 2) * 2;
    }
    if (b <= a) return;
    size_t o = f->glyf + a;
    int nc = i16at(f, o);
    if (nc < 0) {
        size_t p = o + 10;
        for (int k = 0; k < 64; k++) {
            unsigned fl = u16at(f, p);
            int child = (int)u16at(f, p + 2);
            double dx, dy, ca = 1, cb = 0, cc = 0, cd = 1;
            p += 4;
            if (fl & 1) { dx = i16at(f, p); dy = i16at(f, p + 2); p += 4; }
            else {
                if (p + 2 > f->len) return;
                dx = (int8_t)f->data[p]; dy = (int8_t)f->data[p + 1]; p += 2;
            }
            if (!(fl & 2)) dx = dy = 0;
            if (fl & 8) { ca = cd = i16at(f, p) / 16384.0; p += 2; }
            else if (fl & 0x40) { ca = i16at(f, p) / 16384.0; cd = i16at(f, p + 2) / 16384.0; p += 4; }
            else if (fl & 0x80) {
                ca = i16at(f, p) / 16384.0; cb = i16at(f, p + 2) / 16384.0;
                cc = i16at(f, p + 4) / 16384.0; cd = i16at(f, p + 6) / 16384.0; p += 8;
            }
            double n[6] = {
                m[0] * ca + m[2] * cb, m[1] * ca + m[3] * cb,
                m[0] * cc + m[2] * cd, m[1] * cc + m[3] * cd,
                m[0] * dx + m[2] * dy + m[4], m[1] * dx + m[3] * dy + m[5],
            };
            outline(f, r, child, n, depth + 1);
            if (!(fl & 0x20)) break;
        }
        return;
    }
    if (nc == 0) return;
    size_t ends = o + 10;
    int np = (int)u16at(f, ends + (size_t)(nc - 1) * 2) + 1;
    size_t p = ends + (size_t)nc * 2;
    p += 2 + u16at(f, p);
    uint8_t *fl = (uint8_t *)malloc((size_t)np);
    double *xs = (double *)malloc(sizeof(double) * (size_t)np * 2);
    if (!fl || !xs) { free(fl); free(xs); return; }
    double *ys = xs + np;
    int i = 0;
    while (i < np) {
        if (p >= f->len) goto done;
        uint8_t v = f->data[p++];
        fl[i++] = v;
        if (v & 8) {
            if (p >= f->len) goto done;
            int rep = f->data[p++];
            while (rep-- > 0 && i < np) fl[i++] = v;
        }
    }
    for (int axis = 0; axis < 2; axis++) {
        int v = 0, sh = axis ? 4 : 2, same = axis ? 32 : 16;
        double *dst = axis ? ys : xs;
        for (i = 0; i < np; i++) {
            if (fl[i] & sh) {
                if (p >= f->len) goto done;
                int dv = f->data[p++];
                v += (fl[i] & same) ? dv : -dv;
            } else if (!(fl[i] & same)) {
                v += i16at(f, p);
                p += 2;
            }
            dst[i] = v;
        }
    }
    for (i = 0; i < np; i++) {
        double x = xs[i], y = ys[i];
        xs[i] = m[0] * x + m[2] * y + m[4];
        ys[i] = m[1] * x + m[3] * y + m[5];
    }
    int s = 0;
    for (int c = 0; c < nc; c++) {
        int e = (int)u16at(f, ends + (size_t)c * 2);
        if (e < s || e >= np) break;
        int n = e - s + 1;
        double sx, sy;
        int first = 0, count = n;
        if (fl[s] & 1) { sx = xs[s]; sy = ys[s]; first = 1; count = n - 1; }
        else if (fl[e] & 1) { sx = xs[e]; sy = ys[e]; count = n - 1; }
        else { sx = (xs[s] + xs[e]) / 2; sy = (ys[s] + ys[e]) / 2; }
        r->x = sx; r->y = sy;
        int pending = 0;
        double cx = 0, cy = 0;
        for (int k = 0; k < count; k++) {
            int j = s + first + k;
            if (fl[j] & 1) {
                if (pending) quad_to(r, cx, cy, xs[j], ys[j]);
                else line_to(r, xs[j], ys[j]);
                pending = 0;
            } else {
                if (pending) quad_to(r, cx, cy, (cx + xs[j]) / 2, (cy + ys[j]) / 2);
                cx = xs[j]; cy = ys[j]; pending = 1;
            }
        }
        if (pending) quad_to(r, cx, cy, sx, sy);
        else line_to(r, sx, sy);
        s = e + 1;
    }
done:
    free(fl);
    free(xs);
}

static uint32_t next_cp(const uint8_t *s, size_t n, size_t *i) {
    uint32_t c = s[(*i)++];
    int more = c >= 0xf0 ? 3 : c >= 0xe0 ? 2 : c >= 0xc0 ? 1 : 0;
    if (more) c &= 0x3fu >> more;
    while (more-- > 0 && *i < n) c = (c << 6) | (s[(*i)++] & 0x3f);
    return c;
}

static int ignorable(uint32_t c) {
    return c == 0x200b || c == 0x200c || c == 0x200d || (c >= 0xfe00 && c <= 0xfe0f) || c == 0xad;
}

/* Finds a glyph in `slot`, then in any other loaded face. */
static const Font *find(int slot, uint32_t c, int *g) {
    if (slot >= 0 && slot < SLOTS && fonts[slot].data) {
        *g = glyph_of(&fonts[slot], c);
        if (*g) return &fonts[slot];
    }
    for (int i = 0; i < SLOTS; i++) {
        if (i == slot || !fonts[i].data) continue;
        *g = glyph_of(&fonts[i], c);
        if (*g) return &fonts[i];
    }
    return NULL;
}

int md_font_load(int slot, const uint8_t *path, size_t len, int index) {
    char name[4096];
    if (slot < 0 || slot >= SLOTS || len == 0 || len >= sizeof name || index < 0) return 0;
    memcpy(name, path, len);
    name[len] = 0;
    FILE *fp = fopen(name, "rb");
    if (!fp) return 0;
    Font f;
    memset(&f, 0, sizeof f);
    if (fseek(fp, 0, SEEK_END) == 0) {
        long size = ftell(fp);
        if (size > 0 && (unsigned long)size <= MAX_FONT && fseek(fp, 0, SEEK_SET) == 0) {
            f.len = (size_t)size;
            f.data = (uint8_t *)malloc(f.len);
            if (f.data && fread(f.data, 1, f.len, fp) != f.len) { free(f.data); f.data = NULL; }
        }
    }
    fclose(fp);
    if (!f.data) return 0;
    if (!open_font(&f, index)) { free(f.data); return 0; }
    free(fonts[slot].data);
    fonts[slot] = f;
    return 1;
}

int md_font_covers(int slot, const uint8_t *s, size_t n) {
    size_t i = 0;
    int g;
    while (i < n) {
        uint32_t c = next_cp(s, n, &i);
        if (c <= 32 || ignorable(c)) continue;
        if (!find(slot, c, &g)) return 0;
    }
    return 1;
}

/* Width in 1/64 pixel for a size given in 1/64 pixel. */
int md_font_width(int slot, const uint8_t *s, size_t n, int size) {
    size_t i = 0;
    double w = 0;
    int g;
    while (i < n) {
        uint32_t c = next_cp(s, n, &i);
        if (ignorable(c)) continue;
        const Font *f = find(slot, c, &g);
        w += f ? (double)advance_of(f, g) * size / f->upem : size * 0.6;
    }
    return (int)(w + 0.5);
}

/* Draws text with its baseline at (x, y), both in 1/64 pixel, onto opaque RGBA.
 * flags: 1 synthetic bold, 2 synthetic italic. */
int md_font_draw(uint8_t *rgba, size_t len, int w, int h, int slot, const uint8_t *s, size_t n,
                 int x, int y, int size, int rgb, int flags) {
    if (w <= 0 || h <= 0 || size <= 0 || (size_t)w * (size_t)h * 4 > len) return 0;
    double px = size / 64.0, pen = x / 64.0, base = y / 64.0;
    double width = md_font_width(slot, s, n, size) / 64.0;
    int left = (int)floor(pen - px * 0.5), right = (int)ceil(pen + width + px * 0.6);
    int top = (int)floor(base - px * 1.4), bot = (int)ceil(base + px * 0.6);
    if (left < 0) left = 0;
    if (top < 0) top = 0;
    if (right > w) right = w;
    if (bot > h) bot = h;
    if (right <= left || bot <= top) return 1;
    Raster r;
    memset(&r, 0, sizeof r);
    r.w = right - left;
    r.h = bot - top;
    r.acc = (float *)calloc((size_t)(r.w + 2) * (size_t)r.h, sizeof(float));
    if (!r.acc) return 0;
    size_t i = 0;
    int g;
    double skew = (flags & 2) ? 0.2 : 0.0;
    while (i < n) {
        uint32_t c = next_cp(s, n, &i);
        if (ignorable(c)) continue;
        const Font *f = find(slot, c, &g);
        if (!f) { pen += px * 0.6; continue; }
        double k = px / f->upem;
        double m[6] = { k, 0, skew * k, -k, pen - left, base - top };
        outline(f, &r, g, m, 0);
        if (flags & 1) {
            m[4] += px * 0.035;
            outline(f, &r, g, m, 0);
        }
        pen += advance_of(f, g) * k;
    }
    int cr = (rgb >> 16) & 255, cg = (rgb >> 8) & 255, cb = rgb & 255;
    for (int yy = 0; yy < r.h; yy++) {
        float sum = 0;
        float *row = r.acc + (size_t)yy * (size_t)(r.w + 2);
        uint8_t *out = rgba + ((size_t)(top + yy) * (size_t)w + (size_t)left) * 4;
        for (int xx = 0; xx < r.w; xx++, out += 4) {
            sum += row[xx];
            float a = fabsf(sum);
            if (a < 0.004f) continue;
            if (a > 1) a = 1;
            out[0] = (uint8_t)(out[0] + (cr - out[0]) * a + 0.5f);
            out[1] = (uint8_t)(out[1] + (cg - out[1]) * a + 0.5f);
            out[2] = (uint8_t)(out[2] + (cb - out[2]) * a + 0.5f);
            out[3] = 255;
        }
    }
    free(r.acc);
    return 1;
}

/* ---- opening web links ---- */

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shellapi.h>

int md_font_open(const uint8_t *url, size_t len) {
    wchar_t w[4096];
    if (len == 0 || len >= 4000) return 0;
    int n = MultiByteToWideChar(CP_UTF8, 0, (const char *)url, (int)len, w, 4095);
    if (n <= 0) return 0;
    w[n] = 0;
    return (INT_PTR)ShellExecuteW(NULL, L"open", w, NULL, NULL, SW_SHOWNORMAL) > 32;
}
#else
#include <fcntl.h>
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>
extern char **environ;

int md_font_open(const uint8_t *url, size_t len) {
#ifdef __APPLE__
    const char *tool = "/usr/bin/open";
#else
    const char *tool = "xdg-open";
#endif
    char buf[4096];
    char *argv[3];
    pid_t pid;
    int status = 0, rc;
    posix_spawn_file_actions_t fa;
    posix_spawnattr_t attr;
    if (len == 0 || len >= sizeof buf) return 0;
    memcpy(buf, url, len);
    buf[len] = 0;
    argv[0] = (char *)tool;
    argv[1] = buf;
    argv[2] = NULL;
    posix_spawn_file_actions_init(&fa);
    posix_spawn_file_actions_addopen(&fa, 0, "/dev/null", O_RDONLY, 0);
    posix_spawn_file_actions_addopen(&fa, 1, "/dev/null", O_WRONLY, 0);
    posix_spawn_file_actions_addopen(&fa, 2, "/dev/null", O_WRONLY, 0);
    posix_spawnattr_init(&attr);
    posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETPGROUP);
    posix_spawnattr_setpgroup(&attr, 0);
    rc = posix_spawnp(&pid, tool, &fa, &attr, argv, environ);
    posix_spawnattr_destroy(&attr);
    posix_spawn_file_actions_destroy(&fa);
    if (rc != 0) return 0;
    for (int i = 0; i < 60; i++) {
        pid_t done = waitpid(pid, &status, WNOHANG);
        if (done == pid) return (WIFEXITED(status) && WEXITSTATUS(status) == 0) ? 1 : 0;
        if (done < 0) return 1;
        usleep(25000);
    }
    return 1;
}
#endif
