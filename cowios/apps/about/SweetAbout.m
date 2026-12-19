/*
 * SweetAbout (CowiOS): Settings > General > About shows the Pixel 5 it really runs on, and
 * About > iOS Version gets a CowiOS block (port version, build, patch, latest update, changes, update status).
 * Rides along in SweetFPS.dylib (xnu 0999 inserts it into every UI process); active only in Preferences.
 * Data: /var/local/cowios/release.plist, written per build by cow_release.py (git + the built kernel's LC_UUID).
 * Update status compares that UUID with the running kernel's kern.uuid. No identifier the system depends on
 * (ProductType iPhone10,3, MobileGestalt, ADT) is changed: only the strings Settings displays.
 * Off: /var/local/cowios/about.off. Log: "COWABOUT: ..." on stderr.
 */
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <objc/runtime.h>
#include <mach-o/dyld.h>
#include <sys/sysctl.h>
#include <string.h>
#include <stdlib.h>
#include <unistd.h>
#include <dispatch/dispatch.h>

#define REL_PLIST "/var/local/cowios/release.plist"
#define ABOUT_OFF "/var/local/cowios/about.off"

@interface PSSpecifier : NSObject
+ (id)preferenceSpecifierNamed:(NSString *)name target:(id)target set:(SEL)set get:(SEL)get detail:(Class)detail
    cell:(long long)cell edit:(Class)edit;
+ (id)groupSpecifierWithName:(NSString *)name;
- (void)setProperty:(id)v forKey:(NSString *)k;
- (id)propertyForKey:(NSString *)k;
- (NSString *)identifier;
- (void)setIdentifier:(NSString *)i;
@end

static NSDictionary *rel;
static int hooked_about, hooked_version;

static BOOL
ru(void)
{
	NSString *l = [[NSLocale preferredLanguages] firstObject];
	return [l hasPrefix:@"ru"];
}
#define T(r, e) (ru() ? (r) : (e))

static NSString *
dev(NSString *k)
{
	id v = rel[@"Device"][k];
	return [v isKindOfClass:[NSString class]] ? v : nil;
}

static NSString *
kern_uuid(void)
{
	char b[64] = "";
	size_t n = sizeof(b);
	if (sysctlbyname("kern.uuid", b, &n, NULL, 0) != 0) {
		return nil;
	}
	return [[NSString stringWithUTF8String:b] uppercaseString];
}

/* ---- About ---- */

static id (*o_model_name)(id, SEL);
static id h_model_name(id s, SEL c) { NSString *v = dev(@"ModelName"); return v ?: o_model_name(s, c); }
static id (*o_model_region)(id, SEL);
static id h_model_region(id s, SEL c) { NSString *v = dev(@"ModelNumber"); return v ?: o_model_region(s, c); }
static id (*o_model_reg)(id, SEL);
static id h_model_reg(id s, SEL c) { NSString *v = dev(@"ModelNumber"); return v ?: o_model_reg(s, c); }

static id (*o_value)(id, SEL, id);
static id
h_value(id self, SEL cmd, id spec)
{
	id v = o_value(self, cmd, spec);
	NSString *ident = [spec respondsToSelector:@selector(identifier)] ? [spec identifier] : nil;
	static int logged;
	if (logged++ < 40) {
		fprintf(stderr, "COWABOUT: about %s = %s\n", ident.UTF8String ?: "-", [[v description] UTF8String] ?: "-");
	}
	if ([ident rangeOfString:@"Serial" options:NSCaseInsensitiveSearch].location != NSNotFound && dev(@"SerialNumber")) {
		return dev(@"SerialNumber");
	}
	if ([ident rangeOfString:@"ModelNumber" options:NSCaseInsensitiveSearch].location != NSNotFound && dev(@"ModelNumber")) {
		return dev(@"ModelNumber");
	}
	return v;
}

/* ---- About > iOS Version ---- */

@interface CowAboutValue : NSObject
- (id)cowValue:(PSSpecifier *)s;
@end
@implementation CowAboutValue
- (id)cowValue:(PSSpecifier *)s { return [s propertyForKey:@"cowValue"]; }
@end
static CowAboutValue *cowTarget;

static PSSpecifier *
row(NSString *title, NSString *value, NSString *ident)
{
	Class S = objc_getClass("PSSpecifier");
	PSSpecifier *p = [S preferenceSpecifierNamed:title target:cowTarget set:NULL get:@selector(cowValue:) detail:Nil
	    cell:4 /* PSTitleValueCell */ edit:Nil];
	[p setProperty:value ?: @"—" forKey:@"cowValue"];
	[p setProperty:@YES forKey:@"isCopyable"];
	[p setIdentifier:ident];
	return p;
}

/* Moof! easter-egg high score, written by the Moof app (org.cowios.moof, key "best", mobile user prefs). */
static long
moof_best(void)
{
	CFPreferencesAppSynchronize(CFSTR("org.cowios.moof"));
	CFPropertyListRef v = CFPreferencesCopyAppValue(CFSTR("best"), CFSTR("org.cowios.moof"));
	long n = 0;
	if (v && CFGetTypeID(v) == CFNumberGetTypeID()) {
		CFNumberGetValue((CFNumberRef)v, kCFNumberLongType, &n);
	} else {
		n = [[NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/org.cowios.moof.plist"][@"best"] longValue];
	}
	if (v) {
		CFRelease(v);
	}
	return n;
}

/* "Record" in every iOS 16 interface language (longest matching prefix of the first preferred language). */
static NSString *
record_title(void)
{
	static NSDictionary<NSString *, NSString *> *t;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		t = @{
		@"ar": @"الرقم القياسي", @"ca": @"Rècord", @"cs": @"Rekord", @"da": @"Rekord", @"de": @"Rekord",
		@"el": @"Ρεκόρ", @"en": @"High Score", @"es": @"Récord", @"fi": @"Ennätys", @"fr": @"Record",
		@"he": @"שיא", @"hi": @"रिकॉर्ड", @"hr": @"Rekord", @"hu": @"Rekord", @"id": @"Rekor",
		@"it": @"Record", @"ja": @"ハイスコア", @"ko": @"최고 기록", @"ms": @"Rekod", @"nb": @"Rekord",
		@"no": @"Rekord", @"nl": @"Record", @"pl": @"Rekord", @"pt": @"Recorde", @"ro": @"Record",
		@"ru": @"Рекорд", @"sk": @"Rekord", @"sv": @"Rekord", @"th": @"สถิติสูงสุด", @"tr": @"Rekor",
		@"uk": @"Рекорд", @"vi": @"Kỷ lục", @"zh-Hans": @"最高纪录", @"zh-Hant": @"最高紀錄", @"zh-HK": @"最高紀錄",
		@"zh": @"最高纪录", @"ka": @"რეკორდი", @"kk": @"Рекорд", @"be": @"Рэкорд", @"bg": @"Рекорд",
		@"sr": @"Рекорд", @"sl": @"Rekord", @"et": @"Rekord", @"lv": @"Rekords", @"lt": @"Rekordas",
		@"fa": @"رکورد", @"ur": @"ریکارڈ", @"bn": @"রেকর্ড", @"ta": @"சாதனை", @"az": @"Rekord",
		@"hy": @"Ռեկորդ", @"uz": @"Rekord", @"is": @"Met", @"ga": @"Curiarracht", @"cy": @"Record",
		};
	});
	NSString *l = [[NSLocale preferredLanguages] firstObject] ?: @"en";
	for (NSString *k in @[[l componentsSeparatedByString:@"-"].count > 1 ?
	         [[[l componentsSeparatedByString:@"-"] subarrayWithRange:NSMakeRange(0, 2)] componentsJoinedByString:@"-"] : l,
	         [[l componentsSeparatedByString:@"-"] firstObject]]) {
		if (t[k]) {
			return t[k];
		}
	}
	return t[@"en"];
}

static NSArray *
cow_specifiers(void)
{
	Class S = objc_getClass("PSSpecifier");
	NSMutableArray *a = [NSMutableArray array];
	PSSpecifier *g = [S groupSpecifierWithName:@"CowiOS"];
	[g setIdentifier:@"COWIOS_PORT_GROUP"];
	[a addObject:g];
	[a addObject:row(T(@"Версия порта", @"Port Version"),
	    [NSString stringWithFormat:@"%@ %@", rel[@"PortName"] ?: @"CowiOS", rel[@"PortVersion"] ?: @"—"], @"COWIOS_PORT")];
	[a addObject:row(record_title(), [NSString stringWithFormat:@"%ld", moof_best()], @"COWIOS_MOOF_BEST")];
	[a addObject:row(T(@"Номер сборки", @"Build Number"), rel[@"BuildNumber"], @"COWIOS_BUILD")];
	[a addObject:row(T(@"Версия патча", @"Patch Version"), rel[@"PatchVersion"], @"COWIOS_PATCH")];

	PSSpecifier *u = [S groupSpecifierWithName:T(@"Обновление", @"Update")];
	[u setIdentifier:@"COWIOS_UPDATE_GROUP"];
	NSArray *ch = [rel[@"Changes"] isKindOfClass:[NSArray class]] ? rel[@"Changes"] : @[];
	if (ch.count) {
		NSMutableString *f = [NSMutableString stringWithString:T(@"Изменения:\n", @"Changes:\n")];
		for (NSString *c in ch) {
			[f appendFormat:@"• %@\n", c];
		}
		[u setProperty:[f stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]] forKey:@"footerText"];
	}
	[a addObject:u];
	NSString *date = @"—";
	NSDate *d = [[NSISO8601DateFormatter new] dateFromString:rel[@"BuildDate"] ?: @""];
	if (d) {
		date = [NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterLongStyle timeStyle:NSDateFormatterShortStyle];
	}
	[a addObject:row(T(@"Последнее обновление", @"Latest Update"), date, @"COWIOS_DATE")];
	NSString *want = rel[@"KernelUUID"], *have = kern_uuid(), *status;
	if (!want || !have) {
		status = T(@"Не удалось определить", @"Unknown");
	} else if ([want isEqualToString:have]) {
		status = T(@"Установлена последняя сборка", @"Latest build installed");
	} else {
		status = T(@"Ядро от другой сборки", @"Kernel from another build");
	}
	fprintf(stderr, "COWABOUT: kern.uuid %s, release %s\n", have.UTF8String ?: "-", want.UTF8String ?: "-");
	[a addObject:row(T(@"Статус", @"Update Status"), status, @"COWIOS_STATUS")];
	return a;
}

static id (*o_specs)(id, SEL);
static id
h_specs(id self, SEL cmd)
{
	Ivar iv = class_getInstanceVariable(object_getClass(self), "_specifiers");
	BOOL fresh = iv && object_getIvar(self, iv) == nil;
	id r = o_specs(self, cmd);
	if (!fresh || !iv || ![r isKindOfClass:[NSArray class]]) {
		return r;
	}
	for (PSSpecifier *s in r) {
		if ([[s identifier] isEqualToString:@"COWIOS_PORT_GROUP"]) {
			return r;
		}
	}
	NSMutableArray *m = [r isKindOfClass:[NSMutableArray class]] ? r : [r mutableCopy];
	[m addObjectsFromArray:cow_specifiers()];
	if (m != r) {
		object_setIvarWithStrongDefault(self, iv, m);
	}
	fprintf(stderr, "COWABOUT: iOS Version page: CowiOS block added (%lu rows)\n", (unsigned long)m.count);
	return m;
}

/* Easter egg: 7 taps on "Версия порта" (no more than 1.5 s apart) open the hidden Moof! app. */
static void (*o_select)(id, SEL, UITableView *, NSIndexPath *);
static int moof_taps;
static CFAbsoluteTime moof_last;

static void
h_select(id self, SEL cmd, UITableView *tv, NSIndexPath *ip)
{
	PSSpecifier *s = [self respondsToSelector:@selector(specifierAtIndexPath:)] ?
	    [self performSelector:@selector(specifierAtIndexPath:) withObject:ip] : nil;
	if (![[s identifier] isEqualToString:@"COWIOS_PORT"]) {
		moof_taps = 0;
		o_select(self, cmd, tv, ip);
		return;
	}
	[tv deselectRowAtIndexPath:ip animated:YES];
	CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
	moof_taps = (now - moof_last < 1.5) ? moof_taps + 1 : 1;
	moof_last = now;
	if (moof_taps < 7) {
		return;
	}
	moof_taps = 0;
	fprintf(stderr, "COWABOUT: Moof!\n");
	[[UIApplication sharedApplication] openURL:[NSURL URLWithString:@"cowmoof://moof"] options:@{}
	    completionHandler:^(BOOL ok) {
		if (!ok) {
			fprintf(stderr, "COWABOUT: cowmoof:// not opened\n");
		}
	}];
}

/* Override in class c itself (never patch the superclass shared by every Settings page). */
static void
override(Class c, const char *sel, IMP imp, IMP *orig)
{
	SEL s = sel_registerName(sel);
	Method m = class_getInstanceMethod(c, s);
	if (!m) {
		fprintf(stderr, "COWABOUT: no -[%s %s]\n", class_getName(c), sel);
		return;
	}
	IMP inherited = method_getImplementation(m);
	if (class_addMethod(c, s, imp, method_getTypeEncoding(m))) {
		*orig = inherited;
	} else {
		*orig = method_setImplementation(m, imp);
	}
}

static void
swap(Class c, const char *sel, IMP imp, IMP *orig)
{
	Method m = c ? class_getInstanceMethod(c, sel_registerName(sel)) : NULL;
	if (m) {
		*orig = method_setImplementation(m, imp);
	} else {
		fprintf(stderr, "COWABOUT: no -[%s %s]\n", c ? class_getName(c) : "?", sel);
	}
}

static void
try_hook_now(void)
{
	if (!hooked_about) {
		Class c = objc_getClass("PSGAboutDataSource");
		if (c) {
			hooked_about = 1;
			swap(c, "_modelNameString", (IMP)h_model_name, (IMP *)&o_model_name);
			swap(c, "_modelRegionString", (IMP)h_model_region, (IMP *)&o_model_region);
			swap(c, "_regulatoryModelNumberString", (IMP)h_model_reg, (IMP *)&o_model_reg);
			swap(c, "valueForSpecifier:", (IMP)h_value, (IMP *)&o_value);
			fprintf(stderr, "COWABOUT: About hooked\n");
		}
	}
	if (!hooked_version) {
		Class c = objc_getClass("PSGSoftwareVersionController");
		if (c) {
			hooked_version = 1;
			swap(c, "specifiers", (IMP)h_specs, (IMP *)&o_specs);
			override(c, "tableView:didSelectRowAtIndexPath:", (IMP)h_select, (IMP *)&o_select);
			fprintf(stderr, "COWABOUT: iOS Version hooked\n");
		}
	}
}

static void
try_hook(const struct mach_header *mh, intptr_t slide)
{
	if (hooked_about && hooked_version) {
		return;
	}
	dispatch_async(dispatch_get_main_queue(), ^{ try_hook_now(); });   /* after the image's classes are realized */
}

__attribute__((constructor)) static void
cow_about_init(void)
{
	if (strcmp(getprogname(), "Preferences") != 0 || access(ABOUT_OFF, F_OK) == 0) {
		return;
	}
	rel = [NSDictionary dictionaryWithContentsOfFile:@REL_PLIST];
	if (!rel) {
		fprintf(stderr, "COWABOUT: no %s\n", REL_PLIST);
		return;
	}
	cowTarget = [CowAboutValue new];
	_dyld_register_func_for_add_image(try_hook);   /* GeneralSettingsUI loads when General opens */
}
