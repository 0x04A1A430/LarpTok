#import "../Runtime.h"

UINavigationController *LTMenuNavigation(UIViewController *root, BOOL embedded) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSString *theme = [prefs stringForKey:@"larptok.theme"];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:root];
    nav.overrideUserInterfaceStyle = [theme isEqual:@"dark"] ? UIUserInterfaceStyleDark :
        [theme isEqual:@"light"] ? UIUserInterfaceStyleLight : UIUserInterfaceStyleUnspecified;
    // Keep the host application's navigation bars, windows and tint untouched.
    UIColor *accent = LTObject(NSClassFromString(@"LTMenuColors"), @"menuTint");
    UIColor *fallback = LTObject(NSClassFromString(@"LTMenuColors"), @"accent") ?:
        [UIColor colorWithRed:254/255.0 green:44/255.0 blue:85/255.0 alpha:1];
    nav.view.tintColor = accent ?: fallback;
    UINavigationBarAppearance *style = [UINavigationBarAppearance new];
    [style configureWithOpaqueBackground];
    style.backgroundColor = UIColor.systemGroupedBackgroundColor;
    style.shadowColor = UIColor.clearColor;
    style.titleTextAttributes = @{NSForegroundColorAttributeName:UIColor.labelColor,
        NSFontAttributeName:[UIFont preferredFontForTextStyle:UIFontTextStyleHeadline]};
    nav.navigationBar.standardAppearance = style;
    nav.navigationBar.scrollEdgeAppearance = style;
    nav.navigationBar.compactAppearance = style;
    nav.navigationBar.compactScrollEdgeAppearance = style;
    if ([root isKindOfClass:UITableViewController.class]) {
        UITableView *table = ((UITableViewController *)root).tableView;
        table.backgroundColor = UIColor.systemGroupedBackgroundColor;
        table.separatorInset = UIEdgeInsetsMake(0, 16, 0, 16);
        table.separatorColor = [UIColor.labelColor colorWithAlphaComponent:0.09];
        table.sectionHeaderTopPadding = 6;
        CGFloat height = [prefs boolForKey:@"larptok.menu.compact"] ? 44 : 52;
        if (table.rowHeight == UITableViewAutomaticDimension) table.estimatedRowHeight = height;
        else if (table.rowHeight == 44) table.rowHeight = height;
    }
    if (!embedded) {
        nav.modalPresentationStyle = UIModalPresentationPageSheet;
        nav.sheetPresentationController.prefersGrabberVisible = YES;
        nav.sheetPresentationController.preferredCornerRadius = 22;
    }
    return nav;
}
