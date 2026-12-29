#import "../Runtime.h"
#import "Menu.h"

@interface LTPostMenuEditor : UITableViewController
@property(nonatomic) BOOL panel;
@end

@implementation LTPostMenuEditor
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.panel ? LTTitle(@"Панель «Поделиться»", @"Share panel") : LTTitle(@"Меню загрузок", @"Download menu");
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(closeEditor)];
    self.tableView.allowsSelectionDuringEditing = YES;
    [self setEditing:YES animated:NO];
}

- (void)closeEditor { [self dismissViewControllerAnimated:YES completion:nil]; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2 + LTMenuGroups(self.panel).count; }
- (NSArray *)items:(NSInteger)section {
    if (section == 0) return self.panel ? @[] : @[@"quick"];
    if (section == 1) return LTMenuGroups(self.panel);
    NSString *group = LTMenuGroups(self.panel)[section - 2];
    return [@[[@"sub." stringByAppendingString:group]] arrayByAddingObjectsFromArray:LTMenuItems(self.panel, group)];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self items:section].count;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (!section) return self.panel ? nil : LTTitle(@"Тап по кнопке в ленте", @"Feed button tap");
    return LTMenuTitle(section == 1 ? @"groups" : LTMenuGroups(self.panel)[section - 2]);
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section || self.panel) return nil;
    return LTTitle(@"Удержание всегда открывает меню. Если действие скрыто или недоступно, тап тоже откроет меню.",
                   @"Hold to open the menu. Tap also opens it if the action is hidden or unavailable.");
}

- (void)changed:(UISwitch *)sender {
    NSString *key = sender.accessibilityIdentifier;
    [NSUserDefaults.standardUserDefaults setBool:[key hasPrefix:@"sub."] ? sender.on : !sender.on
                                         forKey:LTMenuPreference(self.panel, key)];
    if (!self.panel && [key isEqual:[NSUserDefaults.standardUserDefaults stringForKey:LTMenuPreference(self.panel, @"quick")]]) {
        [self.tableView reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:0 inSection:0]]
                              withRowAnimation:UITableViewRowAnimationNone];
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    NSString *key = [self items:path.section][path.row];
    cell.textLabel.numberOfLines = 0;
    cell.textLabel.text = LTMenuTitle(key);
    if (!path.section) {
        NSString *quick = [NSUserDefaults.standardUserDefaults stringForKey:LTMenuPreference(self.panel, @"quick")];
        cell.textLabel.text = LTMenuTitle(quick.length && LTMenuVisible(self.panel, quick) ? quick : @"");
        cell.editingAccessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (path.section > 1) {
        UISwitch *toggle = [UISwitch new];
        toggle.onTintColor = self.navigationController.view.tintColor;
        toggle.accessibilityIdentifier = key;
        toggle.on = path.row ? LTMenuVisible(self.panel, key) : [NSUserDefaults.standardUserDefaults boolForKey:LTMenuPreference(self.panel, key)];
        [toggle addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
        cell.editingAccessoryView = toggle;
        if (!path.row) {
            cell.textLabel.text = LTTitle(@"В отдельном подменю", @"Use submenu");
            cell.textLabel.textColor = UIColor.secondaryLabelColor;
        }
    }
    cell.showsReorderControl = YES;
    if (path.section) cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (path.section) return;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Действие по тапу", @"Tap action")
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSMutableArray *keys = [NSMutableArray arrayWithObject:@""];
    for (NSString *group in LTMenuGroups(self.panel)) {
        for (NSString *key in LTMenuItems(self.panel, group)) if (LTMenuVisible(self.panel, key)) [keys addObject:key];
    }
    for (NSString *key in keys) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTMenuTitle(key) style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *action) {
                [NSUserDefaults.standardUserDefaults setObject:key forKey:LTMenuPreference(self.panel, @"quick")];
                [tableView reloadData];
            }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = tableView;
    sheet.popoverPresentationController.sourceRect = [tableView rectForRowAtIndexPath:path];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)path {
    return UITableViewCellEditingStyleNone;
}
- (BOOL)tableView:(UITableView *)tableView shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)path { return NO; }
- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)path {
    return path.section == 1 || (path.section > 1 && path.row > 0);
}
- (NSIndexPath *)tableView:(UITableView *)tableView targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)from
       toProposedIndexPath:(NSIndexPath *)to {
    return from.section == to.section && [self tableView:tableView canMoveRowAtIndexPath:to] ? to : from;
}
- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    if (from.section != to.section || [from isEqual:to]) return;
    BOOL groups = from.section == 1;
    NSString *key = groups ? @"groups" : LTMenuGroups(self.panel)[from.section - 2];
    NSMutableArray *items = [(groups ? LTMenuGroups(self.panel) : LTMenuItems(self.panel, key)) mutableCopy];
    NSUInteger offset = groups ? 0 : 1;
    id item = items[from.row - offset];
    [items removeObjectAtIndex:from.row - offset];
    [items insertObject:item atIndex:to.row - offset];
    LTSetOrder(self.panel, key, items);
    if (groups) dispatch_async(dispatch_get_main_queue(), ^{ [tableView reloadData]; });
}
@end

void LTShowMenuEditor(BOOL panel) {
    LTPostMenuEditor *editor = [[LTPostMenuEditor alloc] initWithStyle:UITableViewStyleInsetGrouped];
    editor.panel = panel;
    [LTTopController(nil) presentViewController:LTMenuNavigation(editor, NO)
                                     animated:YES completion:nil];
}
