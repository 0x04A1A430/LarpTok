#import "../Runtime.h"
#import "ChatAccess.h"
#import <LocalAuthentication/LocalAuthentication.h>

extern NSString *LTAuthenticationIssue(LAContext *context);
static LAContext *pending;

static void notice(NSString *message) {
    UIViewController *top = LTTopController(nil);
    if (!top || [top isKindOfClass:UIAlertController.class]) return;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"LarpTok" message:message
        preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:sheet animated:YES completion:nil];
}

static void change(NSDictionary *patch, UIViewController *page, NSString *chat) {
    if (pending) return;
    NSString *account = LTChatAccount();
    LAContext *context = [LAContext new];
    NSString *issue = LTAuthenticationIssue(context);
    if (issue) { notice(issue); return; }
    pending = context;
    [context evaluatePolicy:LAPolicyDeviceOwnerAuthentication
        localizedReason:LTTitle(@"Изменить защиту чатов", @"Change chat protection") reply:^(BOOL success, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (pending != context) return;
                pending = nil;
                if (!success || UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) return;
                NSString *current = LTChatAccount();
                if ((account != current && ![account isEqual:current]) ||
                    (chat && (!page.viewIfLoaded.window || ![chat isEqual:LTChatID(page)]))) {
                    notice(LTTitle(@"Чат изменился. Настройки не сохранены.", @"Chat changed. Settings not saved."));
                    return;
                }
                NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
                NSMutableDictionary *settings = [[prefs dictionaryForKey:LTChatKey] mutableCopy] ?: [NSMutableDictionary dictionary];
                [settings addEntriesFromDictionary:patch];
                [prefs setObject:settings forKey:LTChatKey];
                [NSNotificationCenter.defaultCenter postNotificationName:@"LTChatLocksChanged" object:nil];
            });
        }];
}

void LTShowChatSettings(UIViewController *page, BOOL available, BOOL previews) {
    if (pending) return;
    NSDictionary *settings = [NSUserDefaults.standardUserDefaults dictionaryForKey:LTChatKey];
    BOOL enabled = [settings[@"enabled"] boolValue], selected = [settings[@"selected"] boolValue];
    if (!available && !enabled) {
        notice(LTTitle(@"Защита чатов недоступна в этой версии.", @"Chat protection is unavailable in this version."));
        return;
    }
    NSArray *entries = LTSelectedChats(settings);
    NSString *chat = LTChatID(page);
    NSString *status = !available ? LTTitle(@"Модуль недоступен", @"Unavailable") :
        !enabled ? LTTitle(@"Выключено", @"Off") : selected ?
        [NSString stringWithFormat:LTTitle(@"Выбранные чаты (%lu)", @"Selected chats (%lu)"), (unsigned long)entries.count] :
        LTTitle(@"Все чаты", @"All chats");
    NSString *hint = LTTitle(@"Скрытие действует внутри TikTok и для новых локальных уведомлений с распознанным чатом. Для push выберите в iOS «Показ миниатюр» → «Никогда». Это затронет весь TikTok.",
                             @"Hides previews in TikTok and newly scheduled local alerts with an identified chat. For remote pushes, set Show Previews to Never in iOS. This affects all TikTok notifications.");
    if (!chat) hint = [hint stringByAppendingString:LTTitle(@" Для выбора откройте меню внутри чата.",
                                                            @" To select a chat, open this menu in it.")];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Защита чатов", @"Chat locks")
        message:[NSString stringWithFormat:@"%@\n\n%@", status, hint] preferredStyle:UIAlertControllerStyleAlert];
    void (^add)(NSString *, NSDictionary *) = ^(NSString *title, NSDictionary *patch) {
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            BOOL perChat = patch[@"entries"] != nil;
            change(patch, perChat ? page : nil, perChat ? chat : nil);
        }]];
    };
    if (available && (!enabled || selected))
        add(LTTitle(@"Защитить все чаты", @"Lock all chats"), @{@"enabled": @YES, @"selected": @NO});
    if (available && (!enabled || !selected) && entries.count)
        add(LTTitle(@"Только ранее выбранные", @"Only previous selection"), @{@"enabled": @YES, @"selected": @YES});
    if (available && chat && enabled && !selected && !entries.count)
        add(LTTitle(@"Защищать только этот чат", @"Lock only this chat"), @{@"entries": @[chat], @"selected": @YES});
    if (available && chat && (!enabled || selected)) {
        NSMutableArray *next = [entries mutableCopy];
        if (enabled && [next containsObject:chat]) {
            [next removeObject:chat];
            add(LTTitle(@"Снять защиту этого чата", @"Unlock this chat"), @{@"entries": next, @"enabled": @(next.count > 0)});
        } else if (![next containsObject:chat]) {
            [next addObject:chat];
            add(LTTitle(@"Добавить в выбранные и защитить", @"Add to selection and lock"),
                @{@"entries": next, @"enabled": @YES, @"selected": @YES});
        }
    }
    if (enabled && available) {
        NSInteger delay = LTChatDelay(settings);
        NSString *name = delay == 0 ? LTTitle(@"Сразу", @"Immediately") : delay == 60 ?
            LTTitle(@"1 мин", @"1 min") : LTTitle(@"5 мин", @"5 min");
        NSString *next = delay == 0 ? LTTitle(@"1 мин", @"1 min") : delay == 60 ?
            LTTitle(@"5 мин", @"5 min") : LTTitle(@"Сразу", @"Immediately");
        add([NSString stringWithFormat:LTTitle(@"Повторная блокировка · %@ → %@", @"Relock · %@ → %@"), name, next],
            @{@"delay": @(delay == 0 ? 60 : delay == 60 ? 300 : 0)});
        BOOL discreet = [settings[@"discreet"] boolValue];
        if (previews) add(discreet ? LTTitle(@"Вернуть превью во входящих и баннерах", @"Restore inbox and banner previews") :
            LTTitle(@"Скрыть превью во входящих и баннерах", @"Hide inbox and banner previews"), @{@"discreet": @(!discreet)});
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Уведомления в iOS", @"iOS notification settings")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                NSString *path = UIApplicationOpenSettingsURLString;
                if (@available(iOS 15.4, *)) path = UIApplicationOpenNotificationSettingsURLString;
                [UIApplication.sharedApplication openURL:[NSURL URLWithString:path] options:@{} completionHandler:^(BOOL ok) {
                    if (!ok) notice(LTTitle(@"Откройте настройки iOS → Уведомления → TikTok.",
                                            @"Open iOS Settings → Notifications → TikTok."));
                }];
            }]];
    }
    if (enabled) add(LTTitle(@"Выключить защиту", @"Disable chat locks"), @{@"enabled": @NO});
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Закрыть", @"Close") style:UIAlertActionStyleCancel handler:nil]];
    [LTTopController(nil) presentViewController:sheet animated:YES completion:nil];
}
