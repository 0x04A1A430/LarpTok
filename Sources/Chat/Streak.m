#import "../Runtime.h"
#import "StreakWindow.h"
#import "../Runtime/Visibility.h"

extern UIViewController *LTVisibleChatPage(NSString *identifier);
extern void LTShowStreakHub(void);
extern void LTUpdateStreakHub(NSString *account, NSString *chat, NSString *title, NSTimeInterval end);

static NSTimer *pending;

static void checkReminder(id component, id updatedModel) {
    if (!LTEnabled(@"chat.streakReminder")) return;
    if (!NSThread.isMainThread) return;
    NSString *account = LTStreakAccount();
    if (!account) return;
    __weak id weak = component;
    dispatch_async(dispatch_get_main_queue(), ^{
        id owner = weak;
        if (!owner || !LTEnabled(@"chat.streakReminder") || ![account isEqual:LTStreakAccount()]) return;
        id model = updatedModel ?: LTObject(owner, @"streakModel");
        NSTimeInterval now = NSDate.date.timeIntervalSince1970;
        BOOL valid = updatedModel ? LTFlag(model, @"validityPeriod") : LTFlag(owner, @"hasValidStreak");
        NSString *chat = LTObject(model, @"conversationID");
        if (updatedModel && (![chat isKindOfClass:NSString.class] || ![chat isEqual:LTChatID(owner)])) return;
        if (!valid && !chat) chat = LTChatID(owner);
        UIViewController *page = LTVisibleChatPage(chat);
        if (!page) return;
        [pending invalidate];
        pending = nil;
        NSTimeInterval scheduled = 0;
        NSTimeInterval end = valid ? LTStreakDeadline(model, now, &scheduled) : 0;
        NSString *title = page.navigationItem.title ?: page.title;
        LTUpdateStreakHub(account, chat, title, end);
        if (LTNeedsChatLock([NSUserDefaults.standardUserDefaults dictionaryForKey:LTChatKey], chat)) return;
        // A chat can remain open across the reminder boundary without another model update.
        if (scheduled) {
            __weak id weakModel = updatedModel;
            BOOL explicitModel = updatedModel != nil;
            pending = [NSTimer scheduledTimerWithTimeInterval:scheduled - now repeats:NO block:^(NSTimer *timer) {
                if (timer != pending) return;
                pending = nil;
                id current = weak, snapshot = weakModel;
                if (!current || (explicitModel && !snapshot) || ![account isEqual:LTStreakAccount()] ||
                    !LTVisibleChatPage(chat)) return;
                checkReminder(current, snapshot);
            }];
        }
        if (!end) return;
        if (!LTClaimStreakReminder(NSUserDefaults.standardUserDefaults, account, chat, now, end)) return;
        NSString *time = [NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:end]
            dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
        UILabel *banner = [UILabel new];
        banner.text = [NSString stringWithFormat:LTTitle(@"Серия истекает %@. Напишите в чат.", @"Streak ends %@. Send a message."), time];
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
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"chat.streakReminder"] && !LTEnabled(@"chat.streakReminder")) {
                [pending invalidate];
                pending = nil;
            }
        }];
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTStreakHub" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { LTShowStreakHub(); }];
    Class cls = NSClassFromString(@"AWEIMChatRoomStreakComponent");
    Class config = NSClassFromString(@"AWEIMConfigManager");
    for (NSString *flag in @[@"enableStreakInlineMessage", @"enableStreakUnlockAnimation"])
        LTOverrideFlag(config, flag, @"chat.showStreak", YES, NSUserDefaults.standardUserDefaults);
    for (NSString *event in @[@"chatRoomDidSettle", @"streakDidUpdate"])
        LTAfter(@"AWEIMChatRoomStreakComponent", event, ^(id owner) { checkReminder(owner, nil); });
    for (NSString *name in @[@"AWEIMChatRoomGroupChatTitleComponent", @"AWEIMChatRoomSingleChatTitleComponent"]) {
        Class title = NSClassFromString(name);
        SEL update = NSSelectorFromString(@"streakUpdateWithModel:");
        Method callback = LTMethod(title, update, "v24@0:8@16");
        if (!callback) continue;
        void (*original)(id, SEL, id) = (void *)method_getImplementation(callback);
        class_replaceMethod(title, update, imp_implementationWithBlock(^(id owner, id model) {
            original(owner, update, model);
            if (model) checkReminder(owner, model);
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
