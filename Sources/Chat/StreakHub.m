#import "../Runtime.h"
#import "StreakWindow.h"

// Keep chat titles in this process only. The persistent reminder ledger stores deadlines separately.
static NSString *currentAccount;
static NSMutableDictionary *entries;

static void selectAccount(NSString *account) {
    if (![currentAccount isEqual:account]) {
        currentAccount = account.copy;
        entries = [NSMutableDictionary dictionary];
    }
}

void LTUpdateStreakHub(NSString *account, NSString *chat, NSString *title, NSTimeInterval end) {
    selectAccount(account);
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    for (NSString *identifier in entries.allKeys)
        if ([entries[identifier][@"end"] doubleValue] <= now) [entries removeObjectForKey:identifier];
    if (!end || LTNeedsChatLock([NSUserDefaults.standardUserDefaults dictionaryForKey:LTChatKey], chat)) {
        [entries removeObjectForKey:chat];
        return;
    }
    if (![title isKindOfClass:NSString.class] || !title.length)
        title = LTTitle(@"Чат без названия", @"Untitled chat");
    entries[chat] = @{@"title": title.copy, @"end": @(end), @"chat": chat.copy};
}

@interface LTStreakHubController : UITableViewController
@property(nonatomic, strong) UISegmentedControl *filter;
@property(nonatomic, copy) NSArray *rows;
@property(nonatomic, copy) NSDictionary *muted;
@property(nonatomic, copy) NSString *account;
@property(nonatomic, copy) NSString *customText;
@property(nonatomic, strong) NSTimer *timer;
@end

@implementation LTStreakHubController
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)refresh {
    NSString *account = LTStreakAccount();
    if (![self.account isEqual:account]) {
        self.account = account;
        self.customText = nil;
        [self.presentedViewController dismissViewControllerAnimated:NO completion:nil];
    }
    selectAccount(account);
    NSTimeInterval periods[] = {86400, 10800, 3600};
    NSInteger index = self.filter.selectedSegmentIndex;
    NSTimeInterval limit = periods[index >= 0 && index < 3 ? index : 0];
    NSDictionary *locks = [NSUserDefaults.standardUserDefaults dictionaryForKey:LTChatKey];
    if (!LTEnabled(@"chat.streakReminder")) [entries removeAllObjects];
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    self.muted = account ? LTStreakLedger(NSUserDefaults.standardUserDefaults, LTStreakMuteKey(account), now) : nil;
    self.rows = LTActiveStreaks(entries, locks, now, limit);
    self.navigationItem.leftBarButtonItem.enabled = self.rows.count > 0;
    self.title = [NSString stringWithFormat:LTTitle(@"Серии · %lu", @"Streaks · %lu"), (unsigned long)self.rows.count];
    [self.tableView reloadData];
}

- (void)bulk {
    [self refresh];
    if (!self.rows.count) return;
    NSArray *rows = self.rows;
    NSString *account = self.account;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Напоминания", @"Reminders")
        message:LTTitle(@"Для текущего списка до конца срока каждой серии.", @"For the current list until each deadline.")
        preferredStyle:UIAlertControllerStyleAlert];
    for (NSNumber *mute in @[@YES, @NO]) {
        NSString *title = mute.boolValue ? LTTitle(@"Отключить все", @"Mute all") : LTTitle(@"Включить все", @"Unmute all");
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self refresh];
            if (![account isEqual:self.account]) return;
            NSMutableArray *live = rows.mutableCopy;
            [live filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id row, NSDictionary *bindings) {
                return [self.rows containsObject:row];
            }]];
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
    [self.filter addTarget:self action:@selector(refresh) forControlEvents:UIControlEventValueChanged];
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 56)];
    self.filter.frame = CGRectInset(header.bounds, 16, 10);
    self.filter.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:self.filter];
    self.tableView.tableHeaderView = header;
    [self refresh];
    __weak LTStreakHubController *weak = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:15 repeats:YES block:^(NSTimer *timer) { [weak refresh]; }];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(onBackground:)
        name:UIApplicationDidEnterBackgroundNotification object:nil];
}

- (void)onBackground:(NSNotification *)note {
    self.rows = @[];
    [self.tableView reloadData];
    [self.navigationController dismissViewControllerAnimated:NO completion:nil];
}

- (void)dealloc { [_timer invalidate]; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.rows.count; }

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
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
    cell.detailTextLabel.textColor = date.timeIntervalSinceNow <= 3600 ? UIColor.systemRedColor : UIColor.secondaryLabelColor;
    if (self.muted[row[@"chat"]]) {
        cell.detailTextLabel.text = [cell.detailTextLabel.text stringByAppendingString:LTTitle(@" · Без напоминаний", @" · Muted")];
        cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    }
    cell.detailTextLabel.numberOfLines = 0;
    return cell;
}

- (void)copyText:(NSString *)text entry:(NSDictionary *)entry account:(NSString *)account {
    [self refresh];
    if (![account isEqual:self.account] || ![self.rows containsObject:entry] || !text.length) return;
    UIPasteboard.generalPasteboard.string = text;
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
        message:LTTitle(@"Выберите текст для копирования", @"Choose a message to copy") preferredStyle:UIAlertControllerStyleAlert];
    [sheet addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = LTTitle(@"Свой текст", @"Custom message");
        field.text = self.customText;
    }];
    __weak UIAlertController *weakSheet = sheet;
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Скопировать свой текст", @"Copy my message")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            NSString *text = [weakSheet.textFields.firstObject.text stringByTrimmingCharactersInSet:
                NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (!text.length || ![account isEqual:LTStreakAccount()]) return;
            self.customText = text;
            [self copyText:text entry:entry account:account];
        }]];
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
    [top presentViewController:[[UINavigationController alloc] initWithRootViewController:hub] animated:YES completion:nil];
}
