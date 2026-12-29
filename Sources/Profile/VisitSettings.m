#import "../Runtime.h"

static NSString *pendingAccount;
static NSTimeInterval deadline;

static NSString *activeAccount(void) {
    id user = LTObject(NSClassFromString(@"AWEUser"), @"currentUser");
    NSString *account = LTObject(user, @"userID");
    return [account isKindOfClass:NSString.class] && account.length && ![account isEqual:@"0"] ? account : nil;
}

static BOOL visible(UIView *view) {
    if (![view isKindOfClass:UIView.class] || !view.window.isKeyWindow || CGRectIsEmpty(view.bounds)) return NO;
    for (UIView *node = view; node; node = node.superview)
        if (node.hidden || node.alpha < 0.01) return NO;
    return CGRectIntersectsRect(view.window.bounds, [view convertRect:view.bounds toView:view.window]);
}

static BOOL ready(id manager, NSString *account) {
    if (!account || ![account isEqual:activeAccount()] ||
        ![account isEqual:LTObject(LTObject(manager, @"user"), @"userID")] ||
        !LTFlag(manager, @"isProfileVCShowing")) return NO;
    return visible(LTObject(manager, @"activeEntry")) || visible(LTObject(manager, @"profileViewsEntry"));
}

static void showControls(UIViewController *page) {
    if (!pendingAccount) return;
    BOOL valid = NSProcessInfo.processInfo.systemUptime <= deadline && [pendingAccount isEqual:activeAccount()];
    pendingAccount = nil;
    if (!valid || !visible(page.viewIfLoaded) || page.presentedViewController ||
        LTFlag(page, @"pendingNewStylePopupDisplay") || LTFlag(page, @"permissionSheetShowed")) return;
    UIButton *settings = LTObject(page, @"authSettings");
    if (![settings isKindOfClass:UIButton.class] || !settings.enabled || !visible(settings)) return;
    SEL action = NSSelectorFromString(@"handleSettingsTapped");
    Method method = LTMethod(page.class, action, "v16@0:8");
    if (method) ((void (*)(id, SEL))method_getImplementation(method))(page, action);
}

static void requestSettings(void) {
    UIViewController *menu = LTTopController(nil);
    if (!menu.presentingViewController || !menu.viewIfLoaded.window.isKeyWindow) return;
    id manager = LTObject(NSClassFromString(@"TTKProfileViewsManager"), @"sharedInstance");
    NSString *account = activeAccount();
    SEL open = NSSelectorFromString(@"openProfileViews");
    Method method = LTMethod(object_getClass(manager), open, "v16@0:8");
    BOOL own = method && ready(manager, account);
    NSString *message = own ?
        LTTitle(@"Чтобы не показывать посещения, отключите историю в настройках TikTok. Изменение нужно подтвердить вручную.",
                @"To hide your visits, turn off profile view history in TikTok settings. Confirm the change yourself.")
        : LTTitle(@"Откройте свой профиль. Для перехода должна быть доступна кнопка истории просмотров.",
                  @"Open your own profile. The profile views button must be available.");
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"История просмотров профиля", @"Profile view history")
        message:message preferredStyle:UIAlertControllerStyleAlert];
    if (own) [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Открыть в TikTok", @"Open in TikTok")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [menu dismissViewControllerAnimated:YES completion:^{
                if (!ready(manager, account)) return;
                deadline = NSProcessInfo.processInfo.systemUptime + 4;
                pendingAccount = account.copy;
                ((void (*)(id, SEL))method_getImplementation(method))(manager, open);
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                    if (NSProcessInfo.processInfo.systemUptime >= deadline) pendingAccount = nil;
                });
            }];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Закрыть", @"Close") style:UIAlertActionStyleCancel handler:nil]];
    [menu presentViewController:sheet animated:YES completion:nil];
}

void LTInstallVisitSettings(void) {
    Class cls = NSClassFromString(@"TTKProfileViewsViewController");
    SEL appear = @selector(viewDidAppear:);
    Method method = LTMethod(cls, appear, "v20@0:8B16");
    if (method) {
        IMP prior = method_getImplementation(method);
        class_replaceMethod(cls, appear, imp_implementationWithBlock(^(UIViewController *page, BOOL animated) {
            ((void (*)(id, SEL, BOOL))prior)(page, appear, animated);
            if (pendingAccount) dispatch_async(dispatch_get_main_queue(), ^{ showControls(page); });
        }), method_getTypeEncoding(method));
    }
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTVisitSettings" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { requestSettings(); }];
}
