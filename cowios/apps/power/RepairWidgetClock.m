#import <Foundation/Foundation.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static const time_t validClock = 1577836800; // 2020-01-01 UTC

static int repairWidgetClock(BOOL apply) {
    if (getuid() == 0 && (setgid(501) != 0 || setuid(501) != 0)) {
        perror("switch to mobile");
        return 1;
    }

    CFStringRef domain = CFSTR("com.apple.dasd.widgetRefreshBudgets");
    CFStringRef key = CFSTR("lastModulation");
    NSDate *last = CFBridgingRelease(CFPreferencesCopyValue(key, domain,
        kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    NSDate *now = [NSDate date];
    if (last == nil) {
        printf("No saved widget budget timestamp.\n");
        return 0;
    }
    if (![last isKindOfClass:[NSDate class]]) {
        fprintf(stderr, "Invalid widget budget timestamp.\n");
        return 1;
    }

    printf("lastModulation: %s\n", last.description.UTF8String);
    if (now.timeIntervalSince1970 < validClock) {
        fprintf(stderr, "Set the system clock first.\n");
        return 1;
    }
    if (!apply || last.timeIntervalSince1970 >= validClock) return 0;

    CFPreferencesSetValue(key, (__bridge CFDateRef)now, domain,
        kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (!CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)) {
        fprintf(stderr, "Could not synchronize widget budget preferences.\n");
        return 1;
    }
    printf("new lastModulation: %s\n", now.description.UTF8String);
    return 0;
}

static int launchScheduler(void) {
    // CowiOS applies its saved RTC offset in a separate launchd job.
    const time_t initial = time(NULL);
    for (unsigned n = 0; n < 450 && time(NULL) < validClock; n++) {
        const struct timespec pause = {.tv_nsec = 200000000};
        nanosleep(&pause, NULL);
    }
    time_t ready = time(NULL);
    printf("dasd clock: %lld -> %lld\n", (long long)initial, (long long)ready);
    if (ready >= validClock) {
        (void)repairWidgetClock(YES);
    } else {
        fprintf(stderr, "Clock sync timed out. Starting dasd.\n");
    }

    const char *scheduler = "/usr/libexec/dasd";
    fflush(stdout);
    execl(scheduler, scheduler, (char *)NULL);
    perror(scheduler);
    return 1;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc == 1) return repairWidgetClock(NO);
        if (argc == 2 && strcmp(argv[1], "--apply") == 0) return repairWidgetClock(YES);
        if (argc == 2 && strcmp(argv[1], "--launch-dasd") == 0) return launchScheduler();
        fprintf(stderr, "usage: repair-widget-clock [--apply | --launch-dasd]\n");
        return 2;
    }
}
