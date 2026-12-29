// UIKit harness for device checks when the Swift toolchain is unavailable.
#import "../Sources/Runtime.h"

static NSMutableDictionary<NSString *, NSNumber *> *counts;

void LTRecord(NSString *key, NSInteger delta) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!counts) counts = [NSMutableDictionary dictionary];
        counts[key] = @(delta < 0 ? -1 : MAX(0, counts[key].integerValue) + delta);
    });
}

void LTFeedReport(NSInteger examined, NSInteger hidden) {
    LTRecord(@"feed.checked", examined);
    LTRecord(@"feed.hidden", hidden);
}

@interface LTDevicePanel : UITableViewController
@property(nonatomic, copy) NSArray *groups;
@property(nonatomic, copy) NSArray *headings;
@end

@implementation LTDevicePanel
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"LarpTok · Device";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePanel)];
    self.headings = @[@"Интерфейс", @"Лента", @"Плеер", @"Скрыть", @"Подтверждать", @"Вкладки",
                      @"Чаты", @"Комментарии", @"Истории", @"Оформление", @"Меню поста и загрузки", @"Liquid Glass · iOS 26", @"Проверка"];
    self.groups = @[
        @[@[@"current", @"Текущий пост", @"post"], @[@"profile", @"Информация о профиле", @"profile"],
          @[@"profile.copy", @"Удержать био для копирования"], @[@"profile.save", @"Удержать аватар для сохранения"],
          @[@"profile.background", @"Скачать фон в просмотре профиля"],
          @[@"privacy.appLock", @"Блокировка TikTok", @"lock"],
          @[@"menuEditor", @"Настроить меню загрузок", @"menuEditor"],
          @[@"panelEditor", @"Настроить панель «Поделиться»", @"panelEditor"],
          @[@"font", @"Шрифт приложения", @"font"], @[@"glass.enabled", @"Плавающая панель"]],
        @[@[@"budget", @"Дневной лимит", @"budget"],
          @[@"feed.enabled", @"Включить фильтры"],
          @[@"feed.photos", @"Скрыть фото"], @[@"feed.live", @"Скрыть эфиры"],
          @[@"feed.ai", @"Скрыть ИИ"], @[@"feed.ads", @"Скрыть рекламу"],
          @[@"feed.reposts", @"Скрыть репосты"], @[@"feed.words", @"Слова", @"list"],
          @[@"feed.authors", @"Авторы", @"list"], @[@"feed.sounds", @"ID звуков", @"list"],
          @[@"feed.countries", @"Коды стран", @"list"], @[@"feed.onlySelected", @"Только эти страны"],
          @[@"feed.views", @"Мин. просмотров", @"number"], @[@"feed.likes", @"Мин. лайков", @"number"],
          @[@"feed.minSeconds", @"Мин. секунд", @"number"], @[@"feed.maxSeconds", @"Макс. секунд", @"number"],
          @[@"feed.from", @"Дата с", @"date"], @[@"feed.until", @"Дата по", @"date"]],
        @[@[@"player.enabled", @"Своя скорость"], @[@"player.rate", @"Скорость", @"rate"],
          @[@"player.alwaysPip", @"Сохранять включённый PiP"], @[@"player.autoPip", @"Авто-PiP при сворачивании"],
          @[@"player.background", @"Фоновое аудио"],
          @[@"player.remember", @"Запоминать скорость"], @[@"player.end", @"После ролика", @"end"],
          @[@"player.speed3x", @"3,0× в меню долгого нажатия"],
          @[@"player.doubleTap", @"Отключить двойной тап"], @[@"player.swipe", @"Отключить горизонтальные свайпы в ленте"]],
        LTHideOptions, LTConfirmOptions, LTTabsOptions,
        LTChatOptions, LTCommentsOptions,
        [LTStoryOptions arrayByAddingObject:@[@"story.ring", @"Цвет непросмотренных историй", @"ring"]],
        LTDisplayOptions, LTMediaOptions,
        [@[@[@"glass.overrideAreas", @"Настроить Liquid Glass"]] arrayByAddingObjectsFromArray:LTGlassOptions],
        @[@[@"updates", @"API и обновления", @"updates"], @[@"report", @"Показать диагностику", @"report"]]
    ];
}

- (void)closePanel { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.groups.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self.groups[section] count];
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.headings[section];
}
- (void)changed:(UISwitch *)sender {
    NSString *key = sender.accessibilityIdentifier;
    [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:[@"larptok." stringByAppendingString:key]];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center postNotificationName:@"LTOptionChanged" object:key];
    if ([key hasPrefix:@"glass."]) [center postNotificationName:@"LarpTokGlassChanged" object:nil];
    if ([key isEqual:@"player.enabled"]) [center postNotificationName:@"LTPlayerChanged" object:nil];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    NSArray *row = self.groups[path.section][path.row];
    cell.textLabel.text = row[1];
    if (row.count == 2) {
        UISwitch *toggle = [UISwitch new];
        toggle.accessibilityIdentifier = row[0];
        toggle.on = LTEnabled(row[0]);
        [toggle addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.detailTextLabel.text = [self display:row];
    }
    return cell;
}
- (NSDateFormatter *)formatter {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyy-MM-dd";
    return formatter;
}
- (NSString *)display:(NSArray *)row {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:[@"larptok." stringByAppendingString:row[0]]];
    if ([row[2] isEqual:@"end"]) return @[@"Обычно", @"Пауза", @"Следующий"][MIN(2, [value unsignedIntegerValue])];
    if ([row[2] isEqual:@"ring"]) return @[@"Оригинал", @"Розовый", @"Бирюзовый", @"Фиолетовый", @"Оранжевый", @"Зелёный"][MIN(5, [value unsignedIntegerValue])];
    if ([row[2] isEqual:@"date"] && [value doubleValue] > 0) {
        return [self.formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:[value doubleValue]]];
    }
    if ([row[2] isEqual:@"rate"] && !value) return @"1";
    return [[value description] stringByReplacingOccurrencesOfString:@"\n" withString:@", "];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    NSArray *row = self.groups[path.section][path.row];
    if (row.count == 2) return;
    NSString *kind = row[2], *key = [@"larptok." stringByAppendingString:row[0]];
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    if ([kind isEqual:@"lock"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTChangeLock" object:nil];
        return;
    }
    if ([kind isEqual:@"menuEditor"] || [kind isEqual:@"panelEditor"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTMenuEditor"
            object:[kind isEqual:@"panelEditor"] ? @"panel" : nil];
        return;
    }
    if ([kind isEqual:@"font"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTFont" object:nil];
        return;
    }
    if ([kind isEqual:@"updates"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTUpdates" object:nil];
        return;
    }
    if ([kind isEqual:@"profile"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTProfileInfo" object:nil];
        return;
    }
    if ([kind isEqual:@"budget"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTLimitSettings" object:self];
        return;
    }
    if ([kind isEqual:@"post"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTCurrentPost" object:nil];
        return;
    }
    if ([kind isEqual:@"ring"]) {
        [prefs setInteger:([prefs integerForKey:key] + 1) % 6 forKey:key];
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTOptionChanged" object:@"story.ring"];
        [tableView reloadData];
        return;
    }
    if ([kind isEqual:@"end"]) {
        [prefs setInteger:([prefs integerForKey:key] + 1) % 3 forKey:key];
        [tableView reloadData];
        return;
    }
    NSString *hint = @{@"date":@"ГГГГ-ММ-ДД", @"rate":@"0.5 – 3.0", @"list":@"Через запятую"}[kind];
    BOOL report = [kind isEqual:@"report"];
    if (report) {
        NSMutableArray *lines = [NSMutableArray arrayWithObject:@"−1 нет метода · 0 нет вызовов"];
        for (NSString *name in [counts.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            [lines addObject:[NSString stringWithFormat:@"%@  %@", name, counts[name]]];
        }
        hint = [lines componentsJoinedByString:@"\n"];
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:row[1] message:hint
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Закрыть" style:UIAlertActionStyleCancel handler:nil]];
    if (report) {
        [alert addAction:[UIAlertAction actionWithTitle:@"Скопировать" style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *action) { UIPasteboard.generalPasteboard.string = hint; }]];
    } else {
        [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
            field.text = [self display:row];
            field.autocorrectionType = UITextAutocorrectionTypeNo;
            if ([kind isEqual:@"number"]) field.keyboardType = UIKeyboardTypeNumberPad;
        }];
        UITextField *field = alert.textFields.firstObject;
        [alert addAction:[UIAlertAction actionWithTitle:@"Сохранить" style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *action) {
                NSString *input = field.text;
                id value = nil;
                if ([kind isEqual:@"list"]) {
                    NSMutableOrderedSet *terms = [NSMutableOrderedSet orderedSet];
                    for (NSString *s in [input componentsSeparatedByString:@","]) {
                        NSString *term = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                        if (term.length) [terms addObject:term];
                    }
                    value = [terms.array componentsJoinedByString:@"\n"];
                } else if ([kind isEqual:@"date"]) {
                    NSDate *date = [self.formatter dateFromString:input];
                    if (date || !input.length) value = @(date.timeIntervalSince1970);
                } else {
                    NSScanner *scanner = [NSScanner scannerWithString:[input stringByReplacingOccurrencesOfString:@"," withString:@"."]];
                    double number = 0;
                    if ([kind isEqual:@"rate"]) {
                        if ([scanner scanDouble:&number] && scanner.isAtEnd && number >= 0.5 && number <= 3) value = @(number);
                    } else {
                        NSInteger count = 0;
                        if (!input.length || ([scanner scanInteger:&count] && scanner.isAtEnd && count >= 0)) value = @(count);
                    }
                }
                if (!value) {
                    UIAlertController *error = [UIAlertController alertControllerWithTitle:@"Проверьте значение"
                        message:hint preferredStyle:UIAlertControllerStyleAlert];
                    [error addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
                    [self presentViewController:error animated:YES completion:nil];
                    return;
                }
                [prefs setObject:value forKey:key];
                if ([kind isEqual:@"rate"]) [NSNotificationCenter.defaultCenter postNotificationName:@"LTPlayerChanged" object:nil];
                [tableView reloadData];
            }]];
    }
    [self presentViewController:alert animated:YES completion:nil];
}
@end

void LTPresentMenu(UIWindow *window) {
    UIViewController *top = window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if (!window.isKeyWindow || [top isKindOfClass:UIAlertController.class] ||
        [top isKindOfClass:LTDevicePanel.class] ||
        ([top isKindOfClass:UINavigationController.class] &&
         [((UINavigationController *)top).topViewController isKindOfClass:LTDevicePanel.class])) return;
    LTDevicePanel *panel = [[LTDevicePanel alloc] initWithStyle:UITableViewStyleInsetGrouped];
    [top presentViewController:[[UINavigationController alloc] initWithRootViewController:panel]
        animated:YES completion:nil];
}
