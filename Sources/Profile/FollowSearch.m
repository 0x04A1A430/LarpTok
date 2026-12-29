#import "../Runtime.h"
#import "FollowSearch.h"

@interface LTFollowSearch : UITableViewController <UISearchBarDelegate>
@property(nonatomic, copy) NSArray *rows, *matches;
@property(nonatomic) NSUInteger revision;
@end

@implementation LTFollowSearch
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(close)];
    UISearchBar *search = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 56)];
    search.placeholder = LTTitle(@"Имя или @ник", @"Name or @username");
    search.autocapitalizationType = UITextAutocapitalizationTypeNone;
    search.autocorrectionType = UITextAutocorrectionTypeNo;
    search.searchBarStyle = UISearchBarStyleMinimal;
    search.searchTextField.leftViewMode = UITextFieldViewModeNever;
    search.delegate = self;
    self.tableView.tableHeaderView = search;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self displayRows:self.rows];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)displayRows:(NSArray *)rows {
    self.matches = rows;
    self.title = [NSString stringWithFormat:LTTitle(@"Найдено %lu из %lu", @"Found %lu of %lu"),
        (unsigned long)rows.count, (unsigned long)self.rows.count];
    [self.tableView reloadData];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)bar { [bar resignFirstResponder]; }

- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)query {
    NSUInteger revision = ++self.revision;
    if (!query.length) { [self displayRows:self.rows]; return; }
    NSString *term = query.copy;
    __weak LTFollowSearch *weak = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 120 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (weak.revision != revision) return;
        NSArray *rows = weak.rows;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSArray *matches = LTFilterFollowRows(rows, term);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (weak.revision == revision) [weak displayRows:matches];
            });
        });
    });
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.matches.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (!self.rows.count) return LTTitle(@"Нет загруженных пользователей. Прокрутите список и откройте поиск снова.",
                                      @"No users loaded. Scroll the list and reopen search.");
    if (!self.matches.count) return LTTitle(@"В загруженной части списка совпадений нет.", @"No matches in the loaded list.");
    return LTTitle(@"Только загруженные. Нажмите, чтобы скопировать ник или имя.", @"Loaded users only. Tap to copy username or name.");
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"follow"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"follow"];
    NSArray<NSString *> *row = self.matches[path.row];
    NSString *handle = row[1].length ? [@"@" stringByAppendingString:row[1]] : nil;
    cell.textLabel.text = row[0].length ? row[0] : handle;
    cell.detailTextLabel.text = row[0].length ? handle : nil;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    NSArray<NSString *> *row = self.matches[path.row];
    UIPasteboard.generalPasteboard.string = row[1].length ? [@"@" stringByAppendingString:row[1]] : row[0];
    [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess];
}
@end

static void updateSearch(UIViewController *page) {
    static char buttonKey;
    UIView *view = page.viewIfLoaded;
    if (!view) return;
    UIButton *button = objc_getAssociatedObject(view, &buttonKey);
    if (!LTEnabled(@"profile.followSearch")) { button.hidden = YES; return; }
    if (!button) {
        __weak UIViewController *weak = page;
        UIAction *open = [UIAction actionWithHandler:^(UIAction *action) {
            UIViewController *source = weak;
            if (!source.viewIfLoaded.window.isKeyWindow || source.presentedViewController || !LTEnabled(@"profile.followSearch")) return;
            LTFollowSearch *search = [[LTFollowSearch alloc] initWithStyle:UITableViewStyleInsetGrouped];
            search.rows = LTLoadedFollowRows(source);
            [source presentViewController:[[UINavigationController alloc] initWithRootViewController:search] animated:YES completion:nil];
            LTRecord(@"profile.followSearch", 1);
        }];
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:open];
        button.backgroundColor = UIColor.secondarySystemBackgroundColor;
        button.layer.cornerRadius = 22;
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [view addSubview:button];
        [NSLayoutConstraint activateConstraints:@[
            [button.centerXAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.centerXAnchor],
            [button.bottomAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.bottomAnchor constant:-12],
            [button.heightAnchor constraintEqualToConstant:44],
            [button.widthAnchor constraintGreaterThanOrEqualToConstant:170]
        ]];
        objc_setAssociatedObject(view, &buttonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [button setTitle:LTTitle(@"Локальный поиск", @"Search loaded users") forState:UIControlStateNormal];
    button.hidden = NO;
}

void LTInstallFollowSearch(void) {
    Class cls = NSClassFromString(@"TTKFanStarViewController");
    SEL appear = @selector(viewDidAppear:);
    Method method = LTMethod(cls, appear, "v20@0:8B16");
    if (!method || !LTMethod(cls, NSSelectorFromString(@"adapter"), "@16@0:8") ||
        !LTMethod(cls, NSSelectorFromString(@"objectsForListAdapter:"), "@24@0:8@16")) {
        LTRecord(@"profile.followSearch", -1);
        return;
    }
    LTRecord(@"profile.followSearch", 0);
    NSHashTable *pages = NSHashTable.weakObjectsHashTable;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, appear, imp_implementationWithBlock(^(UIViewController *page, BOOL animated) {
        ((void (*)(id, SEL, BOOL))prior)(page, appear, animated);
        [pages addObject:page];
        updateSearch(page);
    }), method_getTypeEncoding(method));
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"profile.followSearch"])
                for (UIViewController *page in pages.allObjects) updateSearch(page);
        }];
}
