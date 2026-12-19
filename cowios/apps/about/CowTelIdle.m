/* CowTelIdle (CowiOS): the screen never auto-locked.
 * CommCenter does not run in CowiOS (calls go through CowCall), so SpringBoard's SBTelephonyManager loses its
 * CTServerConnection, retries every ~1 s (-_serverConnectionDidError: -> delayed -_handleTelephonyDaemonRestart),
 * and every retry runs -updateCalls -> -updateSpringBoard -> -[SBIdleTimerGlobalCoordinator resetIdleTimer]:
 * the Auto-Lock timer was reset once a second forever (and the retry loop cost battery).
 * Fix, SpringBoard only: (1) no idle-timer reset from inside a telephony-daemon restart; (2) such restarts at most
 * once per 30 s (a too-early one is re-scheduled, so SpringBoard still reconnects if CommCenter ever comes up).
 * Off switch: /var/local/cowios/telidle.off (respring). */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <sys/stat.h>
#include <string.h>
#include <time.h>

static IMP ti_restart, ti_reset;
static int ti_inrestart;
static double ti_last;

static double ti_now(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return ts.tv_sec + ts.tv_nsec / 1e9;
}

static void ti_restart_hook(id self, SEL cmd)
{
	double now = ti_now(), wait = 30.0 - (now - ti_last);
	if (ti_last != 0 && wait > 0) {
		[NSObject cancelPreviousPerformRequestsWithTarget:self selector:cmd object:nil];
		[self performSelector:cmd withObject:nil afterDelay:wait];
		return;
	}
	ti_last = now;
	ti_inrestart++;
	((void (*)(id, SEL))ti_restart)(self, cmd);
	ti_inrestart--;
}

static void ti_reset_hook(id self, SEL cmd)
{
	if (ti_inrestart) return;
	((void (*)(id, SEL))ti_reset)(self, cmd);
}

__attribute__((constructor)) static void ti_init(void)
{
	struct stat st;
	if (strcmp(getprogname(), "SpringBoard") != 0 || stat("/var/local/cowios/telidle.off", &st) == 0) return;
	Class tm = objc_getClass("SBTelephonyManager"), co = objc_getClass("SBIdleTimerGlobalCoordinator");
	Method m1 = tm ? class_getInstanceMethod(tm, sel_registerName("_handleTelephonyDaemonRestart")) : NULL;
	Method m2 = co ? class_getInstanceMethod(co, sel_registerName("resetIdleTimer")) : NULL;
	if (!m1 || !m2) return;
	ti_restart = method_setImplementation(m1, (IMP)ti_restart_hook);
	ti_reset = method_setImplementation(m2, (IMP)ti_reset_hook);
}
