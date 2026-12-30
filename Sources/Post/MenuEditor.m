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
    [self setEditing:YES animated:NO];
}

- (void)closeEditor { [self dismissViewControllerAnimated:YES completion:nil]; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1 + LTMenuGroups(self.panel).count; }
- (NSArray *)items:(NSInteger)section {
    if (!section) return LTMenuGroups(self.panel);
    NSString *group = LTMenuGroups(self.panel)[section - 1];
    NSArray *items = LTMenuItems(self.panel, group);
    if (!self.panel) return items;
    return [@[[@"sub." stringByAppendingString:group]] arrayByAddingObjectsFromArray:items];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self items:section].count;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (!section) return LTMenuTitle(@"groups");
    NSString *group = LTMenuGroups(self.panel)[section - 1];
    return self.panel ? LTMenuTitle(group) : LTArrowGroupTitle(group);
}

- (void)changed:(UISwitch *)sender {
    NSString *key = sender.accessibilityIdentifier;
    [NSUserDefaults.standardUserDefaults setBool:[key hasPrefix:@"sub."] ? sender.on : !sender.on
                                         forKey:LTMenuPreference(self.panel, key)];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    NSString *key = [self items:path.section][path.row];
    cell.textLabel.numberOfLines = 0;
    cell.textLabel.text = !path.section && !self.panel ? LTArrowGroupTitle(key) : LTMenuTitle(key);
    if (path.section) {
        BOOL submenu = self.panel && !path.row;
        UISwitch *toggle = [UISwitch new];
        toggle.onTintColor = self.navigationController.view.tintColor;
        toggle.accessibilityIdentifier = key;
        toggle.on = submenu ? [NSUserDefaults.standardUserDefaults boolForKey:LTMenuPreference(self.panel, key)]
                            : LTMenuVisible(self.panel, key);
        [toggle addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
        cell.editingAccessoryView = toggle;
        if (submenu) {
            cell.textLabel.text = LTTitle(@"В отдельном подменю", @"Use submenu");
            cell.textLabel.textColor = UIColor.secondaryLabelColor;
        }
    }
    cell.showsReorderControl = YES;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)path {
    return UITableViewCellEditingStyleNone;
}
- (BOOL)tableView:(UITableView *)tableView shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)path { return NO; }
- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)path {
    return !path.section || !self.panel || path.row > 0;
}
- (NSIndexPath *)tableView:(UITableView *)tableView targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)from
       toProposedIndexPath:(NSIndexPath *)to {
    return from.section == to.section && [self tableView:tableView canMoveRowAtIndexPath:to] ? to : from;
}
- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    if (from.section != to.section || [from isEqual:to]) return;
    BOOL groups = !from.section;
    NSString *key = groups ? @"groups" : LTMenuGroups(self.panel)[from.section - 1];
    NSMutableArray *items = [(groups ? LTMenuGroups(self.panel) : LTMenuItems(self.panel, key)) mutableCopy];
    NSUInteger offset = !groups && self.panel ? 1 : 0;
    if ((NSUInteger)from.row < offset || (NSUInteger)to.row < offset) return;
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
