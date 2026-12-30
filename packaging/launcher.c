/* Main executable of Next.app. Hands over to the bundled start script. */
#include <limits.h>
#include <mach-o/dyld.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(void) {
    char exe[PATH_MAX], real[PATH_MAX], script[PATH_MAX];
    uint32_t size = sizeof exe;
    if (_NSGetExecutablePath(exe, &size) != 0 || !realpath(exe, real)) return 1;
    char *slash = strrchr(real, '/');
    if (!slash) return 1;
    *slash = 0;
    if (snprintf(script, sizeof script, "%s/../Resources/next/start", real) >= (int)sizeof script) return 1;
    const char *home = getenv("HOME");
    if (home && chdir(home) != 0) return 1;
    /* Apps opened from Finder get no locale. */
    if (!getenv("LANG") && !getenv("LC_ALL") && !getenv("LC_CTYPE")) setenv("LANG", "en_US.UTF-8", 1);
    setenv("TERMINAL_APP_LAUNCH", "1", 1);
    execl("/bin/zsh", "zsh", script, "--window", (char *)NULL);
    perror("zsh");
    return 1;
}
