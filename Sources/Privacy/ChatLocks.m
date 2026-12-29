#import "../Runtime.h"
#import "ChatAccess.h"
#import <LocalAuthentication/LocalAuthentication.h>

extern NSString *LTAuthenticationIssue(LAContext *context);
extern void LTShowChatSettings(UIViewController *page, BOOL available, BOOL previews);

static char coverKey;
static NSHashTable *guards;
static NSMutableDictionary<NSString *, NSNumber *> *departures;

@interface LTChatGuard : UIView
@property(nonatomic, weak) UIViewController *page;
@property(nonatomic, copy) NSString *chat;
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
    if (self.granted && self.chat && LTChatDelay([NSUserDefaults.standardUserDefaults dictionaryForKey:LTChatKey])) {
        if (departures.count >= 48) [departures removeAllObjects];
        departures[self.chat] = @(NSProcessInfo.processInfo.systemUptime);
    }
    [self reset];
}

- (void)refresh {
    NSDictionary *settings = [NSUserDefaults.standardUserDefaults dictionaryForKey:LTChatKey];
    if (![settings[@"enabled"] boolValue]) {
        self.chat = nil;
        self.hidden = YES;
        return;
    }
    NSString *chat = LTChatID(self.page);
    if (!chat || ![chat isEqual:self.chat]) {
        [self reset];
        self.chat = chat;
    }
    if (!LTNeedsChatLock(settings, chat)) {
        self.hidden = YES;
        return;
    }
    if (chat && !self.away && !self.inactive && !self.granted && !self.attempt) {
        self.granted = LTChatGraceValid(departures[chat], NSProcessInfo.processInfo.systemUptime, LTChatDelay(settings));
        [departures removeObjectForKey:chat];
    }
    BOOL wasHidden = self.hidden;
    self.hidden = self.granted && !self.away && !self.inactive;
    if (self.hidden) return;
    if (self.superview.subviews.lastObject != self) [self.superview bringSubviewToFront:self];
    if (wasHidden) [self.superview endEditing:YES];
}

- (void)unlock {
    if (self.attempt || self.inactive || self.away || !self.window.isKeyWindow) return;
    NSString *chat = LTChatID(self.page);
    if (!chat || ![chat isEqual:self.chat]) {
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
                if (!success || guard.away || !guard.window || ![chat isEqual:LTChatID(guard.page)] ||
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
    return YES;
}

UIViewController *LTCurrentUnlockedChat(void) {
    UIViewController *found = nil;
    for (LTChatGuard *guard in guards.allObjects) {
        if (guard.away || guard.inactive || !guard.hidden || !guard.window.isKeyWindow ||
            guard.window.windowScene.activationState != UISceneActivationStateForegroundActive) continue;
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

void LTInstallChatLocks(void) {
    guards = NSHashTable.weakObjectsHashTable;
    departures = [NSMutableDictionary dictionary];
    BOOL rooms = installRoom();
    BOOL previews = LTMaskChatPreview(NSClassFromString(@"AWEIMInAppPushMessageModel"), NSUserDefaults.standardUserDefaults);
    LTRecord(@"chat.lock", rooms ? 0 : -1);
    LTRecord(@"chat.preview", previews ? 0 : -1);
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:@"LTChangeChatLocks" object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        UIViewController *page = nil;
        for (LTChatGuard *guard in guards.allObjects) {
            if (guard.away || !guard.window.isKeyWindow) continue;
            if (page) { page = nil; break; }
            page = guard.page;
        }
        LTShowChatSettings(page, rooms, previews);
    }];
    for (NSString *event in @[@"LTChatLocksChanged", UISceneWillDeactivateNotification,
                              UISceneDidEnterBackgroundNotification, UISceneDidActivateNotification]) {
        [center addObserverForName:event object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            BOOL changed = [event isEqual:@"LTChatLocksChanged"];
            if (changed) [departures removeAllObjects];
            for (LTChatGuard *guard in guards.allObjects) {
                if (changed) [guard reset];
                else if (guard.window.windowScene != note.object) continue;
                else {
                    guard.inactive = ![event isEqual:UISceneDidActivateNotification];
                    if ([event isEqual:UISceneDidEnterBackgroundNotification]) [guard leave];
                }
                [guard refresh];
            }
        }];
    }
}
