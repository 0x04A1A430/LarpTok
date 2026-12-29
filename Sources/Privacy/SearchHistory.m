#import "../Runtime.h"
#import "SearchHistory.h"

static NSTimer *historyTimer;

static id historyManager(void) {
    return LTObject(NSClassFromString(@"TTKSearchHistoryManager"), @"sharedManager");
}

static void schedule(BOOL active) {
    [historyTimer invalidate];
    historyTimer = nil;
    if (!active || ![NSUserDefaults.standardUserDefaults objectForKey:LTHistorySetting]) return;
    historyTimer = [NSTimer timerWithTimeInterval:60 repeats:YES block:^(NSTimer *timer) {
        if (timer != historyTimer || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
        if (LTClearLocalHistory(historyManager(), NSUserDefaults.standardUserDefaults))
            LTRecord(@"privacy.historyRequested", 1);
    }];
    [NSRunLoop.mainRunLoop addTimer:historyTimer forMode:NSRunLoopCommonModes];
}

static void changeHistory(void) {
    UIViewController *top = LTTopController(nil);
    if (!top.viewIfLoaded.window.isKeyWindow || [top isKindOfClass:UIAlertController.class]) return;
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSString *account = LTHistoryAccount(historyManager());
    id saved = [prefs objectForKey:LTHistorySetting];
    NSString *message;
    if (saved) {
        message = [saved isEqual:account]
            ? LTTitle(@"Включено для этого аккаунта. Локальная история поиска очищается раз в минуту, пока TikTok открыт.",
                      @"On for this account. Local search history is cleared every minute while TikTok is active.")
            : LTTitle(@"Включено для другого аккаунта. Здесь история не очищается.",
                      @"On for another account. Search history here is unaffected.");
    } else if (account) {
        message = LTTitle(@"Каждые 60 секунд в активном приложении локальная история поиска этого аккаунта будет удаляться без возможности восстановления.",
                          @"Every 60 seconds while the app is active, this account’s local search history will be permanently cleared.");
    } else {
        message = LTTitle(@"История текущего аккаунта недоступна. Войдите в TikTok и откройте поиск.",
                          @"Account history unavailable. Sign in to TikTok and open Search.");
    }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Автоочистка истории поиска", @"Auto-clear search history")
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Закрыть", @"Close") style:UIAlertActionStyleCancel handler:nil]];
    if (saved) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Выключить", @"Turn off") style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *action) {
                [prefs removeObjectForKey:LTHistorySetting];
                schedule(NO);
            }]];
    } else if (account) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Включить", @"Turn on") style:UIAlertActionStyleDestructive
            handler:^(UIAlertAction *action) {
                if (![account isEqual:LTHistoryAccount(historyManager())]) {
                    LTRecord(@"privacy.historyAccountChanged", 1);
                    return;
                }
                [prefs setObject:account forKey:LTHistorySetting];
                schedule(UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
            }]];
    }
    [top presentViewController:sheet animated:YES completion:nil];
}

void LTInstallSearchHistory(void) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:@"LTChangeSearchHistory" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { changeHistory(); }];
    [center addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { schedule(YES); }];
    [center addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { schedule(NO); }];
    schedule(UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
}
