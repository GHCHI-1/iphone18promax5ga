/*
 * iphone18promax5ga (Operator 5GA Helper / 运营商5GA助手)
 * Copyright (C) 2026 biglod <biglod@163.com>
 * Official Repository: https://github.com/biglod/iphone18promax5ga
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * This file is part of Operator 5GA Helper, distributed under the GNU General
 * Public License v3.0 or later (see LICENSE and NOTICE.txt in the repository).
 * Third-party components in Vendor/WQAccess remain under their respective authors'
 * copyrights (see NOTICE.txt).
 *
 * Redistribution or modification (including commercial/bundled distribution)
 * must preserve all copyright/license notices and provide Corresponding Source
 * per GPL-3.0 Sections 4-6. Misrepresenting origin or removing legal notices
 * terminates the license per Section 8 and may violate applicable law.
 */

#import "CBNTrace.h"
#import <UIKit/UIKit.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <signal.h>
#include <sys/stat.h>
#include <pthread.h>
#include <time.h>

static const unsigned long long kCBNBootTraceMaxBytes = 256ULL * 1024ULL;
static const unsigned long long kCBNBootTraceKeepBytes = 128ULL * 1024ULL;
static pthread_mutex_t g_traceLogMutex = PTHREAD_MUTEX_INITIALIZER;

static void cbn_write_cstr(int fd, const char *s);

static void cbn_trim_file_if_needed(const char *path, unsigned long long maxBytes, unsigned long long keepBytes) {
    if (!path || !path[0]) return;
    struct stat st;
    if (stat(path, &st) != 0 || (unsigned long long)st.st_size <= maxBytes) return;
    int rfd = open(path, O_RDONLY);
    if (rfd < 0) return;
    off_t offset = (off_t)((unsigned long long)st.st_size - keepBytes);
    if (lseek(rfd, offset, SEEK_SET) < 0) { close(rfd); return; }
    char *buf = (char *)malloc((size_t)keepBytes + 1);
    if (!buf) { close(rfd); return; }
    ssize_t got = read(rfd, buf, (size_t)keepBytes);
    close(rfd);
    if (got <= 0) { free(buf); return; }
    buf[got] = '\0';
    // 对齐到下一个换行符，避免半行/半 UTF-8 字符
    ssize_t start = 0;
    while (start < got && start < 256 && buf[start] != '\n') start++;
    if (start < got && buf[start] == '\n') start++;
    else start = 0;
    ssize_t utfLim = start + 4;
    while (start < got && start < utfLim && (((unsigned char)buf[start]) & 0xC0) == 0x80) start++;
    int wfd = open(path, O_WRONLY | O_TRUNC | O_CREAT, 0644);
    if (wfd >= 0) {
        cbn_write_cstr(wfd, "--- (boot_trace 超上限，已保留末尾) ---\n");
        ssize_t rem = got - start;
        const char *p = buf + start;
        while (rem > 0) {
            ssize_t w = write(wfd, p, (size_t)rem);
            if (w <= 0) break;
            p += w; rem -= w;
        }
        close(wfd);
    }
    free(buf);
}

static char g_bootPath[1024];
static char g_prevBootPath[1024];
static char g_sigPath[1024];
static char g_excPath[1024];
static volatile char g_lastStep[512] = "init";
static stack_t g_sigStack;

static void cbn_write_cstr(int fd, const char *s) {
    if (fd < 0 || !s) return;
    size_t len = strlen(s);
    while (len > 0) {
        ssize_t w = write(fd, s, len);
        if (w < 0) break;
        s += w; len -= (size_t)w;
    }
}

static void cbn_set_step(const char *s) {
    if (!s) return;
    size_t i = 0;
    while (s[i] && i < sizeof(g_lastStep) - 1) { g_lastStep[i] = s[i]; i++; }
    g_lastStep[i] = '\0';
}

void CBNTraceLog(NSString *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:args];
    va_end(args);
    const char *cstr = [msg UTF8String] ?: "";
    cbn_set_step(cstr);
    NSLog(@"[CBNTrace] %@", msg);

    pthread_mutex_lock(&g_traceLogMutex);
    cbn_trim_file_if_needed(g_bootPath, kCBNBootTraceMaxBytes, kCBNBootTraceKeepBytes);
    int fd = open(g_bootPath, O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd >= 0) {
        char tbuf[64];
        time_t now = time(NULL);
        struct tm tmv;
        localtime_r(&now, &tmv);
        int n = snprintf(tbuf, sizeof(tbuf), "[%02d:%02d:%02d] ", tmv.tm_hour, tmv.tm_min, tmv.tm_sec);
        if (n > 0) cbn_write_cstr(fd, tbuf);
        cbn_write_cstr(fd, cstr);
        cbn_write_cstr(fd, "\n");
        close(fd);
    }
    pthread_mutex_unlock(&g_traceLogMutex);
}

static void cbn_signal_handler(int sig, siginfo_t *info, void *ctx) {
    char buf[900];
    int n = snprintf(buf, sizeof(buf), "\n[CRASH SIGNAL] signal=%d addr=%p\nlast_step=%s\n", sig, info ? info->si_addr : NULL, (const char *)g_lastStep);
    int fd = open(g_sigPath, O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd >= 0) {
        if (n > 0) { ssize_t r = write(fd, buf, (size_t)n); (void)r; }
        close(fd);
    }
    int bfd = open(g_bootPath, O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (bfd >= 0) {
        cbn_write_cstr(bfd, "\n");
        if (n > 0) { ssize_t r = write(bfd, buf, (size_t)n); (void)r; }
        close(bfd);
    }
    // 恢复默认处理后重新触发，保证系统照常生成标准 .ips 崩溃报告
    signal(sig, SIG_DFL);
    raise(sig);
}

static void cbn_uncaught_exception_handler(NSException *exception) {
    @try {
        NSString *txt = [NSString stringWithFormat:@"[UNCAUGHT EXCEPTION]\nname=%@\nreason=%@\ndate=%@\ncallStack:\n%@\n",
                         exception.name ?: @"?", exception.reason ?: @"?", [NSDate date],
                         [exception.callStackSymbols componentsJoinedByString:@"\n"]];
        [txt writeToFile:@(g_excPath) atomically:YES encoding:NSUTF8StringEncoding error:nil];
        CBNTraceLog(@"%@", txt);
    } @catch (__unused NSException *e) {}
}

void CBNTraceInit(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        const char *home = getenv("HOME");
        if (!home || !home[0]) home = "/tmp";
        snprintf(g_bootPath, sizeof(g_bootPath), "%s/Documents/boot_trace.log", home);
        snprintf(g_prevBootPath, sizeof(g_prevBootPath), "%s/Documents/boot_trace_prev.log", home);
        snprintf(g_sigPath, sizeof(g_sigPath), "%s/Documents/crash_signal.log", home);
        snprintf(g_excPath, sizeof(g_excPath), "%s/Documents/exception_last.txt", home);

        // 上一次启动如果异常退出，保留它的日志供查看，不覆盖证据
        rename(g_bootPath, g_prevBootPath);

        g_sigStack.ss_sp = malloc(65536);
        g_sigStack.ss_size = 65536;
        g_sigStack.ss_flags = 0;
        if (g_sigStack.ss_sp) sigaltstack(&g_sigStack, NULL);

        struct sigaction sa;
        memset(&sa, 0, sizeof(sa));
        sa.sa_sigaction = cbn_signal_handler;
        sa.sa_flags = SA_SIGINFO | SA_ONSTACK;
        sigemptyset(&sa.sa_mask);
        int sigs[] = {SIGSEGV, SIGABRT, SIGBUS, SIGILL, SIGFPE, SIGTRAP};
        for (int i = 0; i < 6; i++) sigaction(sigs[i], &sa, NULL);

        NSSetUncaughtExceptionHandler(&cbn_uncaught_exception_handler);
        CBNTraceLog(@"=== CBN5GTool v%@ (build %@) process boot (trace init ok) ===", [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?", [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"?");
    });
}

static NSString *cbn_read_tail_utf8(NSString *path, unsigned long long maxBytes) {
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
    unsigned long long fsz = attrs ? attrs.fileSize : 0;
    if (fsz == 0) return nil;
    if (fsz <= maxBytes) return [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    NSFileHandle *fh = [NSFileHandle fileHandleForReadingAtPath:path];
    if (!fh) return nil;
    [fh seekToFileOffset:(fsz - maxBytes)];
    NSData *tail = [fh readDataToEndOfFile];
    [fh closeFile];
    if (!tail.length) return nil;
    NSUInteger start = 0;
    const uint8_t *bytes = tail.bytes;
    while (start < tail.length && start < 256 && bytes[start] != '\n') start++;
    if (start < tail.length && bytes[start] == '\n') start++;
    else start = 0;
    NSUInteger utfLim = start + 4;
    while (start < tail.length && start < utfLim && (bytes[start] & 0xC0) == 0x80) start++;
    NSData *clean = (start > 0) ? [tail subdataWithRange:NSMakeRange(start, tail.length - start)] : tail;
    NSString *s = [[NSString alloc] initWithData:clean encoding:NSUTF8StringEncoding];
    if (!s) s = [[NSString alloc] initWithData:clean encoding:NSISOLatin1StringEncoding];
    return s ? [NSString stringWithFormat:@"…（仅附末尾 %llu KB）…\n%@", maxBytes / 1024ULL, s] : nil;
}

NSString *CBNExportDiagnostics(void) {
    NSString *doc = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject ?: NSTemporaryDirectory();
    NSMutableString *all = [NSMutableString string];
    NSString *ver = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?";
    NSString *bld = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"?";
    [all appendFormat:@"运营商5GA助手 完整诊断包\n时间：%@\n系统：iOS %@\nApp版本：%@ (build %@)\n\n",
        [NSDate date], UIDevice.currentDevice.systemVersion, ver, bld];
    NSArray<NSDictionary *> *sections = @[
        @{@"name": @"diag_summary_latest.txt", @"cap": @(64 * 1024)},
        @{@"name": @"last_op_summary.txt", @"cap": @(16 * 1024)},
        @{@"name": @"deep_diag_latest.txt", @"cap": @(128 * 1024)},
        @{@"name": @"engine_log.txt", @"cap": @(64 * 1024)},
        @{@"name": @"exception_last.txt", @"cap": @(64 * 1024)},
        @{@"name": @"crash_signal.log", @"cap": @(32 * 1024)},
        @{@"name": @"boot_trace.log", @"cap": @(32 * 1024)},
        @{@"name": @"boot_trace_prev.log", @"cap": @(32 * 1024)}
    ];
    for (NSDictionary *sec in sections) {
        NSString *n = sec[@"name"];
        unsigned long long cap = [sec[@"cap"] unsignedLongLongValue];
        NSString *p = [doc stringByAppendingPathComponent:n];
        NSString *s = cbn_read_tail_utf8(p, cap);
        if (!s.length) continue;
        [all appendFormat:@"===== %@ =====\n%@\n\n", n, s];
    }
    NSString *out = [doc stringByAppendingPathComponent:@"诊断日志汇总.txt"];
    [all writeToFile:out atomically:YES encoding:NSUTF8StringEncoding error:nil];
    return out;
}
