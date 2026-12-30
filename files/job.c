/* Background preview jobs for `files`. One job runs at a time; starting another
 * stops the previous one and anything it started. */
#if !defined(_WIN32) && !defined(_DEFAULT_SOURCE)
#define _DEFAULT_SOURCE
#endif
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shellapi.h>
#else
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#ifdef __APPLE__
#include <libproc.h>
#else
#include <dirent.h>
#include <stdio.h>
#endif
extern char **environ;
#endif

#define MAX_ARGS 32

/* `args` holds NUL-terminated arguments, the program first. */
static char *copy_args(const uint8_t *args, size_t len) {
    char *buf;
    if (!args || len == 0 || args[len - 1] != 0) return NULL;
    buf = (char *)malloc(len);
    if (buf) memcpy(buf, args, len);
    return buf;
}

#ifdef _WIN32
static HANDLE job_proc = NULL;
static HANDLE job_group = NULL;

static wchar_t *widen(const char *s) {
    int n = MultiByteToWideChar(CP_UTF8, 0, s, -1, NULL, 0);
    wchar_t *w;
    if (n <= 0) return NULL;
    w = (wchar_t *)malloc((size_t)n * sizeof(wchar_t));
    if (w) MultiByteToWideChar(CP_UTF8, 0, s, -1, w, n);
    return w;
}

int files_job_stop(void) {
    if (job_group) { TerminateJobObject(job_group, 1); CloseHandle(job_group); job_group = NULL; }
    if (job_proc) { WaitForSingleObject(job_proc, 2000); CloseHandle(job_proc); job_proc = NULL; }
    return 0;
}

int files_job_start(const uint8_t *args, size_t len) {
    char *buf, *line;
    size_t i, o = 0;
    wchar_t *wline;
    STARTUPINFOW si;
    PROCESS_INFORMATION pi;
    BOOL ok;
    files_job_stop();
    buf = copy_args(args, len);
    if (!buf) return 0;
    line = (char *)malloc(len * 3 + 1);
    if (!line) { free(buf); return 0; }
    for (i = 0; i < len; i += strlen(buf + i) + 1) {
        const char *p = buf + i;
        if (o) line[o++] = ' ';
        line[o++] = '"';
        for (; *p; p++) {
            size_t slashes = 0, k;
            while (*p == '\\') { slashes++; p++; }
            if (*p == 0 || *p == '"') {
                for (k = 0; k < slashes * 2; k++) line[o++] = '\\';
                if (*p == 0) break;
                line[o++] = '\\';
            } else {
                for (k = 0; k < slashes; k++) line[o++] = '\\';
            }
            line[o++] = *p;
        }
        line[o++] = '"';
    }
    line[o] = 0;
    free(buf);
    wline = widen(line);
    free(line);
    if (!wline) return 0;
    memset(&si, 0, sizeof si);
    si.cb = sizeof si;
    si.dwFlags = STARTF_USESTDHANDLES;
    job_group = CreateJobObjectW(NULL, NULL);
    ok = job_group && CreateProcessW(NULL, wline, NULL, NULL, FALSE, CREATE_NO_WINDOW | CREATE_SUSPENDED, NULL, NULL, &si, &pi);
    free(wline);
    if (!ok) { files_job_stop(); return 0; }
    AssignProcessToJobObject(job_group, pi.hProcess);
    ResumeThread(pi.hThread);
    CloseHandle(pi.hThread);
    job_proc = pi.hProcess;
    return 1;
}

int files_job_running(void) {
    if (!job_proc) return 0;
    if (WaitForSingleObject(job_proc, 0) == WAIT_TIMEOUT) return 1;
    files_job_stop();
    return 0;
}

int files_job_open(const uint8_t *path, size_t len) {
    char *buf = (char *)malloc(len + 1);
    wchar_t *w;
    INT_PTR rc;
    if (!buf) return 0;
    memcpy(buf, path, len);
    buf[len] = 0;
    w = widen(buf);
    free(buf);
    if (!w) return 0;
    rc = (INT_PTR)ShellExecuteW(NULL, L"open", w, NULL, NULL, SW_SHOWNORMAL);
    free(w);
    return rc > 32 ? 1 : 0;
}

#else
static pid_t job_pid = 0;

/* Converters with a timeout run in their own group, so walk the tree as well. */
static void kill_children(pid_t parent, int depth) {
    pid_t kids[64];
    int n = 0, i;
    if (depth > 4) return;
#ifdef __APPLE__
    n = proc_listchildpids(parent, kids, (int)sizeof kids);
    if (n > 64) n = 64;
#else
    DIR *d = opendir("/proc");
    struct dirent *e;
    if (!d) return;
    while (n < 64 && (e = readdir(d)) != NULL) {
        char name[300], line[512], *end;
        int pid = atoi(e->d_name), ppid = 0;
        FILE *f;
        if (pid <= 0) continue;
        snprintf(name, sizeof name, "/proc/%s/stat", e->d_name);
        f = fopen(name, "r");
        if (!f) continue;
        if (fgets(line, sizeof line, f) && (end = strrchr(line, ')')) != NULL && sscanf(end + 1, " %*c %d", &ppid) == 1 && ppid == parent)
            kids[n++] = pid;
        fclose(f);
    }
    closedir(d);
#endif
    for (i = 0; i < n; i++) {
        if (kids[i] <= 0) continue;
        kill(kids[i], SIGSTOP);
        kill_children(kids[i], depth + 1);
        kill(-kids[i], SIGKILL);
        kill(kids[i], SIGKILL);
    }
}

int files_job_stop(void) {
    if (job_pid > 0) {
        kill(job_pid, SIGSTOP);
        kill_children(job_pid, 0);
        kill(-job_pid, SIGKILL);
        kill(job_pid, SIGKILL);
        waitpid(job_pid, NULL, 0);
        job_pid = 0;
    }
    return 0;
}

int files_job_start(const uint8_t *args, size_t len) {
    char *buf;
    char *argv[MAX_ARGS + 1];
    size_t i;
    int n = 0, rc;
    pid_t pid;
    posix_spawn_file_actions_t fa;
    posix_spawnattr_t attr;
    files_job_stop();
    buf = copy_args(args, len);
    if (!buf) return 0;
    for (i = 0; i < len && n < MAX_ARGS; i += strlen(buf + i) + 1) argv[n++] = buf + i;
    argv[n] = NULL;
    posix_spawn_file_actions_init(&fa);
    posix_spawn_file_actions_addopen(&fa, 0, "/dev/null", O_RDONLY, 0);
    posix_spawn_file_actions_addopen(&fa, 1, "/dev/null", O_WRONLY, 0);
    posix_spawn_file_actions_addopen(&fa, 2, "/dev/null", O_WRONLY, 0);
    posix_spawnattr_init(&attr);
    posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETPGROUP);
    posix_spawnattr_setpgroup(&attr, 0);
    rc = posix_spawn(&pid, argv[0], &fa, &attr, argv, environ);
    posix_spawnattr_destroy(&attr);
    posix_spawn_file_actions_destroy(&fa);
    free(buf);
    if (rc != 0) return 0;
    job_pid = pid;
    return 1;
}

int files_job_running(void) {
    pid_t rc;
    if (job_pid <= 0) return 0;
    rc = waitpid(job_pid, NULL, WNOHANG);
    if (rc == 0) return 1;
    job_pid = 0;
    return 0;
}

/* Hands `path` to the desktop's default app without waiting for that app. */
int files_job_open(const uint8_t *path, size_t len) {
#ifdef __APPLE__
    const char *tool = "/usr/bin/open";
#else
    const char *tool = "xdg-open";
#endif
    char *buf = (char *)malloc(len + 1);
    char *argv[3];
    pid_t pid;
    int status = 0, rc;
    posix_spawn_file_actions_t fa;
    posix_spawnattr_t attr;
    if (!buf) return 0;
    memcpy(buf, path, len);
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
    free(buf);
    if (rc != 0) return 0;
    /* Report quick failures; a launcher that stays with its app is left running. */
    for (int i = 0; i < 60; i++) {
        pid_t done = waitpid(pid, &status, WNOHANG);
        if (done == pid) return (WIFEXITED(status) && WEXITSTATUS(status) == 0) ? 1 : 0;
        if (done < 0) return 1;
        usleep(25000);
    }
    return 1;
}
#endif
