#import "Usage.h"

@interface LTLimitController : UITableViewController
@end

@implementation LTLimitController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = LTTitle(@"Дневной лимит", @"Daily limit");
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)];
}

- (void)done { [self dismissViewControllerAnimated:YES completion:nil]; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }
- (NSInteger)tableView:(UITableView *)view numberOfRowsInSection:(NSInteger)section {
    return section == 2 ? 8 : 3;
}

- (NSString *)tableView:(UITableView *)view titleForHeaderInSection:(NSInteger)section {
    return @[LTTitle(@"Лента", @"Feed"), LTTitle(@"Отсрочка", @"Snooze"),
             LTTitle(@"Последние семь дней", @"Past seven days")][section];
}

- (NSString *)tableView:(UITableView *)view titleForFooterInSection:(NSInteger)section {
    if (section == 2) return nil;
    return LTTitle(@"0 отключает ограничение. При двух порогах действует тот, который достигнут первым.",
                   @"Zero disables a threshold. If both are set, the first one reached takes effect.");
}

- (NSString *)key:(NSIndexPath *)index {
    return [@"larptok.limit." stringByAppendingString:
            @[@[@"enabled", @"posts", @"minutes"], @[@"snooze", @"extraPosts", @"extraMinutes"]][index.section][index.row]];
}

- (void)notify {
    [NSNotificationCenter.defaultCenter postNotificationName:@"LTLimitChanged" object:nil];
    [self.tableView reloadData];
}

- (void)toggle:(UISwitch *)sender {
    [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:sender.accessibilityIdentifier];
    [self notify];
}

- (UITableViewCell *)tableView:(UITableView *)view cellForRowAtIndexPath:(NSIndexPath *)index {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    if (index.section == 2) {
        if (index.row == 7) {
            cell.textLabel.text = LTTitle(@"Сбросить сегодня", @"Reset today");
            cell.textLabel.textColor = UIColor.systemRedColor;
            return cell;
        }
        NSCalendar *calendar = NSCalendar.currentCalendar;
        NSDate *date = [calendar dateByAddingUnit:NSCalendarUnitDay value:-index.row toDate:NSDate.date options:0];
        NSInteger ordinal = [calendar ordinalityOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitEra forDate:date];
        NSDictionary *entry = [prefs dictionaryForKey:@"larptok.limit.days"][@(ordinal).stringValue];
        cell.textLabel.text = index.row ? [NSDateFormatter localizedStringFromDate:date
            dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterNoStyle] : LTTitle(@"Сегодня", @"Today");
        cell.detailTextLabel.text = [NSString stringWithFormat:LTTitle(@"%d рол. · %d мин", @"%d videos · %d min"),
            [entry[@"posts"] intValue], [entry[@"seconds"] intValue] / 60];
        return cell;
    }
    NSString *key = [self key:index];
    if (!index.row) {
        UISwitch *toggle = [UISwitch new];
        toggle.onTintColor = self.navigationController.view.tintColor;
        toggle.on = [prefs boolForKey:key];
        toggle.accessibilityIdentifier = key;
        [toggle addTarget:self action:@selector(toggle:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        cell.textLabel.text = index.section ? LTTitle(@"Разрешить отсрочку", @"Allow snooze")
                                            : LTTitle(@"Включить лимит", @"Enable limit");
    } else {
        cell.textLabel.text = index.row == 1 ? LTTitle(@"Роликов", @"Videos") : LTTitle(@"Минут", @"Minutes");
        cell.detailTextLabel.text = @([prefs integerForKey:key]).stringValue;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)index {
    if (index.row == 0 || (index.section == 2 && index.row != 7)) return;
    BOOL reset = index.section == 2;
    NSString *title = reset ? LTTitle(@"Сбросить статистику за сегодня?", @"Reset today’s usage?")
                            : [tableView cellForRowAtIndexPath:index].textLabel.text;
    NSInteger max = index.row == 1 ? 100000 : 1440;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:reset ? nil : [NSString stringWithFormat:@"0 – %ld", (long)max] preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    if (reset) {
        [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Сбросить", @"Reset") style:UIAlertActionStyleDestructive
            handler:^(UIAlertAction *action) { LTResetToday(); [self notify]; }]];
    } else {
        NSString *key = [self key:index];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
            field.keyboardType = UIKeyboardTypeNumberPad;
            field.text = @([NSUserDefaults.standardUserDefaults integerForKey:key]).stringValue;
        }];
        UITextField *field = alert.textFields.firstObject;
        UIAlertAction *save = [UIAlertAction actionWithTitle:LTTitle(@"Сохранить", @"Save")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                [NSUserDefaults.standardUserDefaults setInteger:field.text.integerValue forKey:key];
                [self notify];
            }];
        __weak UIAlertAction *weakSave = save;
        [field addAction:[UIAction actionWithHandler:^(UIAction *action) {
            NSString *input = [(UITextField *)action.sender text];
            weakSave.enabled = input.length && input.length <= 6 &&
                [input rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet].location == NSNotFound &&
                input.integerValue <= max;
        }] forControlEvents:UIControlEventEditingChanged];
        [alert addAction:save];
    }
    [self presentViewController:alert animated:YES completion:nil];
}
@end

void LTShowBudget(UIViewController *presenter) {
    LTFlushUsage();
    LTLimitController *page = [[LTLimitController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    [presenter presentViewController:LTMenuNavigation(page, NO) animated:YES completion:nil];
}
