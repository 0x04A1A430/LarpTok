#import "../Runtime.h"
#import "StreakWindow.h"

extern UIViewController *LTVisibleChatPage(NSString *identifier);
extern void LTShowStreakHub(void);
extern NSMutableDictionary *LTStreakEntries(NSString *account);

static NSTimer *pending;
static __weak UILabel *activeBanner;

static void suspendReminders(void) {
    [pending invalidate];
    pending = nil;
    [activeBanner removeFromSuperview];
}

static void resetReminders(void) {
    suspendReminders();
    [LTStreakEntries(nil) removeAllObjects];
    [NSNotificationCenter.defaultCenter postNotificationName:@"LTStreakSessionReset" object:nil];
}

// One pending timer for the entire account. Never retain a chat controller
// or model until its reminder time, and never wake the app in the background.
static void refreshReminders(void) {
    [pending invalidate];
    pending = nil;
    if (!LTEnabled(@"chat.streakReminder") || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    NSString *account = LTStreakAccount();
    NSMutableDictionary *entries = LTStreakEntries(account);
    if (!account || !entries.count) return;
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSDictionary *locks = [prefs dictionaryForKey:LTChatKey];
    NSTimeInterval next = LTPruneStreaks(entries, locks, now);
    if (next) {
        pending = [NSTimer scheduledTimerWithTimeInterval:next - now repeats:NO block:^(NSTimer *timer) {
            if (timer == pending) refreshReminders();
        }];
        pending.tolerance = 0.5;
    }
    UIViewController *top = LTTopController(nil);
    UIWindow *window = top.viewIfLoaded.window;
    if (!window.isKeyWindow || window.windowLevel != UIWindowLevelNormal ||
        window.windowScene.activationState != UISceneActivationStateForegroundActive ||
        top.isBeingDismissed || [top isKindOfClass:UIAlertController.class]) return;
    NSArray *claimed = LTClaimStreakRows(prefs, account, entries.allValues, now);
    if (!claimed.count) return;
    NSDictionary *row = claimed.firstObject;
    UIViewController *page = claimed.count == 1 ? LTVisibleChatPage(row[@"chat"]) : nil;
    NSString *message;
    if (page) {
        NSString *time = [NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:[row[@"end"] doubleValue]]
            dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
        message = [NSString stringWithFormat:LTTitle(@"Серия истекает %@. Напишите в чат.", @"Streak ends %@. Send a message."), time];
    } else {
        page = top;
        message = LTTitle(@"Проверьте истекающие серии в LarpTok.", @"Check expiring streaks in LarpTok.");
    }
    [activeBanner removeFromSuperview];
    UILabel *banner = [UILabel new];
    banner.text = message;
    activeBanner = banner;
    banner.textColor = UIColor.whiteColor;
    banner.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.85];
    banner.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    banner.textAlignment = NSTextAlignmentCenter;
    banner.numberOfLines = 0;
    banner.layer.cornerRadius = 14;
    banner.clipsToBounds = YES;
    banner.translatesAutoresizingMaskIntoConstraints = NO;
    [page.view addSubview:banner];
    UILayoutGuide *safe = page.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [banner.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [banner.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [banner.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [banner.heightAnchor constraintGreaterThanOrEqualToConstant:48]
    ]];
    LTRecord(@"chat.streakReminder", 1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [banner removeFromSuperview];
    });
}

static void checkReminder(id component, id updatedModel, BOOL explicitUpdate) {
    if (!NSThread.isMainThread || !LTEnabled(@"chat.streakReminder")) return;
    NSString *account = LTStreakAccount();
    if (!account) return;
    __weak id weak = component;
    dispatch_async(dispatch_get_main_queue(), ^{
        id owner = weak;
        if (!owner || !LTEnabled(@"chat.streakReminder") || ![account isEqual:LTStreakAccount()]) return;
        id model = explicitUpdate ? updatedModel : LTObject(owner, @"streakModel");
        NSString *chat = LTObject(model, @"conversationID") ?: LTChatID(owner);
        if (![chat isKindOfClass:NSString.class] || !chat.length || chat.length > 256 ||
            (explicitUpdate && ![chat isEqual:LTChatID(owner)])) return;
        UIViewController *page = LTVisibleChatPage(chat);
        NSMutableDictionary *entries = LTStreakEntries(account);
        if (!page && !entries[chat]) return;
        BOOL valid = explicitUpdate ? LTFlag(model, @"validityPeriod") : LTFlag(owner, @"hasValidStreak");
        NSTimeInterval now = NSDate.date.timeIntervalSince1970;
        NSTimeInterval scheduled = 0;
        NSTimeInterval end = valid ? LTStreakDeadline(model, now, &scheduled) : 0;
        if (scheduled) end = LTStreakTime(model, @"endAtTime");
        if (!end || LTNeedsChatLock([NSUserDefaults.standardUserDefaults dictionaryForKey:LTChatKey], chat)) {
            [entries removeObjectForKey:chat];
        } else {
            NSString *title = page.navigationItem.title ?: page.title ?: entries[chat][@"title"];
            if (![title isKindOfClass:NSString.class] || !title.length)
                title = LTTitle(@"Чат без названия", @"Untitled chat");
            NSDictionary *row = @{@"title": title.copy, @"chat": chat.copy, @"end": @(end),
                                  @"start": @(LTStreakTime(model, @"remindAtTime"))};
            if ([entries[chat] isEqual:row]) return;
            entries[chat] = row;
        }
        refreshReminders();
    });
}

static NSString *metric(id model, NSString *getter, NSString *label) {
    SEL sel = NSSelectorFromString(getter);
    Method method = LTMethod(object_getClass(model), sel, "q16@0:8");
    if (!method) return nil;
    NSInteger number = ((NSInteger(*)(id,SEL))method_getImplementation(method))(model, sel);
    if (number < 0) return nil;
    return [NSString stringWithFormat:@"%@ · %ld", label, (long)number];
}

void LTInstallStreak(void) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:@"LTOptionChanged" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"chat.streakReminder"] && !LTEnabled(@"chat.streakReminder")) resetReminders();
        }];
    for (NSString *event in @[@"didFinishLogin", @"didFinishLogout"]) {
        LTAfter(@"TTKInboxWidgetViewController", event, ^(id owner) {
            if (NSThread.isMainThread) resetReminders();
            else dispatch_async(dispatch_get_main_queue(), ^{ resetReminders(); });
        });
    }
    [center addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { suspendReminders(); }];
    for (NSString *event in @[UIApplicationDidBecomeActiveNotification, UIApplicationSignificantTimeChangeNotification,
                              UIWindowDidBecomeKeyNotification, @"LTChatLocksChanged"]) {
        [center addObserverForName:event object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([event isEqual:@"LTChatLocksChanged"]) [activeBanner removeFromSuperview];
            dispatch_async(dispatch_get_main_queue(), ^{ refreshReminders(); });
        }];
    }
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTStreakHub" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { LTShowStreakHub(); }];
    Class cls = NSClassFromString(@"AWEIMChatRoomStreakComponent");
    Class config = NSClassFromString(@"AWEIMConfigManager");
    LTRecord(@"chat.showStreak", LTEnableStreakUI(config, NSUserDefaults.standardUserDefaults) ? 0 : -1);
    for (NSString *event in @[@"chatRoomDidSettle", @"streakDidUpdate"])
        LTAfter(@"AWEIMChatRoomStreakComponent", event, ^(id owner) { checkReminder(owner, nil, NO); });
    for (NSString *name in @[@"AWEIMChatRoomGroupChatTitleComponent", @"AWEIMChatRoomSingleChatTitleComponent"]) {
        Class title = NSClassFromString(name);
        SEL update = NSSelectorFromString(@"streakUpdateWithModel:");
        Method callback = LTMethod(title, update, "v24@0:8@16");
        if (!callback) continue;
        void (*original)(id, SEL, id) = (void *)method_getImplementation(callback);
        class_replaceMethod(title, update, imp_implementationWithBlock(^(id owner, id model) {
            original(owner, update, model);
            checkReminder(owner, model, YES);
        }), method_getTypeEncoding(callback));
    }
    SEL sel = NSSelectorFromString(@"didTapStreakView");
    Method method = LTMethod(cls, sel, "v16@0:8");
    LTRecord(@"chat.streak", method ? 0 : -1);
    if (!method) return;
    IMP prior = method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^(id owner) {
        id model = LTEnabled(@"chat.streak") && LTFlag(owner, @"hasValidStreak")
            ? LTObject(owner, @"streakModel") : nil;
        UIViewController *top = model ? LTTopController(nil) : nil;
        NSString *days = metric(model, @"days", LTTitle(@"Дней подряд", @"Days in a row"));
        if (!top || !days || [top isKindOfClass:UIAlertController.class]) {
            ((void(*)(id,SEL))prior)(owner, sel);
            return;
        }
        NSMutableArray *details = [NSMutableArray arrayWithObject:days];
        NSString *level = metric(model, @"streakLevel", LTTitle(@"Уровень", @"Level"));
        NSString *restores = metric(model, @"remainRestoreCount", LTTitle(@"Осталось восстановлений", @"Restores left"));
        if (level) [details addObject:level];
        if (restores) [details addObject:restores];
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Серия", @"Streak")
            message:[details componentsJoinedByString:@"\n"] preferredStyle:UIAlertControllerStyleAlert];
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Открыть в TikTok", @"Open in TikTok")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                if (LTObject(owner, @"streakModel") == model) ((void(*)(id,SEL))prior)(owner, sel);
            }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [top presentViewController:sheet animated:YES completion:nil];
        LTRecord(@"chat.streak", 1);
    });
    class_replaceMethod(cls, sel, hook, method_getTypeEncoding(method));
}
