// torchtest: turns the torch on the way Control Center does (AVFlashlight), reads kern.sweet_torch, turns it off.
#import <Foundation/Foundation.h>
#include <sys/sysctl.h>
#include <stdio.h>
@interface AVFlashlight : NSObject
+ (BOOL)hasFlashlight;
- (BOOL)setFlashlightLevel:(float)level withError:(NSError **)error;
- (void)turnPowerOff;
@property (readonly) float flashlightLevel;
@property (readonly, getter=isAvailable) BOOL available;
@end
static int ktorch(void) { int v = -1; size_t s = sizeof(v); sysctlbyname("kern.sweet_torch", &v, &s, NULL, 0); return v; }
int main(void) {
    @autoreleasepool {
        setvbuf(stdout, NULL, _IOLBF, 0);
        [[NSBundle bundleWithPath:@"/System/Library/Frameworks/AVFoundation.framework"] load];
        Class C = NSClassFromString(@"AVFlashlight");
        printf("hasFlashlight %d, kern.sweet_torch %d\n", (int)[C hasFlashlight], ktorch());
        AVFlashlight *f = [[C alloc] init];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1]];
        printf("available %d\n", (int)f.available);
        NSError *e = nil;
        BOOL ok = [f setFlashlightLevel:1.0 withError:&e];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.5]];
        printf("on: %d err %s level %.2f kern %d\n", (int)ok, e ? e.description.UTF8String : "-", f.flashlightLevel, ktorch());
        [f turnPowerOff];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1]];
        printf("off: level %.2f kern %d\n", f.flashlightLevel, ktorch());
    }
    return 0;
}
