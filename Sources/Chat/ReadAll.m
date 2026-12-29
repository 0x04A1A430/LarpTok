#import "../Runtime.h"
#import "ReadAll.h"

static char buttonKey, requestKey;
static NSUInteger accountGeneration;

static NSInteger number(id model, NSString *field) {
    SEL sel = NSSelectorFromString(field);
    Method method = LTMethod(object_getClass(model), sel, "q16@0:8");
    return method ? ((NSInteger (*)(id, SEL))method_getImplementation(method))(model, sel) : -1;
}

static id notifications(void) {
    id manager = LTObject(NSClassFromString(@"TTKNoticeUnreadCountManager"), @"sharedInstance");
    if (!LTMethod(object_getClass(manager), NSSelectorFromString(@"isInLogout"), "B16@0:8") ||
        LTFlag(manager, @"isInLogout")) return nil;
    return manager;
}

static id conversations(void) {
    return LTObject(LTObject(NSClassFromString(@"TTKIMFlowProvider"), @"sharedInstance"), @"conversationListFlow");
}

// Use each native unread model's own identifier. Never assume a numeric group means "all".
static BOOL processNotices(id manager, id service, BOOL verifyOnly) {
    BOOL complete = YES;
    for (NSString *field in @[@"countModelDict", @"entranceCountModelDict"]) {
        BOOL entrance = [field isEqual:@"entranceCountModelDict"];
        SEL action = NSSelectorFromString(entrance ? @"markReadEntranceID:subEntranceKey:" : @"markReadNotice:");
        Method method = LTMethod(object_getClass(manager), action, entrance ? "v32@0:8q16@24" : "v24@0:8q16");
        Class model = NSClassFromString(entrance ? @"TTKInboxEntranceUnreadCountModel" : @"TTKNoticeUnreadCountModel");
        id entries = LTObject(service, field);
        if (!method || !model || ![entries isKindOfClass:NSDictionary.class]) { complete = NO; continue; }
        // Native read operations can change the dictionaries while they run.
        for (id item in [entries allValues]) {
            if (![item isKindOfClass:model]) { complete = NO; continue; }
            NSInteger count = number(item, @"count");
            if (!count) continue;
            if (verifyOnly) return NO;
            NSInteger identifier = number(item, entrance ? @"entranceID" : @"group");
            if (count < 0 || identifier < 0) { complete = NO; continue; }
            IMP imp = method_getImplementation(method);
            if (entrance) {
                id sub = LTObject(item, @"subEntranceKey");
                if (sub && ![sub isKindOfClass:NSString.class]) { complete = NO; continue; }
                ((void (*)(id, SEL, NSInteger, id))imp)(manager, action, identifier, sub);
            } else {
                ((void (*)(id, SEL, NSInteger))imp)(manager, action, identifier);
            }
        }
    }
    return complete;
}

static void result(UIButton *button, NSString *message) {
    LTRecord(@"chat.readAll.error", 1);
    if (!button.window.isKeyWindow) return;
    UIViewController *top = LTTopController(button.window);
    if (![button isDescendantOfView:top.viewIfLoaded] || [top isKindOfClass:UIAlertController.class]) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"LarpTok" message:message
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:alert animated:YES completion:nil];
}

static void working(UIButton *button, BOOL busy) {
    UIButtonConfiguration *style = button.configuration ?: UIButtonConfiguration.plainButtonConfiguration;
    style.showsActivityIndicator = busy;
    style.image = busy ? nil : [UIImage systemImageNamed:@"checkmark.circle"];
    button.configuration = style;
    button.enabled = !busy;
    button.accessibilityValue = busy ? LTTitle(@"Обновление…", @"Updating…") : nil;
}

static BOOL finishRequest(UIButton *button, NSObject *request) {
    if (!button || objc_getAssociatedObject(button, &requestKey) != request) return NO;
    objc_setAssociatedObject(button, &requestKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    working(button, NO);
    return YES;
}

static NSString *currentAccount(void) {
    id value = LTObject(LTObject(NSClassFromString(@"AWEUser"), @"currentUser"), @"userID");
    return [value isKindOfClass:NSString.class] && [value length] && ![value isEqual:@"0"] ? [value copy] : nil;
}

static void refreshNotices(id manager, id service, void (^done)(BOOL)) {
    SEL sel = NSSelectorFromString(@"fetchInteractNotification:isLongConnectionRequest:");
    Method fetch = LTMethod(object_getClass(manager), sel, "v28@0:8@?16B24");
    double before = LTNoticeTime(service);
    if (!fetch || !isfinite(before)) { done(NO); return; }
    // The manager adapts the service's context callback to a no-argument
    // block. Its invocation by itself says nothing about network success.
    dispatch_block_t callback = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            done(LTNoticeUpdated(before, LTNoticeTime(service)));
        });
    };
    ((void (*)(id, SEL, dispatch_block_t, _Bool))method_getImplementation(fetch))(manager, sel, callback, 0);
}

static void askReadAll(UIButton *button) {
    if (!LTEnabled(@"chat.readAll") || !button.enabled || !button.window.isKeyWindow) return;
    UIViewController *top = LTTopController(button.window);
    if (![button isDescendantOfView:top.viewIfLoaded] || [top isKindOfClass:UIAlertController.class]) return;
    NSUInteger generation = accountGeneration;
    NSString *account = currentAccount();
    UIWindow *window = button.window;
    id manager = notifications(), service = LTObject(manager, @"countService"), flow = conversations();
    SEL sel = NSSelectorFromString(@"markAllReadWithCompletion:");
    Method method = LTMethod(object_getClass(flow), sel, "v24@0:8@?16");
    if (!service || !method || !account) {
        result(button, LTTitle(@"Команда недоступна для текущего аккаунта.", @"Read all is unavailable for this account."));
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:LTTitle(@"Прочитать всё?", @"Mark all as read?")
        message:LTTitle(@"Обновить уведомления и отметить их и все чаты прочитанными? Отправители могут это увидеть.",
                        @"Refresh notifications and mark them and all chats as read? Senders may see read receipts.")
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Прочитать всё", @"Mark all as read")
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            if (!LTEnabled(@"chat.readAll") || !button.enabled || button.window != window || !window.isKeyWindow) return;
            if (generation != accountGeneration || ![account isEqual:currentAccount()] || manager != notifications() ||
                service != LTObject(manager, @"countService") || flow != conversations()) {
                LTRecord(@"chat.readAll.contextChanged", 1);
                return;
            }
            working(button, YES);
            LTRecord(@"chat.readAll", 1);
            NSObject *request = [NSObject new];
            objc_setAssociatedObject(button, &requestKey, request, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            __block LTReadStage stage = LTReadLoading;
            __weak UIButton *weakButton = button;
            BOOL (^advance)(LTReadStage) = ^BOOL(LTReadStage expected) {
                UIButton *sender = weakButton;
                if (!sender || objc_getAssociatedObject(sender, &requestKey) != request || stage != expected) return NO;
                BOOL active = generation == accountGeneration && [account isEqual:currentAccount()] &&
                    manager == notifications() && service == LTObject(manager, @"countService") && flow == conversations() &&
                    LTEnabled(@"chat.readAll") && !sender.hidden && sender.window == window && window.isKeyWindow &&
                    window.windowScene.activationState == UISceneActivationStateForegroundActive;
                if (LTAdvanceRead(&stage, expected, active)) return YES;
                if (finishRequest(sender, request)) LTRecord(@"chat.readAll.contextChanged", 1);
                return NO;
            };
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 25 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                UIButton *sender = weakButton;
                if (finishRequest(sender, request) && generation == accountGeneration && [account isEqual:currentAccount()])
                    result(sender, LTTitle(@"Время ожидания истекло. Проверьте чаты и уведомления.",
                                           @"Timed out. Check your chats and notifications."));
            });
            refreshNotices(manager, service, ^(BOOL updated) {
                if (!advance(LTReadLoading)) return;
                BOOL complete = processNotices(manager, service, NO);
                void (^completion)(NSError *) = ^(NSError *error) {
                    // Give scheduled read operations time to update, including
                    // services whose server clock only advances once a second.
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, error ? 0 : 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                        if (!advance(LTReadMarking)) return;
                        if (error || !complete) {
                            finishRequest(weakButton, request);
                            result(weakButton, error ?
                                LTTitle(@"Не удалось отметить все чаты. Проверьте сообщения.", @"Could not mark every chat. Check your messages.") :
                                LTTitle(@"Чаты прочитаны. Часть уведомлений недоступна.", @"Chats marked as read. Some notifications were unavailable."));
                            return;
                        }
                        refreshNotices(manager, service, ^(BOOL fresh) {
                            if (!advance(LTReadChecking)) return;
                            UIButton *sender = weakButton;
                            finishRequest(sender, request);
                            if (!processNotices(manager, service, YES)) {
                                result(sender, LTTitle(@"Чаты прочитаны. Остались непрочитанные уведомления.",
                                                       @"Chats marked as read. Some notifications are unread."));
                                return;
                            }
                            if (!fresh) {
                                LTRecord(@"chat.readAll.unverified", 1);
                                result(sender, LTTitle(@"Чаты прочитаны. Не удалось обновить счётчики уведомлений.",
                                                       @"Chats marked as read. Notification counts could not be refreshed."));
                                return;
                            }
                            LTRecord(@"chat.readAll.refreshed", 1);
                            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                LTTitle(@"Чаты и уведомления прочитаны.", @"Chats and notifications marked as read."));
                        });
                    });
                };
                if (!updated) LTRecord(@"chat.readAll.unverified", 1);
                ((void (*)(id, SEL, void (^)(NSError *)))method_getImplementation(method))(flow, sel, completion);
            });
        }]];
    [top presentViewController:alert animated:YES completion:nil];
}

static void update(UIViewController *owner) {
    UIView *view = owner.viewIfLoaded;
    if (!view) return;
    UIButton *button = objc_getAssociatedObject(view, &buttonKey);
    if (!LTEnabled(@"chat.readAll")) { button.hidden = YES; return; }
    if (!button) {
        UIAction *open = [UIAction actionWithHandler:^(UIAction *action) { askReadAll(action.sender); }];
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:open];
        [button setImage:[UIImage systemImageNamed:@"checkmark.circle"] forState:UIControlStateNormal];
        button.tintColor = UIColor.labelColor;
        button.backgroundColor = UIColor.secondarySystemBackgroundColor;
        button.layer.cornerRadius = 22;
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [view addSubview:button];
        UILayoutGuide *safe = view.safeAreaLayoutGuide;
        [NSLayoutConstraint activateConstraints:@[
            [button.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
            [button.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12],
            [button.widthAnchor constraintEqualToConstant:44],
            [button.heightAnchor constraintEqualToConstant:44]
        ]];
        objc_setAssociatedObject(view, &buttonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    button.hidden = NO;
    button.accessibilityLabel = LTTitle(@"Прочитать всё", @"Mark all as read");
}

void LTInstallReadAll(void) {
    NSString *name = @"TTKInboxWidgetViewController";
    Class cls = NSClassFromString(name);
    SEL sel = @selector(viewDidAppear:);
    Method method = LTMethod(cls, sel, "v20@0:8B16");
    LTRecord(@"chat.readAll", method ? 0 : -1);
    if (!method) return;
    for (NSString *event in @[@"didFinishLogout", @"didFinishLogin"]) {
        LTAfter(name, event, ^(UIViewController *owner) {
            accountGeneration++;
            UIButton *button = objc_getAssociatedObject(owner.viewIfLoaded, &buttonKey);
            if (button) {
                objc_setAssociatedObject(button, &requestKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                working(button, NO);
            }
        });
    }
    __block __weak UIViewController *page;
    void (*original)(id, SEL, BOOL) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIViewController *owner, BOOL animated) {
        original(owner, sel, animated);
        page = owner;
        update(owner);
    }), method_getTypeEncoding(method));
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"chat.readAll"]) update(page);
        }];
}
