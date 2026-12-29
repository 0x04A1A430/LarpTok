#import "../Runtime.h"

static NSString *pendingAccount;
static NSTimeInterval deadline;
static NSUInteger generation;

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

static BOOL ownsProfile(id manager, NSString *account) {
    return account && [account isEqual:activeAccount()] &&
        [account isEqual:LTObject(LTObject(manager, @"user"), @"userID")];
}

static BOOL ready(id manager) {
    if (!LTFlag(manager, @"isProfileVCShowing")) return NO;
    return visible(LTObject(manager, @"activeEntry")) || visible(LTObject(manager, @"profileViewsEntry"));
}

static NSString *localStatus(id manager) {
    id model = LTObject(manager, @"viewModel");
    if (![model isKindOfClass:NSClassFromString(@"TTKProfileViewsViewModel")] ||
        !LTMethod(object_getClass(model), NSSelectorFromString(@"isAuthorized"), "B16@0:8")) return nil;
    return LTFlag(model, @"isAuthorized")
        ? LTTitle(@"TikTok сообщает о наличии разрешения на историю просмотров.", @"TikTok reports permission for profile view history.")
        : LTTitle(@"Разрешение на историю просмотров не подтверждено. Проверьте настройку в TikTok.", @"History permission is unconfirmed. Verify it in TikTok.");
}

static void openVisits(UIViewController *presenter, id manager, NSString *account, NSUInteger token, NSUInteger attempts) {
    if (token != generation || !ownsProfile(manager, account) || !presenter.viewIfLoaded.window.isKeyWindow ||
        presenter.isBeingDismissed || presenter.presentedViewController ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (!ready(manager)) {
        // The profile entry can be restored on the next layout after sheet dismissal.
        if (attempts) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                openVisits(presenter, manager, account, token, attempts - 1);
            });
        } else {
            LTRecord(@"profile.visitsUnavailable", 1);
            if (!LTFlag(manager, @"isProfileVCShowing")) return;
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:LTTitle(@"История просмотров", @"Profile view history")
                message:LTTitle(@"Кнопка истории в профиле недоступна. Проверьте раздел «Конфиденциальность» в TikTok.",
                                @"The profile history button is unavailable. Check Privacy in TikTok settings.")
                preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
            [presenter presentViewController:alert animated:YES completion:nil];
        }
        return;
    }
    SEL open = NSSelectorFromString(@"openProfileViews");
    Method method = LTMethod(object_getClass(manager), open, "v16@0:8");
    if (!method) return;
    deadline = NSProcessInfo.processInfo.systemUptime + 4;
    pendingAccount = account.copy;
    ((void (*)(id, SEL))method_getImplementation(method))(manager, open);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (generation == token) pendingAccount = nil;
    });
}

static void showControls(UIViewController *page, NSUInteger token) {
    if (!pendingAccount || token != generation) return;
    if (!page || NSProcessInfo.processInfo.systemUptime > deadline || ![pendingAccount isEqual:activeAccount()] ||
        !visible(page.viewIfLoaded) || page.presentedViewController || page.isBeingDismissed ||
        page.isMovingFromParentViewController || (page.navigationController && page.navigationController.visibleViewController != page) ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
        LTFlag(page, @"pendingNewStylePopupDisplay") || LTFlag(page, @"permissionSheetShowed")) {
        pendingAccount = nil;
        return;
    }
    UIButton *settings = LTObject(page, @"authSettings");
    if (![settings isKindOfClass:UIButton.class] || !settings.enabled || !visible(settings)) {
        // The native page can finish loading the settings control after viewDidAppear.
        __weak UIViewController *weakPage = page;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            showControls(weakPage, token);
        });
        return;
    }
    pendingAccount = nil;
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
    BOOL own = method && ownsProfile(manager, account) &&
        (LTFlag(manager, @"isProfileVCShowing") || visible(LTObject(manager, @"activeEntry")) ||
         visible(LTObject(manager, @"profileViewsEntry")));
    NSString *message = own ?
        LTTitle(@"Чтобы не показывать посещения, отключите историю в настройках TikTok. Изменение нужно подтвердить вручную.",
                @"To hide your visits, turn off profile view history in TikTok settings. Confirm the change yourself.")
        : LTTitle(@"Откройте свой профиль. Для перехода должна быть доступна кнопка истории просмотров.",
                  @"Open your own profile. The profile views button must be available.");
    NSString *status = own ? localStatus(manager) : nil;
    if (status) message = [NSString stringWithFormat:@"%@\n\n%@", status, message];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"История просмотров профиля", @"Profile view history")
        message:message preferredStyle:UIAlertControllerStyleAlert];
    if (own) [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Открыть в TikTok", @"Open in TikTok")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            pendingAccount = nil;
            NSUInteger token = ++generation;
            UIViewController *presenter = menu.presentingViewController;
            [presenter dismissViewControllerAnimated:YES completion:^{ openVisits(presenter, manager, account, token, 4); }];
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
            NSUInteger token = generation;
            if (pendingAccount) dispatch_async(dispatch_get_main_queue(), ^{ showControls(page, token); });
        }), method_getTypeEncoding(method));
    }
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTVisitSettings" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { requestSettings(); }];
}
