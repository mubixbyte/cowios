/*
 * CowStatusBar: moves the status bar's clock right, clear of the Pixel 5's front camera hole, keeping
 * the iPhone X layout. Loaded into SpringBoard and apps (sweetui=1, xnu 0912: /var/local/lib/SweetHaptics.dylib).
 * Logs to stderr (SpringBoard's reaches the klog with sweetnull): "COWSB: ...".
 * /var/local/cow-statusbar: points added to leadingCenteringOffset (default -30; 0 = off).
 */
#include <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static double (*orig_leading)(id, SEL);
static double delta = -30.0;

static double
cow_leading(id self, SEL cmd)
{
	double o = orig_leading(self, cmd);
	static int logged;
	if (!logged++) {
		fprintf(stderr, "COWSB: leadingCenteringOffset %s: %.1f -> %.1f\n", class_getName(object_getClass(self)), o, o + delta);
	}
	return o + delta;
}

__attribute__((constructor)) static void
cow_statusbar_init(void)
{
	FILE *f = fopen("/var/local/cow-statusbar", "r");
	if (f) {
		double v;
		if (fscanf(f, "%lf", &v) == 1 && v > -120 && v < 120) {
			delta = v;
		}
		fclose(f);
	}
	const char *prog = getprogname();
	Class c = objc_getClass("_UIStatusBarVisualProvider_Split1125");
	Method m = c ? class_getClassMethod(c, sel_registerName("leadingCenteringOffset")) : NULL;
	fprintf(stderr, "COWSB: loaded in %s, delta %.1f, class %s, method %s\n", prog, delta, c ? "yes" : "NO", m ? "yes" : "NO");
	if (delta != 0 && m) {
		orig_leading = (double (*)(id, SEL))method_setImplementation(m, (IMP)cow_leading);
	}
}
