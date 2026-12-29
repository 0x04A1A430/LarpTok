#import "../Runtime.h"
#import "Receipts.h"

extern UIViewController *LTCurrentUnlockedChat(void);
extern UIViewController *LTVisibleChatPage(NSString *identifier);
static NSString *const permitKey = @"larptok.read.explicitComponent";

static NSString *accountKey(void) {
    return LTReadKey(LTObject(LTObject(NSClassFromString(@"AWEUser"), @"currentUser"), @"userID"));
}

static LTReadPolicy policy(NSString *chat) {
    NSString *key = accountKey();
    if (!key) return LTReadDefault;
    return LTReadMode([NSUserDefaults.standardUserDefaults dictionaryForKey:key], chat);
}

static void markAfterReply(id component, id message) {
    if (!NSThread.isMainThread || !LTFlag(component, @"p_isMainChatBodyOnScreen")) return;
    NSString *chat = LTChatID(component);
    if (policy(chat) != LTReadOnReply || !LTVisibleChatPage(chat) ||
        !LTSuccessfulReply(message, chat, NSDate.date.timeIntervalSince1970)) return;
    NSString *identifier = LTObject(message, @"messageID");
    if (![identifier isKindOfClass:NSString.class] || !identifier.length) return;
    static char lastMessage;
    if ([identifier isEqual:objc_getAssociatedObject(component, &lastMessage)]) return;
    SEL mark = NSSelectorFromString(@"p_markMessageReadIfMainChatTabActive");
    Method method = LTMethod(object_getClass(component), mark, "v16@0:8");
    if (!method) return;
    objc_setAssociatedObject(component, &lastMessage, identifier, OBJC_ASSOCIATION_COPY_NONATOMIC);
    // Allow only this component's synchronous native read action. Never override TikTok's own veto.
    NSMutableDictionary *thread = NSThread.currentThread.threadDictionary;
    id prior = thread[permitKey];
    thread[permitKey] = component;
    @try {
        ((void (*)(id, SEL))method_getImplementation(method))(component, mark);
        LTRecord(@"chat.replyReadRequested", 1);
    } @finally {
        if (prior) thread[permitKey] = prior;
        else [thread removeObjectForKey:permitKey];
    }
}

static NSString *modeName(LTReadPolicy mode) {
    if (mode == LTReadOnReply) return LTTitle(@"После ответа", @"After replying");
    if (mode == LTReadDefer) return LTTitle(@"Отложить", @"Defer");
    return LTTitle(@"Как в TikTok", @"App default");
}

static void configure(BOOL available, BOOL reply) {
    UIViewController *top = LTTopController(nil);
    if (!top.viewIfLoaded.window.isKeyWindow || [top isKindOfClass:UIAlertController.class]) return;
    NSString *key = accountKey();
    NSString *chat = LTChatID(LTCurrentUnlockedChat());
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSDictionary *settings = key ? [prefs dictionaryForKey:key] : nil;
    NSString *info = LTTitle(@"Настройка действует на этом устройстве. Другие устройства и «Прочитать всё» могут отправить отметку.",
                              @"This setting is local. Other devices and Mark All as Read may send receipts.");
    if (!key || !available) info = LTTitle(@"Недоступно для текущего аккаунта или версии TikTok.", @"Unavailable for this account or app version.");
    else {
        NSString *current = chat ? modeName(LTReadMode(settings, chat)) : LTTitle(@"Откройте меню из чата", @"Open settings in a chat");
        info = [NSString stringWithFormat:LTTitle(@"По умолчанию · %@\nЭтот чат · %@\n\n%@", @"Default · %@\nThis chat · %@\n\n%@"),
            modeName(LTReadMode(settings, nil)), current, info];
    }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Отметки о прочтении", @"Read receipts")
        message:info preferredStyle:UIAlertControllerStyleActionSheet];
    if (key && available) {
        for (NSInteger local = 0; local <= (chat ? 1 : 0); local++) {
            for (NSInteger mode = local ? -1 : 0; mode <= (reply ? 2 : 1); mode++) {
                NSString *scope = local ? LTTitle(@"Этот чат", @"This chat") : LTTitle(@"По умолчанию", @"Default");
                NSString *label = mode < 0 ? LTTitle(@"Сбросить правило", @"Clear override") : modeName(mode);
                [sheet addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@ · %@", scope, label]
                    style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                        if (![key isEqual:accountKey()] || (local && ![chat isEqual:LTChatID(LTCurrentUnlockedChat())])) return;
                        NSMutableDictionary *updated = [[prefs dictionaryForKey:key] mutableCopy] ?: [NSMutableDictionary dictionary];
                        if (local) {
                            NSMutableDictionary *rules = [updated[@"rules"] isKindOfClass:NSDictionary.class] ?
                                [updated[@"rules"] mutableCopy] : [NSMutableDictionary dictionary];
                            if (mode < 0) [rules removeObjectForKey:chat];
                            else rules[chat] = @(mode);
                            updated[@"rules"] = rules;
                        } else updated[@"default"] = @(mode);
                        [prefs setObject:updated forKey:key];
                    }]];
            }
        }
    }
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Закрыть", @"Close") style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = top.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds), CGRectGetMidY(top.view.bounds), 1, 1);
    [top presentViewController:sheet animated:YES completion:nil];
}

void LTInstallReceipts(void) {
    Class cls = NSClassFromString(@"AWEIMMessageReadComponent");
    SEL veto = NSSelectorFromString(@"p_shouldSuppressReadMarking");
    Method base = LTMethod(cls, veto, "B16@0:8");
    SEL receive = NSSelectorFromString(@"messageListComponent:didReceiveNewMessage:");
    Method incoming = LTMethod(cls, receive, "v32@0:8@16@24");
    BOOL reply = base && incoming && LTMethod(cls, NSSelectorFromString(@"p_markMessageReadIfMainChatTabActive"), "v16@0:8");
    LTRecord(@"chat.readPolicy", base ? 0 : -1);
    if (base) {
        IMP prior = method_getImplementation(base);
        class_replaceMethod(cls, veto, imp_implementationWithBlock(^_Bool(id component) {
            if (((_Bool (*)(id, SEL))prior)(component, veto)) return 1;
            if (NSThread.currentThread.threadDictionary[permitKey] == component) return 0;
            return policy(LTChatID(component)) != LTReadDefault;
        }), method_getTypeEncoding(base));
    }
    if (reply) {
        IMP prior = method_getImplementation(incoming);
        class_replaceMethod(cls, receive, imp_implementationWithBlock(^(id component, id list, id message) {
            ((void (*)(id, SEL, id, id))prior)(component, receive, list, message);
            markAfterReply(component, message);
        }), method_getTypeEncoding(incoming));
    }
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTReadSettings" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { configure(base != NULL, reply); }];
}
