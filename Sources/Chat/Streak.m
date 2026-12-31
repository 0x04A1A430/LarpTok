#import "../Runtime.h"
#import "StreakAuto.h"
#import "../Feed/Author.h"

extern UIViewController *LTVisibleChatPage(NSString *identifier);
extern void LTShowStreakHub(void);
extern NSMutableDictionary *LTStreakEntries(NSString *account);

static NSTimer *pending;
static __weak UILabel *activeBanner;
static __weak id currentStreak;

static BOOL tracking(void) {
    return LTEnabled(@"chat.streakReminder") || LTEnabled(@"chat.streakAuto");
}

static NSString *directPeer(UIViewController *page, NSString *account, NSString *chat) {
    id conversation = LTObject(page, @"conversation");
    NSString *peer = LTObject(conversation, @"peerUserID");
    if (![peer isKindOfClass:NSString.class] || !peer.length || [peer isEqual:account] ||
        ![account isEqual:LTObject(conversation, @"currentUserID")] ||
        ![chat isEqual:LTChatID(page)] || LTFlag(conversation, @"isSpamConversation") ||
        LTFlag(conversation, @"isClientMockGenerated") || LTFlag(conversation, @"isPreviewMode") ||
        LTFlag(conversation, @"isPermanentBanned") || LTFlag(page, @"didLeaveConversation")) return nil;
    Class cls = NSClassFromString(@"AWEIMChatModel");
    SEL session = NSSelectorFromString(@"oneToOneSessionIDOfPeerID:currentUserID:");
    Method getter = LTMethod(object_getClass(cls), session, "@32@0:8q16q24");
    if (!getter || peer.longLongValue <= 0 || account.longLongValue <= 0) return nil;
    id expected = ((id (*)(id, SEL, long long, long long))method_getImplementation(getter))(
        cls, session, peer.longLongValue, account.longLongValue);
    return [chat isEqual:expected] ? peer.copy : nil;
}

static void renewVisibleChat(NSString *account, NSDictionary *entries, NSTimeInterval now) {
    if (!LTEnabled(@"chat.streakAuto")) return;
    id owner = currentStreak;
    id model = LTObject(owner, @"streakModel");
    NSString *chat = LTObject(model, @"conversationID");
    if (![chat isKindOfClass:NSString.class] || !entries[chat] || !LTFlag(owner, @"hasValidStreak")) return;
    UIViewController *page = LTVisibleChatPage(chat);
    if (!page || !page.viewIfLoaded.window.isKeyWindow || page.isBeingDismissed || page.isMovingFromParentViewController) return;
    NSString *peer = directPeer(page, account, chat);
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSString *text = LTStreakRule(prefs, account, chat, peer)[@"text"];
    NSTimeInterval end = [entries[chat][@"end"] doubleValue];
    if (!text || ![peer isEqual:entries[chat][@"peer"]] || !LTStreakNeedsMessage(model, chat, now, end)) return;
    id data = LTObject(page, @"messageDataController");
    id sender = LTObject(page, @"messageSender");
    if (!data || LTObject(owner, @"messageDataController") != data ||
        LTObject(sender, @"messageDataController") != data ||
        ![sender isKindOfClass:NSClassFromString(@"AWEIMChatRoomMessageSender")]) return;
    Class creator = NSClassFromString(@"AWEIMShareMessageCreater");
    SEL make = NSSelectorFromString(@"generateTextSendModelWithText:");
    SEL send = NSSelectorFromString(@"trySendMessage:");
    Method factory = LTMethod(object_getClass(creator), make, "@24@0:8@16");
    Method submit = LTMethod(object_getClass(sender), send, "v24@0:8@16");
    if (!factory || !submit) { LTRecord(@"chat.streakAuto", -1); return; }
    id payload = ((id (*)(id, SEL, id))method_getImplementation(factory))(creator, make, text);
    Protocol *type = NSProtocolFromString(@"AWEIMSendMessageModelProtocol");
    if (!type || ![payload conformsToProtocol:type] || LTFlag(payload, @"skipRealSend")) {
        LTRecord(@"chat.streakAuto", -1);
        return;
    }
    UIViewController *top = LTTopController(page.viewIfLoaded.window);
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
        page != LTVisibleChatPage(chat) || ![page.viewIfLoaded isDescendantOfView:top.viewIfLoaded] ||
        ![account isEqual:LTStreakAccount()] || ![peer isEqual:directPeer(page, account, chat)] ||
        sender != LTObject(page, @"messageSender") || model != LTObject(owner, @"streakModel") ||
        !LTClaimStreakSend(prefs, account, chat, peer, text, now, end)) return;
    LTRecord(@"chat.streakAutoRequested", 1);
    ((void (*)(id, SEL, id))method_getImplementation(submit))(sender, send, payload);
}

static void suspendReminders(void) {
    [pending invalidate];
    pending = nil;
    [activeBanner removeFromSuperview];
}

static void resetReminders(void) {
    suspendReminders();
    currentStreak = nil;
    [LTStreakEntries(nil) removeAllObjects];
    [NSNotificationCenter.defaultCenter postNotificationName:@"LTStreakSessionReset" object:nil];
}

// One pending timer for the entire account. Never retain a chat controller
// or model until its reminder time, and never wake the app in the background.
static void refreshReminders(void) {
    [pending invalidate];
    pending = nil;
    if (!tracking() || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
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
    renewVisibleChat(account, entries, now);
    if (!LTEnabled(@"chat.streakReminder")) return;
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
    if (!NSThread.isMainThread || !tracking()) return;
    NSString *account = LTStreakAccount();
    if (!account) return;
    __weak id weak = component;
    dispatch_async(dispatch_get_main_queue(), ^{
        id owner = weak;
        if (!owner || !tracking() || ![account isEqual:LTStreakAccount()]) return;
        id model = explicitUpdate ? updatedModel : LTObject(owner, @"streakModel");
        NSString *chat = LTObject(model, @"conversationID") ?: LTChatID(owner);
        if (![chat isKindOfClass:NSString.class] || !chat.length || chat.length > 256 ||
            (explicitUpdate && ![chat isEqual:LTChatID(owner)])) return;
        UIViewController *page = LTVisibleChatPage(chat);
        if (page && !explicitUpdate) currentStreak = owner;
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
            NSString *peer = page ? directPeer(page, account, chat) : entries[chat][@"peer"];
            id contact = peer.length ? LTObject(LTObject(page, @"conversation"), @"peerUser") : nil;
            NSString *handle = LTAuthorHandle(contact);
            NSString *title = handle.length ? [@"@" stringByAppendingString:handle] :
                              (LTObject(contact, @"displayName") ?: LTObject(contact, @"nickname") ?:
                               page.navigationItem.title ?: page.title ?: entries[chat][@"title"]);
            if (![title isKindOfClass:NSString.class] || !title.length)
                title = LTTitle(@"Чат без названия", @"Untitled chat");
            NSDictionary *row = @{@"title": title.copy, @"chat": chat.copy, @"end": @(end), @"peer": peer ?: @"",
                                  @"start": @(LTStreakTime(model, @"remindAtTime"))};
            if ([entries[chat] isEqual:row]) {
                if (page && !explicitUpdate) refreshReminders();
                return;
            }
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
            if (![note.object isEqual:@"chat.streakReminder"] && ![note.object isEqual:@"chat.streakAuto"]) return;
            if (!tracking()) { resetReminders(); return; }
            if (!LTEnabled(@"chat.streakReminder")) [activeBanner removeFromSuperview];
            refreshReminders();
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
                              UIWindowDidBecomeKeyNotification, @"LTChatLocksChanged", @"LTStreakHubClosed"]) {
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
