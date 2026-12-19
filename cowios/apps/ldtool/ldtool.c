// ldtool get KEY | set KEY VALUE  -- talks to lockdownd like Settings does
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
typedef void *LDC;
int main(int c, char **v) {
	if (c < 3) { fprintf(stderr, "usage: ldtool get KEY | set KEY VALUE\n"); return 2; }
	void *h = dlopen("/usr/lib/liblockdown.dylib", RTLD_NOW);
	if (!h) { fprintf(stderr, "dlopen: %s\n", dlerror()); return 1; }
	LDC (*conn)(void) = dlsym(h, "lockdown_connect");
	int (*setv)(LDC, CFStringRef, CFStringRef, CFTypeRef) = dlsym(h, "lockdown_set_value");
	CFTypeRef (*getv)(LDC, CFStringRef, CFStringRef) = dlsym(h, "lockdown_copy_value");
	void (*disc)(LDC) = dlsym(h, "lockdown_disconnect");
	struct timespec a, b; clock_gettime(CLOCK_MONOTONIC, &a);
	LDC l = conn();
	clock_gettime(CLOCK_MONOTONIC, &b);
	fprintf(stderr, "connect=%p (%.3fs)\n", l, (b.tv_sec-a.tv_sec)+(b.tv_nsec-a.tv_nsec)/1e9);
	if (!l) return 1;
	CFStringRef k = CFStringCreateWithCString(0, v[2], kCFStringEncodingUTF8);
	clock_gettime(CLOCK_MONOTONIC, &a);
	if (!strcmp(v[1], "set") && c > 3) {
		CFStringRef val = CFStringCreateWithCString(0, v[3], kCFStringEncodingUTF8);
		int r = setv(l, NULL, k, val);
		clock_gettime(CLOCK_MONOTONIC, &b);
		fprintf(stderr, "set=%d (%.3fs)\n", r, (b.tv_sec-a.tv_sec)+(b.tv_nsec-a.tv_nsec)/1e9);
	} else {
		CFTypeRef r = getv(l, NULL, k);
		clock_gettime(CLOCK_MONOTONIC, &b);
		char buf[512] = "";
		if (r && CFGetTypeID(r) == CFStringGetTypeID()) CFStringGetCString(r, buf, sizeof buf, kCFStringEncodingUTF8);
		else if (r) { CFStringRef d = CFCopyDescription(r); CFStringGetCString(d, buf, sizeof buf, kCFStringEncodingUTF8); }
		printf("%s\n", r ? buf : "(null)");
		fprintf(stderr, "(%.3fs)\n", (b.tv_sec-a.tv_sec)+(b.tv_nsec-a.tv_nsec)/1e9);
	}
	disc(l);
	return 0;
}
