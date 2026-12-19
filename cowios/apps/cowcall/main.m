// CowCall: shows the native iOS incoming-call screen through CallKit (cowcall:// URL).
#import <UIKit/UIKit.h>
#import <CallKit/CallKit.h>
#import <AVFoundation/AVFoundation.h>

@interface CallDelegate : UIResponder <UIApplicationDelegate, CXProviderDelegate>
@property (strong) UIWindow *window;
@property (strong) CXProvider *provider;
@end

@implementation CallDelegate
- (void)ring {
    CXProviderConfiguration *c = [[CXProviderConfiguration alloc] init];
    c.supportsVideo = NO; c.maximumCallsPerCallGroup = 1;
    c.supportedHandleTypes = [NSSet setWithObject:@(CXHandleTypeGeneric)];
    if (!self.provider) { self.provider = [[CXProvider alloc] initWithConfiguration:c]; [self.provider setDelegate:self queue:nil]; }
    CXCallUpdate *u = [[CXCallUpdate alloc] init];
    u.remoteHandle = [[CXHandle alloc] initWithType:CXHandleTypeGeneric value:@"CowiOS"];
    u.localizedCallerName = @"CowiOS \U0001F404"; u.hasVideo = NO;
    [self.provider reportNewIncomingCallWithUUID:[NSUUID UUID] update:u completion:^(NSError *e) {
        NSLog(@"cowcall: reported incoming call: %@", e);
    }];
}
- (BOOL)application:(UIApplication *)a didFinishLaunchingWithOptions:(NSDictionary *)o {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [UIViewController new];
    self.window.rootViewController.view.backgroundColor = UIColor.blackColor;
    [self.window makeKeyAndVisible];
    [self ring];
    return YES;
}
- (BOOL)application:(UIApplication *)a openURL:(NSURL *)url options:(NSDictionary *)o { [self ring]; return YES; }
- (void)providerDidReset:(CXProvider *)p {}
- (void)provider:(CXProvider *)p performAnswerCallAction:(CXAnswerCallAction *)a {
    NSLog(@"cowcall: answered"); [a fulfill];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [p reportCallWithUUID:a.callUUID endedAtDate:nil reason:CXCallEndedReasonRemoteEnded];
    });
}
- (void)provider:(CXProvider *)p performEndCallAction:(CXEndCallAction *)a { NSLog(@"cowcall: ended"); [a fulfill]; }
@end

int main(int argc, char *argv[]) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass([CallDelegate class])); }
}
