#import <UIKit/UIKit.h>
#include <errno.h>
#include <sys/sysctl.h>

static const char *torchKey = "kern.sweet_torch";

static BOOL readTorch(int *level) {
    size_t size = sizeof(*level);
    return sysctlbyname(torchKey, level, &size, NULL, 0) == 0 && size == sizeof(*level);
}

@interface TorchViewController : UIViewController
@property(nonatomic, strong) UIButton *toggle;
@property(nonatomic, strong) UILabel *state;
@property(nonatomic, strong) NSTimer *poll;
@end

@implementation TorchViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;

    UIImageView *icon = [[UIImageView alloc]
        initWithImage:[UIImage systemImageNamed:@"flashlight.off.fill"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:50]]];
    icon.tintColor = UIColor.systemOrangeColor;
    icon.contentMode = UIViewContentModeScaleAspectFit;

    UILabel *title = [UILabel new];
    title.text = @"Фонарик";
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleLargeTitle];
    title.adjustsFontForContentSizeCategory = YES;
    title.textAlignment = NSTextAlignmentCenter;
    title.accessibilityTraits |= UIAccessibilityTraitHeader;

    self.state = [UILabel new];
    self.state.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    self.state.adjustsFontForContentSizeCategory = YES;
    self.state.textColor = UIColor.secondaryLabelColor;
    self.state.numberOfLines = 0;
    self.state.textAlignment = NSTextAlignmentCenter;

    UIButtonConfiguration *configuration = [UIButtonConfiguration filledButtonConfiguration];
    configuration.buttonSize = UIButtonConfigurationSizeLarge;
    self.toggle = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    [self.toggle addTarget:self action:@selector(toggleTorch) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, title, self.state, self.toggle]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 20;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:32],
        [stack.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-32],
        [stack.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor]
    ]];
    [self refreshTorch];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self refreshTorch];
    self.poll = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(refreshFromTimer:)
                                             userInfo:nil repeats:YES];
}

- (void)viewWillDisappear:(BOOL)animated {
    [self.poll invalidate];
    self.poll = nil;
    [super viewWillDisappear:animated];
}

- (void)refreshFromTimer:(NSTimer *)timer {
    (void)timer;
    [self refreshTorch];
}

- (void)refreshTorch {
    int level = 0;
    BOOL available = readTorch(&level);
    self.toggle.enabled = available;
    self.state.text = available ? (level > 0 ? @"Горит" : @"Выключен") : @"Фонарик недоступен";
    UIButtonConfiguration *configuration = self.toggle.configuration;
    configuration.title = level > 0 ? @"Выключить" : @"Включить";
    self.toggle.configuration = configuration;
}

- (void)toggleTorch {
    int level = 0;
    if (!readTorch(&level)) {
        [self refreshTorch];
        return;
    }
    int next = level > 0 ? 0 : 300;
    if (sysctlbyname(torchKey, NULL, NULL, &next, sizeof(next)) != 0) {
        int error = errno;
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Фонарик"
            message:[NSString stringWithFormat:@"Не удалось изменить состояние (код %d).", error]
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"ОК" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    }
    [self refreshTorch];
}
@end

@interface TorchDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow *window;
@end

@implementation TorchDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    (void)application;
    (void)options;
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [TorchViewController new];
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(TorchDelegate.class));
    }
}
