/* IdleTrace (CowiOS, diagnostic): in SpringBoard, when /var/local/cowios/idletrace exists, log who resets the idle
 * timer (return addresses + shared cache slide) to /var/tmp/idletrace.log, first 12 calls. */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <execinfo.h>
#include <mach-o/dyld.h>
#include <sys/stat.h>
#include <stdio.h>
#include <string.h>

static int it_n;
static IMP it_o0, it_o1, it_o2;

static void it_log(const char *what, id reason)
{
	if (it_n >= 12) return;
	it_n++;
	FILE *f = fopen("/var/tmp/idletrace.log", "a");
	if (!f) return;
	void *bt[24];
	int n = backtrace(bt, 24);
	extern intptr_t _dyld_get_image_slide(const struct mach_header *);
	fprintf(f, "%s reason=%s\n", what, reason ? [[reason description] UTF8String] : "-");
	for (int i = 1; i < n; i++) fprintf(f, " %p", bt[i]);
	fputc('\n', f);
	fclose(f);
}
static void it_r0(id s, SEL c) { it_log("resetIdleTimer", nil); ((void (*)(id, SEL))it_o0)(s, c); }
static void it_r1(id s, SEL c, id r) { it_log("resetIdleTimerForReason", r); ((void (*)(id, SEL, id))it_o1)(s, c, r); }
static void it_r2(id s, SEL c, id src, id r) { it_log("resetIfNonConsecutive", r); ((void (*)(id, SEL, id, id))it_o2)(s, c, src, r); }

__attribute__((constructor)) static void it_init(void)
{
	struct stat st;
	if (stat("/var/local/cowios/idletrace", &st) != 0) return;
	if (strcmp(getprogname(), "SpringBoard") != 0) return;
	Class k = objc_getClass("SBIdleTimerGlobalCoordinator");
	if (!k) return;
	Method m;
	if ((m = class_getInstanceMethod(k, sel_registerName("resetIdleTimer")))) it_o0 = method_setImplementation(m, (IMP)it_r0);
	if ((m = class_getInstanceMethod(k, sel_registerName("resetIdleTimerForReason:")))) it_o1 = method_setImplementation(m, (IMP)it_r1);
	if ((m = class_getInstanceMethod(k, sel_registerName("resetIdleTimerIfNonConsecutiveSource:forReason:")))) it_o2 = method_setImplementation(m, (IMP)it_r2);
	FILE *f = fopen("/var/tmp/idletrace.log", "a");
	if (f) { fprintf(f, "hooked %d%d%d\n", !!it_o0, !!it_o1, !!it_o2); fclose(f); }
}
