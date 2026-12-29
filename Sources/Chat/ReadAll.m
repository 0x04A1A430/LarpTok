#import "../Runtime.h"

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

static BOOL finishRequest(UIButton *button, NSObject *request) {
    if (!button || objc_getAssociatedObject(button, &requestKey) != request) return NO;
    objc_setAssociatedObject(button, &requestKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    button.enabled = YES;
    return YES;
}

static void askReadAll(UIButton *button) {
    if (!LTEnabled(@"chat.readAll") || !button.enabled || !button.window.isKeyWindow) return;
    UIViewController *top = LTTopController(button.window);
    if (![button isDescendantOfView:top.viewIfLoaded] || [top isKindOfClass:UIAlertController.class]) return;
    NSUInteger generation = accountGeneration;
    UIWindow *window = button.window;
    id manager = notifications(), service = LTObject(manager, @"countService"), flow = conversations();
    SEL sel = NSSelectorFromString(@"markAllReadWithCompletion:");
    Method method = LTMethod(object_getClass(flow), sel, "v24@0:8@?16");
    if (!service || !method) {
        result(button, LTTitle(@"Команда недоступна для текущего аккаунта.", @"Read all is unavailable for this account."));
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:LTTitle(@"Прочитать всё?", @"Mark all as read?")
        message:LTTitle(@"Отметить все чаты и загруженные уведомления прочитанными? Отправители могут это увидеть.",
                        @"Mark all chats and loaded notifications as read? Senders may see read receipts.")
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Прочитать всё", @"Mark all as read")
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            if (!LTEnabled(@"chat.readAll") || !button.enabled || button.window != window || !window.isKeyWindow) return;
            if (generation != accountGeneration || manager != notifications() ||
                service != LTObject(manager, @"countService") || flow != conversations()) {
                LTRecord(@"chat.readAll.contextChanged", 1);
                return;
            }
            button.enabled = NO;
            LTRecord(@"chat.readAll", 1);
            NSObject *request = [NSObject new];
            objc_setAssociatedObject(button, &requestKey, request, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            BOOL complete = processNotices(manager, service, NO);
            // TTKIMFlowConversationListFlow declares an NSError-only completion.
            __weak UIButton *weakButton = button;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 15 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                UIButton *sender = weakButton;
                if (finishRequest(sender, request) && generation == accountGeneration)
                    result(sender, LTTitle(@"Нет ответа от чатов. Проверьте непрочитанные сообщения.",
                                           @"Chats did not respond. Check your unread messages."));
            });
            void (^completion)(NSError *) = ^(NSError *error) {
                // Scheduled notice updates can reach local counters after the chat callback.
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, error ? 0 : NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                    UIButton *sender = weakButton;
                    if (!finishRequest(sender, request) || generation != accountGeneration ||
                        manager != notifications() || service != LTObject(manager, @"countService")) return;
                    if (error || !complete || !processNotices(manager, service, YES)) {
                        NSString *message = error ?
                            LTTitle(@"Не удалось отметить все сообщения. Часть уведомлений могла измениться.",
                                    @"Could not mark all messages. Some notifications may have changed.") :
                            LTTitle(@"Чаты прочитаны. Не удалось подтвердить, что все уведомления прочитаны.",
                                    @"Chats marked as read. Could not confirm that all notifications were read.");
                        result(sender, message);
                    } else {
                        LTRecord(@"chat.readAll.confirmedLocally", 1);
                        if (sender.window.isKeyWindow && !sender.hidden)
                            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                LTTitle(@"Чаты и уведомления прочитаны.", @"Chats and notifications marked as read."));
                    }
                });
            };
            ((void (*)(id, SEL, void (^)(NSError *)))method_getImplementation(method))(flow, sel, completion);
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
                button.enabled = YES;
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
