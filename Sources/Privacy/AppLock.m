#import "../Runtime.h"
#import <LocalAuthentication/LocalAuthentication.h>

static NSString *const lockKey = @"larptok.privacy.appLock";

NSString *LTAuthenticationIssue(LAContext *context) {
    id purpose = [NSBundle.mainBundle objectForInfoDictionaryKey:@"NSFaceIDUsageDescription"];
    if (![purpose isKindOfClass:NSString.class] || ![purpose length])
        return LTTitle(@"В приложении нет описания доступа к Face ID.", @"Missing Face ID usage description.");
    NSError *error = nil;
    if ([context canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&error]) return nil;
    return error.localizedDescription ?: LTTitle(@"Настройте код-пароль iPhone.", @"Set up your iPhone passcode.");
}

@interface LTLockScreen : UIViewController
@property(nonatomic, strong) LAContext *attempt;
@property(nonatomic, strong) UILabel *message;
@property(nonatomic, strong) UIButton *retry;
@property(nonatomic, weak) UIWindow *previous;
@property(nonatomic) BOOL prompted;
@end

static char screenKey;
static LAContext *settingChange;

@implementation LTLockScreen

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.view.accessibilityViewIsModal = YES;
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"lock.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:38]]];
    icon.tintColor = UIColor.labelColor;
    UILabel *title = [UILabel new];
    title.text = LTTitle(@"TikTok заблокирован", @"TikTok is locked");
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
    title.numberOfLines = 0;
    title.textAlignment = NSTextAlignmentCenter;
    self.message = [UILabel new];
    self.message.numberOfLines = 0;
    self.message.textAlignment = NSTextAlignmentCenter;
    self.message.textColor = UIColor.secondaryLabelColor;
    self.retry = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.retry setTitle:LTTitle(@"Разблокировать", @"Unlock") forState:UIControlStateNormal];
    [self.retry addTarget:self action:@selector(authenticate) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, title, self.message, self.retry]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 16;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [stack.widthAnchor constraintLessThanOrEqualToAnchor:self.view.widthAnchor multiplier:0.9],
        [self.retry.heightAnchor constraintGreaterThanOrEqualToConstant:44]
    ]];
}

- (void)resetAttempt {
    [self.attempt invalidate];
    self.attempt = nil;
    self.prompted = NO;
    self.retry.enabled = YES;
}

- (void)authenticate {
    UIWindow *cover = self.view.window;
    UIWindowScene *scene = cover.windowScene;
    if (!scene || scene.activationState != UISceneActivationStateForegroundActive || self.attempt) return;
    self.prompted = YES;
    LAContext *context = [LAContext new];
    self.message.text = LTAuthenticationIssue(context);
    if (self.message.text.length) return;
    self.attempt = context;
    self.retry.enabled = NO;
    [context evaluatePolicy:LAPolicyDeviceOwnerAuthentication
        localizedReason:LTTitle(@"Открыть TikTok", @"Open TikTok") reply:^(BOOL success, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.attempt != context) return;
            self.attempt = nil;
            self.retry.enabled = YES;
            if (!success || scene.activationState == UISceneActivationStateBackground) {
                self.message.text = error.localizedDescription ?: LTTitle(@"Повторите попытку.", @"Try again.");
                return;
            }
            cover.hidden = YES;
            objc_setAssociatedObject(scene, &screenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (self.previous && !self.previous.hidden) [self.previous makeKeyWindow];
        });
    }];
}
@end

static void protect(UIWindowScene *scene, BOOL background) {
    if (![scene isKindOfClass:UIWindowScene.class] || ![NSUserDefaults.standardUserDefaults boolForKey:lockKey]) return;
    UIWindow *cover = objc_getAssociatedObject(scene, &screenKey);
    if (!cover) {
        LTLockScreen *screen = [LTLockScreen new];
        for (UIWindow *window in scene.windows) if (window.isKeyWindow) screen.previous = window;
        cover = [[UIWindow alloc] initWithWindowScene:scene];
        cover.rootViewController = screen;
        cover.windowLevel = UIWindowLevelAlert + 1;
        cover.backgroundColor = UIColor.systemBackgroundColor;
        objc_setAssociatedObject(scene, &screenKey, cover, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [cover makeKeyAndVisible];
    }
    LTLockScreen *screen = (LTLockScreen *)cover.rootViewController;
    if (background) [screen resetAttempt];
    else {
        if (!cover.isKeyWindow) [cover makeKeyAndVisible];
        if (!screen.prompted) [screen authenticate];
    }
}

static void changeSetting(NSDictionary *change) {
    if (settingChange) return;
    NSUserDefaults *settings = NSUserDefaults.standardUserDefaults;
    NSString *key = change[@"key"] ?: lockKey;
    BOOL tab = ![key isEqual:lockKey];
    if (tab && ![@[@"larptok.privacy.tabs", @"larptok.privacy.saved", @"larptok.privacy.liked",
                  @"larptok.privacy.private", @"larptok.privacy.delay"] containsObject:key]) return;
    NSNumber *value = change[@"value"] ?: @(![settings boolForKey:key]);
    if (![value isKindOfClass:NSNumber.class]) return;
    NSArray *allowed = [key isEqual:@"larptok.privacy.delay"] ? @[@0, @60, @300] : @[@0, @1];
    if (![allowed containsObject:value]) return;
    LAContext *context = [LAContext new];
    NSString *issue = LTAuthenticationIssue(context);
    if (issue) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"LarpTok" message:issue
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [LTTopController(nil) presentViewController:alert animated:YES completion:nil];
        return;
    }
    settingChange = context;
    NSString *reason = tab ? LTTitle(@"Изменить защиту вкладок профиля", @"Change profile tab protection") :
                       value.boolValue ? LTTitle(@"Включить блокировку TikTok", @"Enable TikTok lock") :
                               LTTitle(@"Отключить блокировку TikTok", @"Disable TikTok lock");
    [context evaluatePolicy:LAPolicyDeviceOwnerAuthentication localizedReason:reason reply:^(BOOL ok, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (settingChange != context) return;
            settingChange = nil;
            if (!ok) return;
            [settings setObject:value forKey:key];
            if (tab) [NSNotificationCenter.defaultCenter postNotificationName:@"LTTabLockChanged" object:nil];
        });
    }];
}

void LTInstallAppLock(void) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:UISceneDidDisconnectNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            UIWindow *cover = objc_getAssociatedObject(note.object, &screenKey);
            [(LTLockScreen *)cover.rootViewController resetAttempt];
            cover.hidden = YES;
            objc_setAssociatedObject(note.object, &screenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }];
    [center addObserverForName:@"LTChangeLock" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { changeSetting(note.userInfo); }];
    for (NSString *name in @[UISceneWillEnterForegroundNotification, UISceneDidActivateNotification,
                             UISceneDidEnterBackgroundNotification]) {
        [center addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            BOOL background = [name isEqual:UISceneDidEnterBackgroundNotification];
            if (background) {
                [settingChange invalidate];
                settingChange = nil;
            }
            protect(note.object, background);
        }];
    }
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        protect((UIWindowScene *)scene, scene.activationState == UISceneActivationStateBackground);
    }
}
