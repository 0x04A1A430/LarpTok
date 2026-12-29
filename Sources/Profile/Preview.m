#import "../Runtime.h"
#import "Preview.h"

@interface LTProfilePreview : UITableViewController
@property(nonatomic, copy) NSString *storageKey;
@property(nonatomic, copy) NSString *name;
@property(nonatomic, copy) NSArray<NSString *> *fields;
@property(nonatomic, copy) NSArray<NSString *> *labels;
@property(nonatomic, copy) NSDictionary *original;
@property(nonatomic, strong) NSMutableDictionary *draft;
@end

@implementation LTProfilePreview
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = LTTitle(@"Предпросмотр профиля", @"Profile preview");
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePanel)];
    self.labels = @[LTTitle(@"Подписки", @"Following"), LTTitle(@"Подписчики", @"Followers"), LTTitle(@"Лайки", @"Likes")];
    self.draft = [[NSUserDefaults.standardUserDefaults dictionaryForKey:self.storageKey] mutableCopy] ?: [NSMutableDictionary dictionary];
}

- (void)closePanel { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)saveDraft {
    [NSUserDefaults.standardUserDefaults setObject:self.draft forKey:self.storageKey];
    [NSNotificationCenter.defaultCenter postNotificationName:@"LTProfileDraftChanged" object:self.storageKey];
    [self.tableView reloadData];
}

- (void)toggle:(UISwitch *)sender {
    self.draft[sender.accessibilityIdentifier] = @(sender.on);
    [self saveDraft];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : section == 1 ? 3 : self.fields.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return LTTitle(@"Изменения видны только на этом устройстве. Статистика и статус аккаунта в TikTok не меняются.",
                                     @"Only visible on this device. Your TikTok statistics and verification status stay unchanged.");
    if (section == 2) return LTTitle(@"Пустое поле возвращает исходное значение.", @"Leave a field empty to use its original value.");
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.numberOfLines = 0;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (path.section == 0) {
        BOOL badge = LTPreviewOn(self.draft, @"enabled") && LTPreviewOn(self.draft, @"badge");
        NSString *name = badge ? [self.name stringByAppendingString:@" ✓"] : self.name;
        cell.textLabel.text = [NSString stringWithFormat:@"%@ · %@", LTTitle(@"Макет", @"Preview"), name];
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        NSMutableArray *stats = [NSMutableArray array];
        for (NSUInteger i = 0; i < self.fields.count; i++) {
            NSString *key = self.fields[i];
            NSNumber *count = LTPreviewValue(self.draft, key, self.original[key]);
            NSString *formatted = count ? [NSNumberFormatter localizedStringFromNumber:count numberStyle:NSNumberFormatterDecimalStyle] : @"—";
            [stats addObject:[NSString stringWithFormat:@"%@  %@", self.labels[i], formatted]];
        }
        cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        cell.detailTextLabel.text = [stats componentsJoinedByString:@"\n"];
    } else if (path.section == 1) {
        cell.textLabel.text = @[LTTitle(@"Показать изменения", @"Show changes"),
                                LTTitle(@"Значок в макете", @"Preview badge"),
                                LTTitle(@"Показывать на странице профиля", @"Show on my profile")][path.row];
        UISwitch *control = [UISwitch new];
        control.accessibilityIdentifier = @[@"enabled", @"badge", @"onProfile"][path.row];
        control.accessibilityLabel = cell.textLabel.text;
        control.on = LTPreviewOn(self.draft, control.accessibilityIdentifier);
        control.enabled = !path.row || LTPreviewOn(self.draft, @"enabled");
        control.onTintColor = self.navigationController.view.tintColor;
        [control addTarget:self action:@selector(toggle:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = control;
    } else {
        NSNumber *value = self.draft[self.fields[path.row]];
        cell.textLabel.text = self.labels[path.row];
        cell.detailTextLabel.text = [value isKindOfClass:NSNumber.class] ? value.stringValue : LTTitle(@"Как в профиле", @"Use profile value");
        cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.accessibilityTraits |= UIAccessibilityTraitButton;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (path.section != 2) return;
    NSString *key = self.fields[path.row];
    NSNumber *current = self.draft[key];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:self.labels[path.row]
        message:LTTitle(@"Введите целое число от нуля или оставьте поле пустым.", @"Enter a nonnegative integer or leave blank.")
        preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    __weak UIAlertController *weakSheet = sheet;
    UIAlertAction *save = [UIAlertAction actionWithTitle:LTTitle(@"Сохранить", @"Save") style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *action) {
            NSString *text = weakSheet.textFields.firstObject.text;
            if (!text) return;
            if (text.length) {
                NSNumber *value = LTPreviewNumber(text);
                if (!value) return;
                self.draft[key] = value;
            } else [self.draft removeObjectForKey:key];
            [self saveDraft];
        }];
    [sheet addAction:save];
    [sheet addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeNumberPad;
        if ([current isKindOfClass:NSNumber.class]) field.text = current.stringValue;
        [field addAction:[UIAction actionWithHandler:^(UIAction *action) {
            UITextField *input = action.sender;
            save.enabled = !input.text.length || LTPreviewNumber(input.text) != nil;
        }] forControlEvents:UIControlEventEditingChanged];
    }];
    [self presentViewController:sheet animated:YES completion:nil];
}
@end

void LTShowProfilePreview(UIViewController *presenter, id user) {
    if (!presenter || [presenter isKindOfClass:UIAlertController.class] || presenter.isBeingDismissed) return;
    NSString *key = LTPreviewKey(LTObject(user, @"userID"));
    if (!key) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:LTTitle(@"Предпросмотр профиля", @"Profile preview")
            message:LTTitle(@"Откройте свой профиль и вызовите меню LarpTok ещё раз.", @"Open your own profile, then open LarpTok again.")
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [presenter presentViewController:alert animated:YES completion:nil];
        return;
    }
    // Keep only a display snapshot. No TikTok model is retained or changed by the editor.
    LTProfilePreview *editor = [[LTProfilePreview alloc] initWithStyle:UITableViewStyleInsetGrouped];
    editor.storageKey = key;
    NSString *name = LTObject(user, @"nickname");
    editor.name = [name isKindOfClass:NSString.class] && name.length ? name : LTTitle(@"Мой профиль", @"My profile");
    editor.fields = @[@"followingCount", @"followerCount", @"favoritedCount"];
    NSMutableDictionary *snapshot = [NSMutableDictionary dictionary];
    for (NSString *field in editor.fields) {
        id value = LTObject(user, field);
        if ([value isKindOfClass:NSNumber.class]) snapshot[field] = value;
    }
    editor.original = snapshot;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    nav.view.tintColor = [UIColor colorWithRed:254/255.0 green:44/255.0 blue:85/255.0 alpha:1];
    [presenter presentViewController:nav animated:YES completion:nil];
}
