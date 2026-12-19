/*
 * cowtime (CowiOS): keeps the clock right across reboots without internet.
 *
 * The Pixel 5 PM8150 RTC keeps counting while the phone is off but cannot be written (Qualcomm), so like
 * Android we keep an offset: true time = RTC + offset. The kernel publishes the RTC as kern.sweet_rtc.
 *  - at boot: clock = RTC + saved offset (/var/local/cowios/rtcoff);
 *  - whenever the clock is set (iOS timed over NTP, manual set: notify com.apple.system.clock_set) and
 *    once an hour: save offset = now - RTC if it changed by more than 2 s.
 * launchd job org.cowios.time (root, RunAtLoad, KeepAlive). Log: /var/local/cowios/cowtime.log.
 */
#include <dispatch/dispatch.h>
#include <notify.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

#define OFF_FILE "/var/local/cowios/rtcoff"
#define LOG_FILE "/var/local/cowios/cowtime.log"
#define SANE_MIN 1767225600LL   /* 2026-01-01: never save an offset from a clock that was never set */

static void
logf_(const char *fmt, long long a, long long b)
{
	FILE *f = fopen(LOG_FILE, "a");
	if (!f) {
		return;
	}
	char ts[32];
	time_t now = time(NULL);
	strftime(ts, sizeof(ts), "%Y-%m-%d %H:%M:%S", gmtime(&now));
	fprintf(f, "%s UTC ", ts);
	fprintf(f, fmt, a, b);
	fputc('\n', f);
	fclose(f);
}

static int
rtc_read(long long *v)
{
	unsigned int r = 0;
	size_t n = sizeof(r);
	if (sysctlbyname("kern.sweet_rtc", &r, &n, NULL, 0) != 0) {
		return -1;
	}
	*v = r;
	return 0;
}

static int
off_load(long long *off)
{
	FILE *f = fopen(OFF_FILE, "r");
	if (!f) {
		return -1;
	}
	int ok = fscanf(f, "%lld", off) == 1;
	fclose(f);
	return ok ? 0 : -1;
}

static void
off_save(void)
{
	long long rtc, old;
	struct timeval tv;
	if (rtc_read(&rtc) != 0 || gettimeofday(&tv, NULL) != 0 || tv.tv_sec < SANE_MIN) {
		return;
	}
	long long off = (long long)tv.tv_sec - rtc;
	if (off_load(&old) == 0 && llabs(old - off) <= 2) {
		return;
	}
	FILE *f = fopen(OFF_FILE ".new", "w");
	if (!f) {
		return;
	}
	fprintf(f, "%lld\n", off);
	fflush(f);
	fsync(fileno(f));
	fclose(f);
	if (rename(OFF_FILE ".new", OFF_FILE) == 0) {
		logf_("saved offset %lld (RTC %lld)", off, rtc);
	}
}

static void
clock_restore(void)
{
	long long rtc, off;
	struct timeval tv;
	if (rtc_read(&rtc) != 0) {
		logf_("no kern.sweet_rtc (old kernel?) %lld %lld", 0, 0);
		return;
	}
	if (off_load(&off) != 0 || gettimeofday(&tv, NULL) != 0) {
		return;
	}
	long long want = rtc + off;
	logf_("boot: clock was off by %lld s (RTC %lld)", (long long)tv.tv_sec - want, rtc);
	if (llabs(want - (long long)tv.tv_sec) > 2) {
		struct timeval n = { .tv_sec = (time_t)want, .tv_usec = 0 };
		if (settimeofday(&n, NULL) == 0) {
			logf_("clock set from RTC: moved by %lld s (RTC %lld)", want - (long long)tv.tv_sec, rtc);
		} else {
			logf_("settimeofday failed %lld %lld", want, 0);
		}
	}
}

int
main(int argc, char **argv)
{
	if (argc > 1 && strcmp(argv[1], "show") == 0) {
		long long rtc = -1, off = 0;
		rtc_read(&rtc);
		int have = off_load(&off) == 0;
		printf("rtc %lld, saved offset %s%lld, now %ld\n", rtc, have ? "" : "(none) ", off, (long)time(NULL));
		return 0;
	}
	clock_restore();
	int tok;
	notify_register_dispatch("com.apple.system.clock_set", &tok, dispatch_get_main_queue(), ^(int t) {
		(void)t;
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ off_save(); });
	});
	dispatch_source_t h = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
	dispatch_source_set_timer(h, dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC), 3600 * NSEC_PER_SEC, 60 * NSEC_PER_SEC);
	dispatch_source_set_event_handler(h, ^{ off_save(); });
	dispatch_resume(h);
	dispatch_main();
}
