/*
 * 剪映 Dock 启动包装：替换原主程序名，启动时注入 JYTouchBarInject.dylib。
 * 原二进制改名为 VideoFusion-macOS.bin。
 */
#include <libgen.h>
#include <mach-o/dyld.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(int argc, char *argv[]) {
    char exe[4096];
    uint32_t size = sizeof(exe);
    if (_NSGetExecutablePath(exe, &size) != 0) {
        fprintf(stderr, "[JYTouchBar] cannot resolve executable path\n");
        return 1;
    }

    char dirbuf[4096];
    strncpy(dirbuf, exe, sizeof(dirbuf) - 1);
    dirbuf[sizeof(dirbuf) - 1] = '\0';
    char *dir = dirname(dirbuf);

    char dylib[4096];
    char realbin[4096];
    snprintf(dylib, sizeof(dylib), "%s/JYTouchBarInject.dylib", dir);
    snprintf(realbin, sizeof(realbin), "%s/VideoFusion-macOS.bin", dir);

    if (access(dylib, R_OK) != 0) {
        fprintf(stderr, "[JYTouchBar] missing dylib: %s\n", dylib);
        /* 仍启动剪映，只是没有 Touch Bar 注入 */
    } else {
        const char *prev = getenv("DYLD_INSERT_LIBRARIES");
        if (prev && prev[0]) {
            char combined[8192];
            snprintf(combined, sizeof(combined), "%s:%s", dylib, prev);
            setenv("DYLD_INSERT_LIBRARIES", combined, 1);
        } else {
            setenv("DYLD_INSERT_LIBRARIES", dylib, 1);
        }
    }

    execv(realbin, argv);
    perror("[JYTouchBar] execv VideoFusion-macOS.bin");
    return 127;
}
