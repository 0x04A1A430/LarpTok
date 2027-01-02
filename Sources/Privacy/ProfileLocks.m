#import "../Runtime.h"
#import "TabAccess.h"
#import <LocalAuthentication/LocalAuthentication.h>

extern NSString *LTAuthenticationIssue(LAContext *context);
static char coverKey;
static NSHashTable *guards;

static int delaySeconds(void) {
    return (int)[NSUserDefaults.standardUserDefaults integerForKey:@"larptok.privacy.delay"];
}

@interface LTProfileGuard : UIView {
    LTTabAccess _access;
}
@property(nonatomic, weak) UIViewController *page;
@property(nonatomic, copy) NSString *key;
@property(nonatomic, strong) LAContext *attempt;
@property(nonatomic, strong) UILabel *message;
@property(nonatomic, strong) UIButton *button;
@property(nonatomic) BOOL leftPage;
@property(nonatomic) BOOL background;
@end

@implementation LTProfileGuard
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.systemBackgroundColor;
    self.accessibilityViewIsModal = YES;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.message = [UILabel new];
    self.message.textAlignment = NSTextAlignmentCenter;
    self.message.numberOfLines = 0;
    self.message.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    self.button = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.button setImage:[UIImage systemImageNamed:@"lock.open"] forState:UIControlStateNormal];
    [self.button addTarget:self action:@selector(unlock) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[self.message, self.button]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 8;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [stack.widthAnchor constraintEqualToAnchor:self.widthAnchor multiplier:0.9],
        [self.button.heightAnchor constraintGreaterThanOrEqualToConstant:44]
    ]];
    return self;
}

- (BOOL)protectedTab {
    return LTEnabled(@"privacy.tabs") && LTEnabled(self.key) && LTFlag(self.page, @"isCurrentUser");
}

- (void)reset {
    [self.attempt invalidate];
    self.attempt = nil;
    _access = (LTTabAccess){0};
    self.button.enabled = YES;
    self.message.text = LTTitle(@"Вкладка заблокирована", @"Tab locked");
    [self.button setTitle:LTTitle(@" Разблокировать", @" Unlock") forState:UIControlStateNormal];
}

- (void)refresh {
    if (![self protectedTab]) {
        if (self.attempt || _access.granted || _access.away) [self reset];
        self.hidden = YES;
        return;
    }
    if (self.leftPage || self.background) {
        [self.attempt invalidate];
        self.attempt = nil;
        self.button.enabled = YES;
        LTLeaveTab(&_access, NSProcessInfo.processInfo.systemUptime, delaySeconds());
        self.hidden = NO;
    } else {
        self.hidden = LTReturnToTab(&_access, NSProcessInfo.processInfo.systemUptime, delaySeconds());
    }
    if (!self.hidden && self.superview.subviews.lastObject != self) [self.superview bringSubviewToFront:self];
}

- (void)unlock {
    if (self.attempt || self.leftPage || self.background || !self.window || ![self protectedTab]) return;
    LAContext *context = [LAContext new];
    NSString *issue = LTAuthenticationIssue(context);
    if (issue) { self.message.text = issue; return; }
    self.attempt = context;
    self.button.enabled = NO;
    __weak LTProfileGuard *weakGuard = self;
    [context evaluatePolicy:LAPolicyDeviceOwnerAuthentication
        localizedReason:LTTitle(@"Открыть вкладку профиля", @"Unlock profile tab") reply:^(BOOL ok, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            LTProfileGuard *guard = weakGuard;
            if (guard.attempt != context) return;
            guard.attempt = nil;
            guard.button.enabled = YES;
            if (!ok) {
                guard.message.text = error.localizedDescription ?: LTTitle(@"Повторите попытку", @"Try again");
                return;
            }
            if (!guard.window || guard.background || guard.leftPage || ![guard protectedTab]) return;
            guard->_access = (LTTabAccess){.granted = true};
            guard.hidden = YES;
            LTRecord(@"profileTab.unlocked", 1);
        });
    }];
}
@end

static void update(UIViewController *page, NSString *key, BOOL appear) {
    UIView *view = page.viewIfLoaded;
    if (!view) return;
    LTProfileGuard *guard = objc_getAssociatedObject(page, &coverKey);
    if (!guard) {
        guard = [[LTProfileGuard alloc] initWithFrame:view.bounds];
        guard.key = key;
        guard.page = page;
        [guard reset];
        objc_setAssociatedObject(page, &coverKey, guard, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [guards addObject:guard];
    }
    if (appear) {
        guard.leftPage = NO;
        guard.background = view.window.windowScene.activationState == UISceneActivationStateBackground;
    }
    if (guard.superview != view) [view addSubview:guard];
    if (!CGRectEqualToRect(guard.frame, view.bounds)) guard.frame = view.bounds;
    [guard refresh];
}

static void installTab(NSString *name, NSString *key) {
    Class cls = NSClassFromString(name);
    SEL enter = @selector(viewWillAppear:), leave = @selector(viewDidDisappear:);
    Method start = LTMethod(cls, enter, "v20@0:8B16");
    Method end = LTMethod(cls, leave, "v20@0:8B16");
    if (!start || !end || !LTMethod(cls, NSSelectorFromString(@"isCurrentUser"), "B16@0:8")) {
        LTRecord(key, -1);
        return;
    }
    LTRecord(key, 0);
    IMP show = method_getImplementation(start), hide = method_getImplementation(end);
    class_replaceMethod(cls, enter, imp_implementationWithBlock(^(UIViewController *page, BOOL animated) {
        update(page, key, YES);
        ((void(*)(id,SEL,BOOL))show)(page, enter, animated);
        update(page, key, YES);
        LTRecord(key, 1);
    }), method_getTypeEncoding(start));
    class_replaceMethod(cls, leave, imp_implementationWithBlock(^(UIViewController *page, BOOL animated) {
        LTProfileGuard *guard = objc_getAssociatedObject(page, &coverKey);
        guard.leftPage = YES;
        [guard refresh];
        ((void(*)(id,SEL,BOOL))hide)(page, leave, animated);
    }), method_getTypeEncoding(end));
    LTAfter(name, @"viewDidLayoutSubviews", ^(id page) { update(page, key, NO); });
}

void LTInstallProfileLocks(void) {
    guards = NSHashTable.weakObjectsHashTable;
    installTab(@"TTKProfileNestedFavoriteViewController", @"privacy.saved");
    installTab(@"TIKTOKLikeWorkViewController", @"privacy.liked");
    installTab(@"AWEPrivatePostWorkViewController", @"privacy.private");
    for (NSString *name in @[@"LTTabLockChanged", UISceneDidEnterBackgroundNotification, UISceneWillEnterForegroundNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) {
                for (LTProfileGuard *guard in guards.allObjects) {
                    if ([name isEqual:@"LTTabLockChanged"]) [guard reset];
                    else if (guard.window.windowScene == note.object)
                        guard.background = [name isEqual:UISceneDidEnterBackgroundNotification];
                    [guard refresh];
                }
            }];
    }
}
