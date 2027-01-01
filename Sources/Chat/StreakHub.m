#import "../Runtime.h"
#import "StreakAuto.h"

// Keep chat titles in this process only. The persistent reminder ledger stores deadlines separately.
static NSString *currentAccount;
static NSMutableDictionary *entries;

extern void LTStreakScanInbox(void);

static void selectAccount(NSString *account) {
    if (![currentAccount isEqual:account]) {
        currentAccount = account.copy;
        entries = LTLoadStreakEntries(NSUserDefaults.standardUserDefaults, currentAccount,
                                      NSDate.date.timeIntervalSince1970);
    }
}

NSMutableDictionary *LTStreakEntries(NSString *account) {
    selectAccount(account);
    return entries;
}

void LTStreakClearSavedEntries(void) {
    if (currentAccount.length) LTSaveStreakEntries(NSUserDefaults.standardUserDefaults, currentAccount, @{});
}

@interface LTStreakHubController : UITableViewController
@property(nonatomic, strong) UISegmentedControl *filter;
@property(nonatomic, strong) UIButton *templateButton;
@property(nonatomic, copy) NSArray *rows;
@property(nonatomic, copy) NSDictionary *muted;
@property(nonatomic, copy) NSString *account;
@property(nonatomic, strong) NSTimer *timer;
@end

@implementation LTStreakHubController
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (NSString *)templateKey {
    return [@"larptok.streak.template." stringByAppendingString:self.account];
}

- (NSString *)filterKey {
    return [@"larptok.streak.filter." stringByAppendingString:self.account];
}

- (void)changeFilter {
    if ([self.account isEqual:LTStreakAccount()])
        [NSUserDefaults.standardUserDefaults setInteger:self.filter.selectedSegmentIndex forKey:self.filterKey];
    [self refresh];
}

- (void)editTemplate {
    NSString *account = self.account;
    [self refresh];
    if (![account isEqual:self.account]) return;
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSString *key = self.templateKey;
    NSString *prior = [prefs stringForKey:key];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Мой шаблон", @"My template")
        message:LTTitle(@"Сохранится на устройстве для этого аккаунта. Отправка вручную.",
                        @"Saved on this device for this account. You send it manually.")
        preferredStyle:UIAlertControllerStyleAlert];
    [sheet addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = LTTitle(@"Текст сообщения", @"Message text");
        field.text = prior;
    }];
    __weak UIAlertController *weakSheet = sheet;
    UIAlertAction *save = [UIAlertAction actionWithTitle:LTTitle(@"Сохранить", @"Save")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            NSString *value = LTStreakText(weakSheet.textFields.firstObject.text);
            if (value.length && [account isEqual:LTStreakAccount()]) [prefs setObject:value forKey:key];
        }];
    save.enabled = LTStreakText(prior).length > 0;
    [sheet.textFields.firstObject addAction:[UIAction actionWithHandler:^(UIAction *action) {
        save.enabled = LTStreakText(weakSheet.textFields.firstObject.text).length > 0;
    }] forControlEvents:UIControlEventEditingChanged];
    [sheet addAction:save];
    if (prior.length) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Удалить шаблон", @"Delete template")
            style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
                if ([account isEqual:LTStreakAccount()]) [prefs removeObjectForKey:key];
            }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)refresh {
    NSString *account = LTStreakAccount();
    if (self.account != account && ![self.account isEqual:account]) {
        self.account = account;
        NSInteger saved = account ? [NSUserDefaults.standardUserDefaults integerForKey:self.filterKey] : 0;
        self.filter.selectedSegmentIndex = saved >= 0 && saved < 3 ? saved : 0;
        [self.presentedViewController dismissViewControllerAnimated:NO completion:nil];
    }
    self.templateButton.enabled = account.length > 0;
    self.filter.enabled = account.length > 0;
    selectAccount(account);
    NSTimeInterval periods[] = {86400, 10800, 3600};
    NSInteger index = self.filter.selectedSegmentIndex;
    NSTimeInterval limit = periods[index >= 0 && index < 3 ? index : 0];
    NSDictionary *locks = [NSUserDefaults.standardUserDefaults dictionaryForKey:LTChatKey];
    BOOL automatic = LTEnabled(@"chat.streakAuto");
    if (!LTEnabled(@"chat.streakReminder") && !automatic) [entries removeAllObjects];
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    if (account.length) LTStreakScanInbox();
    LTPruneStreaks(entries, locks, now);
    if (account.length) LTSaveStreakEntries(NSUserDefaults.standardUserDefaults, account, entries);
    self.muted = account ? LTStreakLedger(NSUserDefaults.standardUserDefaults, LTStreakMuteKey(account), now) : nil;
    NSArray *rows = LTStreakRows(entries, locks, now, limit, self.rows, automatic);
    BOOL configured = account && [NSUserDefaults.standardUserDefaults dictionaryForKey:LTStreakRulesKey(account)].count;
    self.navigationItem.leftBarButtonItem.enabled = rows.count > 0 || configured;
    if (rows == self.rows && rows.count) {
        NSArray *visible = self.tableView.indexPathsForVisibleRows;
        if (visible.count) [self.tableView reconfigureRowsAtIndexPaths:visible];
        return;
    }
    self.rows = rows;
    self.title = [NSString stringWithFormat:LTTitle(@"Серии · %lu", @"Streaks · %lu"), (unsigned long)self.rows.count];
    [self.tableView reloadData];
}

- (void)bulk {
    [self refresh];
    if (!self.account.length) return;
    NSArray *rows = self.rows;
    NSString *account = self.account;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Напоминания", @"Reminders")
        message:LTTitle(@"Для текущего списка до конца срока каждой серии.", @"For the current list until each deadline.")
        preferredStyle:UIAlertControllerStyleAlert];
    if ([NSUserDefaults.standardUserDefaults dictionaryForKey:LTStreakRulesKey(account)].count) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Выключить все автопродления", @"Disable all auto-renewals")
            style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
                if (![account isEqual:LTStreakAccount()]) return;
                [NSUserDefaults.standardUserDefaults removeObjectForKey:LTStreakRulesKey(account)];
                [self.tableView reloadData];
                [self refresh];
            }]];
    }
    for (NSNumber *mute in rows.count ? @[@YES, @NO] : @[]) {
        NSString *title = mute.boolValue ? LTTitle(@"Отключить все", @"Mute all") : LTTitle(@"Включить все", @"Unmute all");
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self refresh];
            if (![account isEqual:self.account]) return;
            NSArray *live = LTCurrentStreakRows(rows, self.rows);
            LTStreakMute(NSUserDefaults.standardUserDefaults, account, live, mute.boolValue, NSDate.date.timeIntervalSince1970);
            [self refresh];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:LTTitle(@"Все", @"All")
        style:UIBarButtonItemStylePlain target:self action:@selector(bulk)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(close)];
    self.filter = [[UISegmentedControl alloc] initWithItems:@[LTTitle(@"Все", @"All"), LTTitle(@"До 3 ч", @"Within 3h"),
                                                              LTTitle(@"До 1 ч", @"Within 1h")]];
    self.filter.selectedSegmentIndex = 0;
    [self.filter addTarget:self action:@selector(changeFilter) forControlEvents:UIControlEventValueChanged];
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 94)];
    self.filter.frame = CGRectMake(16, 10, header.bounds.size.width - 32, 36);
    self.filter.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:self.filter];
    self.templateButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.templateButton.frame = CGRectMake(16, 48, header.bounds.size.width - 32, 44);
    self.templateButton.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.templateButton setTitle:LTTitle(@"Мой шаблон", @"My template") forState:UIControlStateNormal];
    [self.templateButton addTarget:self action:@selector(editTemplate) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:self.templateButton];
    self.tableView.tableHeaderView = header;
    [self refresh];
    __weak LTStreakHubController *weak = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:15 repeats:YES block:^(NSTimer *timer) { [weak refresh]; }];
    self.timer.tolerance = 1;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onBackground:)
        name:UIApplicationDidEnterBackgroundNotification object:nil];
    for (NSString *event in @[@"LTChatLocksChanged", @"LTStreakSessionReset"])
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onBackground:) name:event object:nil];
}

- (void)onBackground:(NSNotification *)note {
    [self.timer invalidate];
    self.rows = @[];
    [self.tableView reloadData];
    [self.navigationController.presentingViewController dismissViewControllerAnimated:NO completion:nil];
}

- (void)dealloc { [_timer invalidate]; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.rows.count; }

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (LTEnabled(@"chat.streakAuto"))
        return LTTitle(@"Выберите «Все» и заново откройте нужную личную переписку с активной серией. Вернитесь сюда и нажмите на чат. Автопродление работает в приложении само: одна отправка за окно серии, без повторов при входе в чат. Может понадобиться ответ собеседника.",
                       @"Select All, reopen a direct chat with an active streak, then return here and tap that chat. Auto-renewal sends automatically while the app is active: once per streak window, no repeat on chat re-entry. Your contact may also need to reply.");
    if (!LTEnabled(@"chat.streakReminder"))
        return LTTitle(@"Включите напоминания об истекающих сериях в настройках чатов.",
                       @"Enable streak reminders in chat settings.");
    if (!currentAccount) return LTTitle(@"Аккаунт недоступен.", @"Account unavailable.");
    return LTTitle(@"Здесь видны напоминания из открытых за этот запуск чатов. Закрытые паролем чаты скрыты. Нажмите на серию, чтобы скопировать шаблон. Отправьте его вручную.",
                   @"Reminders from chats opened this session. Locked chats are hidden. Tap a streak to copy a template and send it manually.");
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"streak"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"streak"];
    NSDictionary *row = self.rows[path.row];
    cell.textLabel.text = row[@"title"];
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:[row[@"end"] doubleValue]];
    NSString *time = [NSDateFormatter localizedStringFromDate:date dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
    cell.detailTextLabel.text = [NSString stringWithFormat:LTTitle(@"До %@", @"Until %@"), time];
    NSTimeInterval remaining = date.timeIntervalSinceNow;
    if (remaining <= 3600) {
        NSInteger minutes = MAX(1, (NSInteger)ceil(remaining / 60));
        cell.detailTextLabel.text = [cell.detailTextLabel.text stringByAppendingFormat:
            LTTitle(@" · Осталось %ld мин", @" · %ld min left"), (long)minutes];
    }
    cell.detailTextLabel.textColor = remaining <= 3600 ? UIColor.systemRedColor : UIColor.secondaryLabelColor;
    if (self.muted[row[@"chat"]]) {
        cell.detailTextLabel.text = [cell.detailTextLabel.text stringByAppendingString:LTTitle(@" · Без напоминаний", @" · Muted")];
        cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    }
    if (LTEnabled(@"chat.streakAuto") && LTStreakRule(NSUserDefaults.standardUserDefaults, self.account, row[@"chat"], row[@"peer"]))
        cell.detailTextLabel.text = [cell.detailTextLabel.text stringByAppendingString:LTTitle(@" · Автопродление", @" · Auto-renew")];
    cell.detailTextLabel.numberOfLines = 0;
    return cell;
}

- (void)editRenewal:(NSDictionary *)entry account:(NSString *)account {
    [self refresh];
    if (![account isEqual:self.account] || ![self.rows containsObject:entry] || !LTEnabled(@"chat.streakAuto")) return;
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSString *chat = entry[@"chat"], *peer = entry[@"peer"];
    NSDictionary *rule = LTStreakRule(prefs, account, chat, peer);
    NSString *body = LTTitle(@"Этот текст будет автоматически отправлен в этот чат в период напоминания, пока приложение открыто. До 120 знаков. Одна отправка за окно серии, без повторов при входе в чат.",
                             @"This text will be sent automatically to this chat during its reminder window while the app is active. Up to 120 characters. One send per streak window, no repeat on chat re-entry.");
    NSString *recipient = [NSString stringWithFormat:@"%@ · ID %@", entry[@"title"], peer];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:recipient message:body
        preferredStyle:UIAlertControllerStyleAlert];
    [sheet addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = LTTitle(@"Текст сообщения", @"Message text");
        field.text = rule[@"text"] ?: [prefs stringForKey:self.templateKey] ?: @"🔥";
    }];
    __weak UIAlertController *weakSheet = sheet;
    void (^apply)(NSString *) = ^(NSString *text) {
        [self refresh];
        if (![account isEqual:self.account] || ![self.rows containsObject:entry] || !LTEnabled(@"chat.streakAuto")) return;
        if (LTSetStreakRule(prefs, account, chat, peer, text)) [self refresh];
    };
    NSString *title = rule ? LTTitle(@"Сохранить текст", @"Save text") : LTTitle(@"Включить для этого чата", @"Enable for this chat");
    UIAlertAction *save = [UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *text = LTStreakMessage(weakSheet.textFields.firstObject.text);
        if (text) apply(text);
    }];
    save.enabled = LTStreakMessage(sheet.textFields.firstObject.text) != nil;
    [sheet.textFields.firstObject addAction:[UIAction actionWithHandler:^(UIAction *action) {
        save.enabled = LTStreakMessage(weakSheet.textFields.firstObject.text) != nil;
    }] forControlEvents:UIControlEventEditingChanged];
    [sheet addAction:save];
    if (rule) [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Выключить", @"Disable")
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) { apply(nil); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)copyText:(NSString *)text entry:(NSDictionary *)entry account:(NSString *)account {
    [self refresh];
    if (![account isEqual:self.account] || ![self.rows containsObject:entry] || !text.length) return;
    [UIPasteboard.generalPasteboard setItems:@[@{@"public.utf8-plain-text": text}]
        options:@{UIPasteboardOptionLocalOnly: @YES,
                  UIPasteboardOptionExpirationDate: [NSDate dateWithTimeIntervalSinceNow:120]}];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
        LTTitle(@"Скопировано на 2 минуты", @"Copied for 2 minutes"));
    [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (path.row >= self.rows.count) return;
    NSDictionary *entry = self.rows[path.row];
    NSString *account = self.account;
    [self refresh];
    if (![account isEqual:self.account] || ![self.rows containsObject:entry]) return;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:entry[@"title"]
        message:LTTitle(@"Текст скопируется на 2 минуты. Правки здесь разовые.",
                        @"Copied for 2 minutes. Edits here apply once.") preferredStyle:UIAlertControllerStyleAlert];
    [sheet addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = LTTitle(@"Свой текст", @"Custom message");
        field.text = [NSUserDefaults.standardUserDefaults stringForKey:self.templateKey];
    }];
    __weak UIAlertController *weakSheet = sheet;
    if (LTEnabled(@"chat.streakAuto") && [entry[@"peer"] length]) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Автопродление огонька", @"Auto-renew streak")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                [self editRenewal:entry account:account];
            }]];
    }
    UIAlertAction *copy = [UIAlertAction actionWithTitle:LTTitle(@"Скопировать свой текст", @"Copy my message")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            NSString *text = LTStreakText(weakSheet.textFields.firstObject.text);
            if (!text.length || ![account isEqual:LTStreakAccount()]) return;
            [self copyText:text entry:entry account:account];
        }];
    copy.enabled = LTStreakText(sheet.textFields.firstObject.text).length > 0;
    [sheet.textFields.firstObject addAction:[UIAction actionWithHandler:^(UIAction *action) {
        copy.enabled = LTStreakText(weakSheet.textFields.firstObject.text).length > 0;
    }] forControlEvents:UIControlEventEditingChanged];
    [sheet addAction:copy];
    for (NSString *text in @[LTTitle(@"Привет! Как дела?", @"Hey! How are you?"),
                            LTTitle(@"Продлим серию?", @"Keep our streak going?"),
                            LTTitle(@"Не забудь про нашу серию!", @"Remember our streak!")]) {
        [sheet addAction:[UIAlertAction actionWithTitle:text style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self copyText:text entry:entry account:account];
        }]];
    }
    BOOL mute = !self.muted[entry[@"chat"]];
    NSString *toggle = mute ? LTTitle(@"Отключить до конца срока", @"Mute until deadline") :
                              LTTitle(@"Вернуть напоминания", @"Unmute reminders");
    [sheet addAction:[UIAlertAction actionWithTitle:toggle style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self refresh];
        if (![account isEqual:self.account] || ![self.rows containsObject:entry]) return;
        LTStreakMute(NSUserDefaults.standardUserDefaults, account, @[entry], mute, NSDate.date.timeIntervalSince1970);
        [self refresh];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}
@end

void LTShowStreakHub(void) {
    UIViewController *top = LTTopController(nil);
    if (!top.viewIfLoaded.window.isKeyWindow || [top isKindOfClass:UIAlertController.class]) return;
    LTStreakHubController *hub = [[LTStreakHubController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    [top presentViewController:LTMenuNavigation(hub, NO) animated:YES completion:nil];
}
