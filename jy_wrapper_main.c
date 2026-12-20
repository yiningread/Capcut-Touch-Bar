/*
 * ~/Applications/剪映专业版.app 入口：
 * 用 exec + DYLD_INSERT_LIBRARIES 启动正版剪映（比 open --env 稳）
 */
#include <libgen.h>
#include <mach-o/dyld.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static void sh(const char *cmd) {
    pid_t pid;
    char *argv[] = {"/bin/zsh", "-lc", (char *)cmd, NULL};
    if (posix_spawn(&pid, "/bin/zsh", NULL, NULL, argv, environ) == 0) {
        int st = 0;
        waitpid(pid, &st, 0);
    }
}

int main(int argc, char **argv) {
    (void)argc;
    (void)argv;

    char exe[4096];
    uint32_t sz = sizeof(exe);
    if (_NSGetExecutablePath(exe, &sz) != 0) return 1;

    char dirbuf[4096];
    strncpy(dirbuf, exe, sizeof(dirbuf) - 1);
    dirbuf[sizeof(dirbuf) - 1] = '\0';
    char *dir = dirname(dirbuf);

    char dylib[4096];
    snprintf(dylib, sizeof(dylib), "%s/JYTouchBarInject.dylib", dir);

    /* 退出旧实例后直接 exec 启动，保留 DYLD */
    sh("pkill -f 'VideoFusion-macOS.app/Contents/MacOS/VideoFusion-macOS' 2>/dev/null || true");
    usleep(500000);

    /* 剪映沙盒改不了 Touch Bar 展示模式；启动前在外置为带 Control Strip，首页才是系统默认 */
    sh("defaults write com.apple.touchbar.agent PresentationModeGlobal -string appWithControlStrip; killall ControlStrip 2>/dev/null || true");

    setenv("DYLD_INSERT_LIBRARIES", dylib, 1);
    char *args[] = {
        "/Applications/VideoFusion-macOS.app/Contents/MacOS/VideoFusion-macOS",
        NULL
    };
    execv(args[0], args);
    perror("execv VideoFusion-macOS");
    return 127;
}
