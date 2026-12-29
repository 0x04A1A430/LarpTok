#import "../Runtime.h"
#import "ChatAccess.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <UserNotifications/UserNotifications.h>

extern NSString *LTAuthenticationIssue(LAContext *context);
extern void LTShowChatSettings(UIViewController *page, BOOL available, BOOL previews);

static char coverKey;
static NSHashTable *guards;
static NSMutableDictionary<NSArray *, NSNumber *> *departures;

@interface LTChatGuard : UIView
@property(nonatomic, weak) UIViewController *page;
@property(nonatomic, copy) NSString *chat;
@property(nonatomic, copy) NSString *account;
@property(nonatomic, strong) LAContext *attempt;
@property(nonatomic, strong) UILabel *message;
@property(nonatomic, strong) UIButton *button;
@property(nonatomic) BOOL away, inactive, granted;
@end

@implementation LTChatGuard
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.backgroundColor = UIColor.systemBackgroundColor;
    self.accessibilityViewIsModal = YES;
    self.message = [UILabel new];
    self.message.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    self.message.numberOfLines = 0;
    self.message.textAlignment = NSTextAlignmentCenter;
    self.button = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.button setTitle:LTTitle(@"Разблокировать", @"Unlock") forState:UIControlStateNormal];
    [self.button addTarget:self action:@selector(unlock) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[self.message, self.button]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [stack.widthAnchor constraintEqualToAnchor:self.widthAnchor multiplier:0.85],
        [self.button.heightAnchor constraintGreaterThanOrEqualToConstant:44]
    ]];
    return self;
}

- (void)reset {
    [self.attempt invalidate];
    self.attempt = nil;
    self.granted = NO;
    self.button.enabled = YES;
    self.message.text = LTTitle(@"Чат заблокирован", @"Chat locked");
}

- (void)leave {
    NSArray *key = LTChatSessionKey(self.account, self.chat);
    if (self.granted && key && LTChatDelay([NSUserDefaults.standardUserDefaults dictionaryForKey:LTChatKey])) {
        if (departures.count >= 48) [departures removeAllObjects];
        departures[key] = @(NSProcessInfo.processInfo.systemUptime);
    }
    [self reset];
}

- (void)refresh {
    NSDictionary *settings = [NSUserDefaults.standardUserDefaults dictionaryForKey:LTChatKey];
    if (![settings[@"enabled"] boolValue]) {
        if (self.granted || self.attempt) [self reset];
        self.chat = nil;
        self.account = nil;
        self.hidden = YES;
        return;
    }
    NSString *chat = LTChatID(self.page);
    NSString *account = LTChatAccount();
    if (!chat || ![chat isEqual:self.chat] || (account != self.account && ![account isEqual:self.account])) {
        [self reset];
        self.chat = chat;
        self.account = account;
    }
    if (!LTNeedsChatLock(settings, chat)) {
        self.hidden = YES;
        return;
    }
    NSArray *key = LTChatSessionKey(account, chat);
    if (key && !self.away && !self.inactive && !self.granted && !self.attempt) {
        self.granted = LTChatGraceValid(departures[key], NSProcessInfo.processInfo.systemUptime, LTChatDelay(settings));
        [departures removeObjectForKey:key];
    }
    self.hidden = self.granted && !self.away && !self.inactive;
    if (self.hidden) return;
    if (self.superview.subviews.lastObject != self) [self.superview bringSubviewToFront:self];
    [self.superview endEditing:YES];
}

- (void)unlock {
    if (self.attempt || self.inactive || self.away || !self.window.isKeyWindow) return;
    NSString *chat = LTChatID(self.page);
    NSString *account = LTChatAccount();
    if (!LTChatSessionMatches(account, chat, self.account, self.chat)) {
        [self refresh];
        self.message.text = LTTitle(@"Чат ещё загружается. Повторите попытку.", @"Chat is loading. Try again.");
        return;
    }
    LAContext *context = [LAContext new];
    NSString *issue = LTAuthenticationIssue(context);
    if (issue) { self.message.text = issue; return; }
    self.attempt = context;
    self.button.enabled = NO;
    __weak LTChatGuard *weakGuard = self;
    [context evaluatePolicy:LAPolicyDeviceOwnerAuthentication localizedReason:LTTitle(@"Открыть чат", @"Open chat")
        reply:^(BOOL success, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                LTChatGuard *guard = weakGuard;
                if (guard.attempt != context) return;
                guard.attempt = nil;
                guard.button.enabled = YES;
                NSString *current = LTChatAccount();
                if (!success || guard.away || !guard.window ||
                    !LTChatSessionMatches(account, chat, current, LTChatID(guard.page)) ||
                    guard.window.windowScene.activationState == UISceneActivationStateBackground) {
                    guard.message.text = error.localizedDescription ?: LTTitle(@"Повторите попытку.", @"Try again.");
                    return;
                }
                guard.granted = YES;
                [guard refresh];
            });
        }];
}
@end

static void update(UIViewController *page, BOOL entering) {
    UIView *view = page.viewIfLoaded;
    if (!view) return;
    LTChatGuard *cover = objc_getAssociatedObject(page, &coverKey);
    if (!cover) {
        cover = [[LTChatGuard alloc] initWithFrame:view.bounds];
        cover.hidden = YES;
        cover.page = page;
        [cover reset];
        objc_setAssociatedObject(page, &coverKey, cover, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [guards addObject:cover];
    }
    if (entering) {
        cover.away = NO;
        cover.inactive = view.window && view.window.windowScene.activationState != UISceneActivationStateForegroundActive;
    }
    if (cover.superview != view) [view addSubview:cover];
    if (!CGRectEqualToRect(cover.frame, view.bounds)) cover.frame = view.bounds;
    [cover refresh];
}

static BOOL installRoom(void) {
    NSString *name = @"AWEIMMessageBaseViewController";
    Class cls = NSClassFromString(name);
    SEL enter = @selector(viewWillAppear:), leave = @selector(viewWillDisappear:);
    Method start = LTMethod(cls, enter, "v20@0:8B16"), end = LTMethod(cls, leave, "v20@0:8B16");
    if (!start || !end || !LTMethod(cls, NSSelectorFromString(@"conversation"), "@16@0:8") ||
        !LTMethod(NSClassFromString(@"AWEIMMessageConversation"), NSSelectorFromString(@"conversationID"), "@16@0:8")) return NO;
    IMP show = method_getImplementation(start), hide = method_getImplementation(end);
    class_replaceMethod(cls, enter, imp_implementationWithBlock(^(UIViewController *page, BOOL animated) {
        update(page, YES);
        ((void(*)(id,SEL,BOOL))show)(page, enter, animated);
        update(page, YES);
    }), method_getTypeEncoding(start));
    class_replaceMethod(cls, leave, imp_implementationWithBlock(^(UIViewController *page, BOOL animated) {
        LTChatGuard *cover = objc_getAssociatedObject(page, &coverKey);
        cover.away = YES;
        [cover leave];
        [cover refresh];
        ((void(*)(id,SEL,BOOL))hide)(page, leave, animated);
    }), method_getTypeEncoding(end));
    LTAfter(name, @"viewDidLayoutSubviews", ^(id page) { update(page, NO); });
    LTAfter(name, @"conversationDidUpdate", ^(id page) { update(page, NO); });
    LTAfter(name, @"updatedMockConversationToRealConversation", ^(id page) { update(page, NO); });
    return YES;
}

UIViewController *LTCurrentUnlockedChat(void) {
    if (!NSThread.isMainThread) return nil;
    UIViewController *found = nil;
    for (LTChatGuard *guard in guards.allObjects) {
        if (guard.away || guard.inactive || !guard.window.isKeyWindow ||
            guard.window.windowScene.activationState != UISceneActivationStateForegroundActive) continue;
        [guard refresh];
        if (!guard.hidden) continue;
        if (found) return nil;
        found = guard.page;
    }
    return found;
}

UIViewController *LTVisibleChatPage(NSString *identifier) {
    if (![identifier isKindOfClass:NSString.class] || !identifier.length) return nil;
    UIViewController *page = LTCurrentUnlockedChat();
    return !page.presentedViewController && [identifier isEqual:LTChatID(page)] ? page : nil;
}

static void resetSessions(void) {
    [departures removeAllObjects];
    for (LTChatGuard *guard in guards.allObjects) {
        [guard reset];
        [guard refresh];
    }
}

typedef void (^LTNoticeCompletion)(NSError *);

static BOOL protectScheduledMessages(void) {
    Class center = NSClassFromString(@"UNUserNotificationCenter");
    Class requestClass = NSClassFromString(@"UNNotificationRequest");
    SEL add = @selector(addNotificationRequest:withCompletionHandler:);
    Method method = LTMethod(center, add, "v32@0:8@16@?24");
    if (!method || !requestClass) return NO;
    void (*original)(id, SEL, UNNotificationRequest *, LTNoticeCompletion) = (void *)method_getImplementation(method);
    class_replaceMethod(center, add, imp_implementationWithBlock(^(id owner, UNNotificationRequest *request,
                                                                  LTNoticeCompletion completion) {
        NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
        UNNotificationContent *content = request.content;
        if (LTMaskLocalChat([prefs dictionaryForKey:LTChatKey], content.userInfo, content.threadIdentifier)) {
            UNMutableNotificationContent *masked = [content mutableCopy];
            masked.title = @"";
            masked.subtitle = @"";
            masked.body = LTTitle(@"Новое сообщение", @"New message");
            masked.attachments = @[];
            request = [requestClass requestWithIdentifier:request.identifier content:masked trigger:request.trigger];
            LTRecord(@"chat.localPreview", 1);
        }
        original(owner, add, request, completion);
    }), method_getTypeEncoding(method));
    return YES;
}

static void enableLocalMaskIfNeeded(void) {
    static BOOL installed;
    if (installed) return;
    NSDictionary *locks = [NSUserDefaults.standardUserDefaults dictionaryForKey:LTChatKey];
    if (![locks[@"enabled"] boolValue] || ![locks[@"discreet"] boolValue]) return;
    installed = protectScheduledMessages();
    LTRecord(@"chat.localPreview", installed ? 0 : -1);
}

void LTInstallChatLocks(void) {
    guards = NSHashTable.weakObjectsHashTable;
    departures = [NSMutableDictionary dictionary];
    BOOL rooms = installRoom();
    enableLocalMaskIfNeeded();
    BOOL previews = LTMaskChatPreview(NSClassFromString(@"AWEIMInAppPushMessageModel"), NSUserDefaults.standardUserDefaults);
    BOOL text = LTMaskChatText(NSClassFromString(@"AWEIMChatModel"), NSUserDefaults.standardUserDefaults);
    LTRecord(@"chat.previewText", text ? 0 : -1);
    LTRecord(@"chat.lock", rooms ? 0 : -1);
    LTRecord(@"chat.preview", previews ? 0 : -1);
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    // Login/logout can reuse the same controller and account id before another
    // layout pass. Invalidate the grace window and pending authentication now.
    for (NSString *event in @[@"didFinishLogin", @"didFinishLogout"]) {
        LTAfter(@"TTKInboxWidgetViewController", event, ^(id owner) {
            if (NSThread.isMainThread) resetSessions();
            else dispatch_async(dispatch_get_main_queue(), ^{ resetSessions(); });
        });
    }
    [center addObserverForName:@"LTChangeChatLocks" object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        UIViewController *page = nil;
        for (LTChatGuard *guard in guards.allObjects) {
            if (guard.away || !guard.window.isKeyWindow) continue;
            if (page) { page = nil; break; }
            page = guard.page;
        }
        LTShowChatSettings(page, rooms, previews || text);
    }];
    [center addObserverForName:@"LTChatLocksChanged" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { enableLocalMaskIfNeeded(); resetSessions(); }];
    for (NSString *event in @[UISceneWillDeactivateNotification,
                              UISceneDidEnterBackgroundNotification, UISceneDidActivateNotification]) {
        [center addObserverForName:event object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            for (LTChatGuard *guard in guards.allObjects) {
                if (guard.window.windowScene != note.object) continue;
                guard.inactive = ![event isEqual:UISceneDidActivateNotification];
                if ([event isEqual:UISceneDidEnterBackgroundNotification]) [guard leave];
                [guard refresh];
            }
        }];
    }
}
