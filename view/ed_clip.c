/* System clipboard access for the editor.
 * macOS uses pbcopy/pbpaste, Linux uses wl-copy/wl-paste, xclip or xsel,
 * and Windows uses the Win32 clipboard API. */
#if !defined(_WIN32) && !defined(_DEFAULT_SOURCE)
#define _DEFAULT_SOURCE
#endif
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define CLIP_LIMIT (32u * 1024u * 1024u)

static uint8_t *held = NULL;
static size_t held_len = 0;

static void hold_reset(void) {
    free(held);
    held = NULL;
    held_len = 0;
}

int ed_clip_take(uint8_t *out, size_t out_len) {
    size_t n = held_len < out_len ? held_len : out_len;
    if (n > 0) memcpy(out, held, n);
    hold_reset();
    return (int)n;
}

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

int ed_clip_ready(void) { return 1; }

static int open_clip(void) {
    for (int i = 0; i < 10; i++) {
        if (OpenClipboard(NULL)) return 1;
        Sleep(10);
    }
    return 0;
}

int ed_clip_write(const uint8_t *data, size_t len) {
    if (len > CLIP_LIMIT) return 0;
    int wn = len ? MultiByteToWideChar(CP_UTF8, 0, (const char *)data, (int)len, NULL, 0) : 0;
    HGLOBAL mem = GlobalAlloc(GMEM_MOVEABLE, ((size_t)wn * 2 + 1) * sizeof(wchar_t));
    if (!mem) return 0;
    wchar_t *dst = (wchar_t *)GlobalLock(mem);
    wchar_t *tmp = (wchar_t *)malloc(((size_t)wn + 1) * sizeof(wchar_t));
    if (!dst || !tmp) {
        if (dst) GlobalUnlock(mem);
        free(tmp);
        GlobalFree(mem);
        return 0;
    }
    if (wn) MultiByteToWideChar(CP_UTF8, 0, (const char *)data, (int)len, tmp, wn);
    size_t o = 0;
    for (int i = 0; i < wn; i++) {
        if (tmp[i] == L'\n') dst[o++] = L'\r';
        dst[o++] = tmp[i];
    }
    dst[o] = 0;
    free(tmp);
    GlobalUnlock(mem);
    if (!open_clip()) { GlobalFree(mem); return 0; }
    EmptyClipboard();
    int ok = SetClipboardData(CF_UNICODETEXT, mem) != NULL;
    if (!ok) GlobalFree(mem);
    CloseClipboard();
    return ok;
}

int ed_clip_read(void) {
    hold_reset();
    if (!IsClipboardFormatAvailable(CF_UNICODETEXT)) return 0;
    if (!open_clip()) return -1;
    HANDLE mem = GetClipboardData(CF_UNICODETEXT);
    const wchar_t *src = mem ? (const wchar_t *)GlobalLock(mem) : NULL;
    if (!src) { CloseClipboard(); return -1; }
    int n = WideCharToMultiByte(CP_UTF8, 0, src, -1, NULL, 0, NULL, NULL);
    int rc = -1;
    if (n > 0 && (size_t)n <= CLIP_LIMIT) {
        held = (uint8_t *)malloc((size_t)n);
        if (held) {
            WideCharToMultiByte(CP_UTF8, 0, src, -1, (char *)held, n, NULL, NULL);
            held_len = (size_t)n - 1;
            rc = (int)held_len;
        }
    }
    GlobalUnlock(mem);
    CloseClipboard();
    return rc;
}

#else
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <sys/wait.h>
#include <unistd.h>

static const char *const *copy_cmd = NULL;
static const char *const *paste_cmd = NULL;

#ifdef __APPLE__
static const char *const mac_copy[] = {"/usr/bin/pbcopy", NULL};
static const char *const mac_paste[] = {"/usr/bin/pbpaste", NULL};

int ed_clip_ready(void) {
    if (access("/usr/bin/pbcopy", X_OK) != 0) return 0;
    copy_cmd = mac_copy;
    paste_cmd = mac_paste;
    return 1;
}
#else
static const char *const wl_copy[] = {"wl-copy", NULL};
static const char *const wl_paste[] = {"wl-paste", "--no-newline", NULL};
static const char *const xc_copy[] = {"xclip", "-selection", "clipboard", "-in", NULL};
static const char *const xc_paste[] = {"xclip", "-selection", "clipboard", "-out", NULL};
static const char *const xs_copy[] = {"xsel", "--clipboard", "--input", NULL};
static const char *const xs_paste[] = {"xsel", "--clipboard", "--output", NULL};

static int set_env(const char *name) {
    const char *v = getenv(name);
    return v && *v;
}

static int on_path(const char *tool) {
    const char *path = getenv("PATH");
    if (!path) return 0;
    while (*path) {
        const char *end = strchr(path, ':');
        size_t n = end ? (size_t)(end - path) : strlen(path);
        char buf[4096];
        if (n > 0 && n + strlen(tool) + 2 < sizeof buf) {
            snprintf(buf, sizeof buf, "%.*s/%s", (int)n, path, tool);
            if (access(buf, X_OK) == 0) return 1;
        }
        if (!end) break;
        path = end + 1;
    }
    return 0;
}

int ed_clip_ready(void) {
    if (set_env("WAYLAND_DISPLAY") && on_path("wl-copy") && on_path("wl-paste")) {
        copy_cmd = wl_copy; paste_cmd = wl_paste; return 1;
    }
    if (set_env("DISPLAY") && on_path("xclip")) {
        copy_cmd = xc_copy; paste_cmd = xc_paste; return 1;
    }
    if (set_env("DISPLAY") && on_path("xsel")) {
        copy_cmd = xs_copy; paste_cmd = xs_paste; return 1;
    }
    return 0;
}
#endif

/* Starts `cmd` with `fd` on stdin (writing) or stdout (reading). Other streams go to
 * /dev/null so a tool that forks into the background never holds the terminal. */
static pid_t spawn(const char *const *cmd, int fd, int other, int writing) {
    pid_t pid = fork();
    if (pid != 0) return pid;
    sigset_t none;
    sigemptyset(&none);
    sigprocmask(SIG_SETMASK, &none, NULL);
    signal(SIGPIPE, SIG_DFL);
    int nul = open("/dev/null", O_RDWR);
    close(other);
    dup2(writing ? fd : nul, 0);
    dup2(writing ? nul : fd, 1);
    dup2(nul, 2);
    if (fd > 2) close(fd);
    if (nul > 2) close(nul);
#ifdef __APPLE__
    setenv("LC_ALL", "en_US.UTF-8", 1);
#endif
    execvp(cmd[0], (char *const *)cmd);
    _exit(127);
}

static int reap(pid_t pid) {
    int status = 0;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) return 0;
    }
    return WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

int ed_clip_write(const uint8_t *data, size_t len) {
    int p[2];
    if (!copy_cmd || len > CLIP_LIMIT || pipe(p) != 0) return 0;
    pid_t pid = spawn(copy_cmd, p[0], p[1], 1);
    close(p[0]);
    if (pid < 0) { close(p[1]); return 0; }
    void (*old)(int) = signal(SIGPIPE, SIG_IGN);
    size_t at = 0;
    while (at < len) {
        ssize_t n = write(p[1], data + at, len - at);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) break;
        at += (size_t)n;
    }
    close(p[1]);
    signal(SIGPIPE, old);
    return reap(pid) && at == len;
}

/* Loads the clipboard into an internal buffer and returns its length, or -1. */
int ed_clip_read(void) {
    int p[2];
    hold_reset();
    if (!paste_cmd || pipe(p) != 0) return -1;
    pid_t pid = spawn(paste_cmd, p[1], p[0], 0);
    close(p[1]);
    if (pid < 0) { close(p[0]); return -1; }
    size_t cap = 4096;
    held = (uint8_t *)malloc(cap);
    int ok = held != NULL;
    while (ok) {
        struct pollfd pf = {p[0], POLLIN, 0};
        int r = poll(&pf, 1, 1500);
        if (r < 0 && errno == EINTR) continue;
        if (r <= 0) { ok = 0; break; }
        if (held_len == cap) {
            if (cap >= CLIP_LIMIT) { ok = 0; break; }
            uint8_t *grown = (uint8_t *)realloc(held, cap * 2);
            if (!grown) { ok = 0; break; }
            held = grown;
            cap *= 2;
        }
        ssize_t n = read(p[0], held + held_len, cap - held_len);
        if (n < 0 && errno == EINTR) continue;
        if (n < 0) { ok = 0; break; }
        if (n == 0) break;
        held_len += (size_t)n;
    }
    close(p[0]);
    if (!ok) kill(pid, SIGKILL);
    int clean = reap(pid);
    if (!ok || !clean) { hold_reset(); return -1; }
    return (int)held_len;
}
#endif
