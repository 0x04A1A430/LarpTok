// UIKit harness for device checks when the Swift toolchain is unavailable.
#import "../Sources/Runtime.h"

static NSMutableDictionary<NSString *, NSNumber *> *counts;

void LTLocalRecord(NSString *name, NSInteger delta, NSString *kind) {
    NSString *key = [NSString stringWithFormat:@"[%@] %@", kind, name];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!counts) counts = [NSMutableDictionary dictionary];
        counts[key] = @(delta < 0 ? -1 : MAX(0, counts[key].integerValue) + delta);
    });
}

void LTFeedReport(NSInteger examined, NSInteger hidden) {
    // Both menu implementations receive these counters from the feed adapter.
    (void)examined;
    (void)hidden;
}

@interface LTDevicePanel : UITableViewController <UIColorPickerViewControllerDelegate, UISearchBarDelegate>
@property(nonatomic, copy) NSArray *groups;
@property(nonatomic, copy) NSArray *headings;
@property(nonatomic, copy) NSArray *categories;
@property(nonatomic, copy) NSArray *titles;
@property(nonatomic) BOOL directory;
@end

@implementation LTDevicePanel
- (void)applyAccent {
    NSString *accent = [NSUserDefaults.standardUserDefaults stringForKey:@"larptok.accent"] ?: @"default";
    NSDictionary *colors = @{@"violet": UIColor.systemPurpleColor, @"blue": UIColor.systemBlueColor,
                             @"coral": UIColor.systemPinkColor};
    UIColor *brand = [UIColor colorWithRed:254/255.0 green:44/255.0 blue:85/255.0 alpha:1];
    self.navigationController.view.tintColor = LTEnabled(@"show_all_settings") ? (colors[accent] ?: brand) : brand;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    [self applyAccent];
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.estimatedRowHeight = 56;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePanel)];
    if (self.groups) return;
    self.title = @"LarpTok";
    UISearchBar *search = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 56)];
    search.placeholder = @"Найти настройку";
    search.searchBarStyle = UISearchBarStyleMinimal;
    search.searchTextField.leftViewMode = UITextFieldViewModeNever;
    search.searchTextField.clearButtonMode = UITextFieldViewModeNever;
    search.delegate = self;
    self.tableView.tableHeaderView = search;
    self.headings = @[@"Интерфейс", @"Лента", @"Плеер", @"Скрыть", @"Подтверждать", @"Вкладки",
                      @"Чаты", @"Комментарии", @"Истории", @"Оформление", @"Меню поста и загрузки", @"Liquid Glass · iOS 26", @"Проверка", @"Эксперименты"];
    self.groups = @[
        @[@[@"current", @"Текущий пост", @"post"], @[@"profile", @"Информация о профиле", @"profile"],
          @[@"profile.copy", @"Удержать био для копирования"], @[@"profile.save", @"Удержать аватар для сохранения"],
          @[@"profile.info", @"Кнопка «Инфо» в профиле"],
          @[@"show_all_settings", @"Показать все разделы"],
          @[@"visitSettings", @"История просмотров профиля", @"visitSettings"],
          @[@"profilePreview", @"Предпросмотр профиля", @"profilePreview"],
          @[@"appearance.keyboard", @"Тёмная клавиатура в тёмной теме"],
          @[@"history", @"Автоочистка истории поиска", @"history"],
          @[@"profile.followSearch", @"Поиск по подписчикам и подпискам"],
          @[@"profile.enableBackground", @"Редактор фона профиля"],
          @[@"profile.background", @"Скачать фон в просмотре профиля"],
          @[@"privacy.appLock", @"Блокировка TikTok", @"lock"],
          @[@"menuEditor", @"Настроить меню загрузок", @"menuEditor"],
          @[@"panelEditor", @"Настроить панель «Поделиться»", @"panelEditor"],
          @[@"font", @"Свои шрифты", @"font"], @[@"glass.enabled", @"Плавающая панель"]],
        @[@[@"budget", @"Дневной лимит", @"budget"],
          @[@"feed.enabled", @"Включить фильтры"],
          @[@"feed.forYou", @"Фильтровать рекомендации"], @[@"feed.following", @"Фильтровать подписки"],
          @[@"feed.friends", @"Фильтровать ленту друзей"],
          @[@"feed.profiles", @"Фильтровать публикации профилей"], @[@"feed.chat", @"Фильтровать видео в чатах"],
          @[@"feed.photos", @"Скрыть фото"], @[@"feed.live", @"Скрыть эфиры"],
          @[@"feed.ai", @"Скрыть ИИ"], @[@"feed.ads", @"Скрыть рекламу"],
          @[@"feed.reposts", @"Чужие репосты в подписках и у друзей"], @[@"feed.words", @"Слова", @"list"],
          @[@"feed.authors", @"Авторы", @"list"], @[@"feed.sounds", @"ID звуков", @"list"],
          @[@"feed.countries", @"Коды стран", @"list"], @[@"feed.onlySelected", @"Только эти страны"],
          @[@"feed.views", @"Мин. просмотров", @"number"], @[@"feed.likes", @"Мин. лайков", @"number"],
          @[@"feed.minSeconds", @"Мин. секунд", @"number"], @[@"feed.maxSeconds", @"Макс. секунд", @"number"],
          @[@"feed.from", @"Дата с", @"date"], @[@"feed.until", @"Дата по", @"date"]],
        @[@[@"player.enabled", @"Своя скорость"], @[@"player.rate", @"Скорость", @"rate"],
          @[@"player.alwaysPip", @"Сохранять включённый PiP"], @[@"player.autoPip", @"Авто-PiP при сворачивании"],
          @[@"player.background", @"Звук в фоне и при блокировке"],
          @[@"player.audioOnly", @"Звук при блокировке экрана"],
          @[@"player.nativeScroll", @"Штатная автопрокрутка рекомендаций"],
          @[@"player.remember", @"Запоминать скорость"], @[@"player.end", @"После ролика", @"end"],
          @[@"player.speed3x", @"3,0× в меню долгого нажатия"],
          @[@"player.doubleTap", @"Отключить двойной тап"], @[@"player.swipe", @"Отключить горизонтальные свайпы в ленте"]],
        LTHideOptions, LTConfirmOptions, LTTabsOptions,
        [LTChatOptions arrayByAddingObjectsFromArray:@[@[@"chatLocks", @"Защита чатов", @"chatLocks"],
                                                       @[@"receipts", @"Отметки о прочтении", @"receipts"],
                                                       @[@"streakHub", @"Мои серии", @"streakHub"],
                                                       @[@"batches", @"Медиа по частям", @"batches"],
                                                       @[@"voiceEditor", @"Редактор голоса", @"voiceEditor"]]],
        [LTCommentsOptions arrayByAddingObjectsFromArray:@[@[@"comments.transparency", @"Прозрачность", @"percent"],
            @[@"expandLoaded", @"Развернуть ответы в загруженных ветках", @"expandLoaded"]]],
        [LTStoryOptions arrayByAddingObjectsFromArray:@[@[@"story.ringRGB", @"Цвет кольца историй", @"ring"],
                                                       @[@"resetStorySeen", @"Сбросить локальные отметки историй", @"resetStorySeen"]]],
        LTDisplayOptions, LTMediaOptions,
        [@[@[@"glass.overrideAreas", @"Настроить Liquid Glass"]] arrayByAddingObjectsFromArray:LTGlassOptions],
        @[@[@"updates", @"API и обновления", @"updates"], @[@"report", @"Показать диагностику", @"report"],
          @[@"apiReport", @"Отчёты через API", @"apiReport"]],
        @[@[@"accent", @"Цвет акцента", @"accent"], @[@"flex", @"Показать или скрыть FLEX", @"flex"]]
    ];
    self.categories = self.groups;
    self.titles = self.headings;
    [self searchBar:search textDidChange:@""];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar { [searchBar resignFirstResponder]; }
- (void)searchBarTextDidEndEditing:(UISearchBar *)searchBar {
    if (!searchBar.text.length) [searchBar setShowsCancelButton:NO animated:YES];
}
- (void)searchBarTextDidBeginEditing:(UISearchBar *)searchBar {
    [searchBar setShowsCancelButton:YES animated:YES];
}
- (void)searchBarCancelButtonClicked:(UISearchBar *)searchBar {
    searchBar.text = @"";
    [searchBar resignFirstResponder];
    [searchBar setShowsCancelButton:NO animated:YES];
    [self searchBar:searchBar textDidChange:@""];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)value {
    NSString *term = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    self.directory = !term.length;
    NSMutableArray *groups = [NSMutableArray array], *headings = [NSMutableArray array];
    if (self.directory) {
        NSMutableArray *app = [@[@0, @5, @11, @12] mutableCopy];
        if (LTEnabled(@"show_all_settings")) [app addObject:@13];
        NSArray *order = @[@[@1, @2], @[@10, @9, @3, @8], @[@6, @7, @4], app];
        self.headings = @[@"Быстрый доступ", @"Видео и лента", @"Общение", @"Приложение"];
        self.groups = order;
    } else {
        for (NSUInteger i = 0; i < self.categories.count; i++) {
            if (i == 13 && !LTEnabled(@"show_all_settings")) continue;
            NSMutableArray *matches = [NSMutableArray array];
            for (NSArray *row in self.categories[i])
                if ([row[1] localizedCaseInsensitiveContainsString:term] ||
                    [self.titles[i] localizedCaseInsensitiveContainsString:term]) [matches addObject:row];
            if (!matches.count) continue;
            [headings addObject:self.titles[i]];
            [groups addObject:matches];
        }
        self.groups = groups;
        self.headings = headings;
    }
    UILabel *empty = [UILabel new];
    empty.text = @"Ничего не найдено";
    empty.textAlignment = NSTextAlignmentCenter;
    empty.textColor = UIColor.secondaryLabelColor;
    self.tableView.backgroundView = self.groups.count ? nil : empty;
    [self.tableView reloadData];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (self.categories) {
        UISearchBar *search = (UISearchBar *)self.tableView.tableHeaderView;
        [self searchBar:search textDidChange:search.text];
    }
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
    if ([key isEqual:@"show_all_settings"]) {
        [self applyAccent];
        if (self.categories) {
            UISearchBar *search = (UISearchBar *)self.tableView.tableHeaderView;
            [self searchBar:search textDidChange:search.text];
        } else [self.tableView reloadData];
    }
    if (sender.on && [key isEqual:@"player.nativeScroll"]) {
        [NSUserDefaults.standardUserDefaults setInteger:0 forKey:@"larptok.player.end"];
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTPlayerEndChanged" object:nil];
        [self.tableView reloadData];
    }
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center postNotificationName:@"LTOptionChanged" object:key];
    if ([key hasPrefix:@"glass."]) [center postNotificationName:@"LarpTokGlassChanged" object:nil];
    if ([key isEqual:@"player.enabled"]) [center postNotificationName:@"LTPlayerChanged" object:nil];
    if ([key isEqual:@"comments.transparent"]) [self.tableView reloadData];
}
- (void)transparencyChanged:(UISlider *)slider {
    NSInteger percent = lroundf(slider.value);
    [NSUserDefaults.standardUserDefaults setInteger:percent forKey:@"larptok.comments.transparency"];
    [NSNotificationCenter.defaultCenter postNotificationName:@"LTOptionChanged" object:@"comments.transparency"];
    for (UITableViewCell *cell in self.tableView.visibleCells)
        if (cell.accessoryView == slider) cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld%%", (long)percent];
}
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)picker {
    CGFloat r, g, b;
    if (![picker.selectedColor getRed:&r green:&g blue:&b alpha:NULL]) return;
    unsigned rgb = (lround(MIN(1, MAX(0, r)) * 255) << 16) | (lround(MIN(1, MAX(0, g)) * 255) << 8) |
        lround(MIN(1, MAX(0, b)) * 255);
    [NSUserDefaults.standardUserDefaults setInteger:rgb forKey:@"larptok.story.ringRGB"];
    [NSNotificationCenter.defaultCenter postNotificationName:@"LTOptionChanged" object:@"story.ringRGB"];
    [self.tableView reloadData];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.textLabel.numberOfLines = 0;
    cell.textLabel.adjustsFontForContentSizeCategory = YES;
    if (self.directory) {
        NSUInteger index = [self.groups[path.section][path.row] unsignedIntegerValue];
        cell.textLabel.text = self.titles[index];
        if (index == 1) cell.detailTextLabel.text = LTEnabled(@"feed.enabled") ? @"Вкл." : @"Выкл.";
        if (index == 2) cell.detailTextLabel.text = LTEnabled(@"player.enabled") ?
            [NSString stringWithFormat:@"%g×", [NSUserDefaults.standardUserDefaults doubleForKey:@"larptok.player.rate"] ?: 1.0] : @"Авто";
        cell.contentView.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(16, 16, 16, 12);
        return cell;
    }
    NSArray *row = self.groups[path.section][path.row];
    cell.textLabel.text = row[1];
    if (row.count == 2) {
        UISwitch *toggle = [UISwitch new];
        toggle.onTintColor = self.navigationController.view.tintColor;
        toggle.accessibilityIdentifier = row[0];
        toggle.on = LTEnabled(row[0]);
        [toggle addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if ([row[2] isEqual:@"percent"]) {
        UISlider *slider = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, 120, 32)];
        slider.maximumValue = 100;
        slider.value = [NSUserDefaults.standardUserDefaults floatForKey:@"larptok.comments.transparency"];
        slider.enabled = LTEnabled(@"comments.transparent");
        slider.accessibilityLabel = row[1];
        [slider addTarget:self action:@selector(transparencyChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = slider;
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%.0f%%", slider.value];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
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
    if ([row[2] isEqual:@"accent"])
        return (@{@"violet": @"Фиолетовый", @"blue": @"Синий", @"coral": @"Розовый"}[value ?: @"default"] ?: @"Как в TikTok");
    if ([row[2] isEqual:@"ring"]) return [NSString stringWithFormat:@"#%06X", [value unsignedIntValue] & 0xFFFFFF];
    if ([row[2] isEqual:@"date"] && [value doubleValue] > 0) {
        return [self.formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:[value doubleValue]]];
    }
    if ([row[2] isEqual:@"rate"] && !value) return @"1";
    return [[value description] stringByReplacingOccurrencesOfString:@"\n" withString:@", "];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (self.directory) {
        NSUInteger index = [self.groups[path.section][path.row] unsignedIntegerValue];
        LTDevicePanel *panel = [[LTDevicePanel alloc] initWithStyle:UITableViewStyleInsetGrouped];
        panel.groups = @[self.categories[index]];
        panel.headings = @[@""];
        panel.title = self.titles[index];
        [self.navigationController pushViewController:panel animated:YES];
        return;
    }
    NSArray *row = self.groups[path.section][path.row];
    if (row.count == 2) return;
    NSString *kind = row[2], *key = [@"larptok." stringByAppendingString:row[0]];
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    if ([kind isEqual:@"accent"]) {
        NSArray *colors = @[@"default", @"blue", @"violet", @"coral"];
        NSUInteger current = [colors indexOfObject:[prefs stringForKey:key] ?: @"default"];
        [prefs setObject:colors[current == NSNotFound ? 0 : (current + 1) % colors.count] forKey:key];
        [self applyAccent];
        [tableView reloadData];
        return;
    }
    if ([kind isEqual:@"lock"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTChangeLock" object:nil];
        return;
    }
    if ([kind isEqual:@"history"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTChangeSearchHistory" object:nil];
        return;
    }
    if ([kind isEqual:@"visitSettings"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTVisitSettings" object:nil];
        return;
    }
    if ([kind isEqual:@"expandLoaded"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTExpandLoadedReplies" object:nil];
        return;
    }
    if ([kind isEqual:@"resetStorySeen"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTResetStorySeen" object:nil];
        return;
    }
    if ([kind isEqual:@"receipts"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTReadSettings" object:nil];
        return;
    }
    if ([kind isEqual:@"streakHub"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTStreakHub" object:nil];
        return;
    }
    if ([kind isEqual:@"batches"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTMediaBatches" object:nil];
        return;
    }
    if ([kind isEqual:@"voiceEditor"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTVoiceEditor" object:nil];
        return;
    }
    if ([kind isEqual:@"chatLocks"] || [kind isEqual:@"profilePreview"]) {
        NSString *event = [kind isEqual:@"chatLocks"] ? @"LTChangeChatLocks" : @"LTProfilePreview";
        [NSNotificationCenter.defaultCenter postNotificationName:event object:nil];
        return;
    }
    if ([kind isEqual:@"menuEditor"] || [kind isEqual:@"panelEditor"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTMenuEditor"
            object:[kind isEqual:@"panelEditor"] ? @"panel" : nil];
        return;
    }
    if ([kind isEqual:@"flex"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTToggleExplorer" object:nil];
        return;
    }
    if ([kind isEqual:@"font"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTFont" object:nil];
        return;
    }
    if ([kind isEqual:@"apiReport"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTReportOptions" object:nil];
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
        unsigned rgb = [prefs integerForKey:key] & 0xFFFFFF;
        UIColorPickerViewController *picker = [UIColorPickerViewController new];
        picker.supportsAlpha = NO;
        picker.selectedColor = [UIColor colorWithRed:(rgb >> 16) / 255.0 green:((rgb >> 8) & 255) / 255.0
                                                blue:(rgb & 255) / 255.0 alpha:1];
        picker.delegate = self;
        [self presentViewController:picker animated:YES completion:nil];
        return;
    }
    if ([kind isEqual:@"percent"]) return;
    if ([kind isEqual:@"end"]) {
        [prefs setInteger:([prefs integerForKey:key] + 1) % 3 forKey:key];
        if ([prefs integerForKey:key]) [prefs setBool:NO forKey:@"larptok.player.nativeScroll"];
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTPlayerEndChanged" object:nil];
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
                if ([key hasPrefix:@"larptok.feed."])
                    [NSNotificationCenter.defaultCenter postNotificationName:@"LTFeedRulesChanged" object:nil];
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
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:panel];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    nav.sheetPresentationController.prefersGrabberVisible = YES;
    nav.sheetPresentationController.preferredCornerRadius = 30;
    [top presentViewController:nav animated:YES completion:^{
        if (nav.viewIfLoaded.window) LTRecord(@"menu.shown", 1);
    }];
}
