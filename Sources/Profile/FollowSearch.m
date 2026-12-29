#import "../Runtime.h"
#import "FollowSearch.h"

@interface LTFollowSearch : UITableViewController <UISearchBarDelegate>
@property(nonatomic, copy) NSArray *rows, *matches;
@property(nonatomic) NSUInteger revision;
@property(nonatomic, weak) UIViewController *source;
@property(nonatomic, weak) id director;
@property(nonatomic, weak) id adapter;
@property(nonatomic) BOOL hasDirector;
@property(nonatomic, copy) NSString *account;
@property(nonatomic, strong) UISearchBar *search;
@property(nonatomic) LTFollowPaging paging;
@property(nonatomic) BOOL stalled;
@end

static NSString *viewerID(void) {
    return LTFollowText(LTObject(NSClassFromString(@"AWEUser"), @"currentUser"), @"userID");
}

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
    self.search = search;
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(validateList:) name:@"LTOptionChanged" object:nil];
    [center addObserver:self selector:@selector(validateList:) name:UIApplicationDidBecomeActiveNotification object:nil];
    self.tableView.tableHeaderView = search;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.paging = LTFollowPageState(self.source, self.director);
    [self displayRows:self.rows];
    if (self.paging == LTFollowBusy) [self awaitPage:0];
}

- (void)close {
    self.revision++;
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)validateList:(NSNotification *)note {
    if ([note.name isEqual:@"LTOptionChanged"] && ![note.object isEqual:@"profile.followSearch"]) return;
    if (self.viewIfLoaded.window && !self.navigationController.isBeingDismissed) [self currentList];
}

- (BOOL)currentList {
    if (self.source && self.adapter && self.adapter == LTObject(self.source, @"adapter") &&
        (!self.hasDirector || (self.director && LTObject(self.source, @"director") == self.director)) &&
        [self.account isEqual:viewerID()] && LTEnabled(@"profile.followSearch")) return YES;
    self.rows = @[];
    self.paging = LTFollowUnavailable;
    [self displayRows:@[]];
    [self close];
    return NO;
}

- (void)updatePagingButton {
    BOOL busy = self.paging == LTFollowBusy;
    if (self.paging != LTFollowReady && !busy) {
        self.navigationItem.leftBarButtonItem = nil;
        return;
    }
    NSString *title = busy ? LTTitle(@"Загрузка…", @"Loading…") : LTTitle(@"Ещё", @"More");
    UIBarButtonItem *item = [[UIBarButtonItem alloc] initWithTitle:title style:UIBarButtonItemStylePlain
        target:self action:@selector(loadNextPage)];
    item.enabled = !busy;
    item.accessibilityLabel = LTTitle(@"Загрузить следующую страницу", @"Load next page");
    self.navigationItem.leftBarButtonItem = item;
}

- (void)loadNextPage {
    if (self.paging != LTFollowReady || !self.view.window.isKeyWindow || ![self currentList]) return;
    self.stalled = NO;
    self.paging = LTFollowBusy;
    [self updatePagingButton];
    // One explicit tap, one native page. TikTok owns the cursor, permissions and list limit.
    if (LTLoadFollowPage(self.source, self.director)) LTRecord(@"profile.followPage", 1);
    [self awaitPage:0];
}

- (void)awaitPage:(NSUInteger)attempt {
    __weak LTFollowSearch *weak = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 400 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        LTFollowSearch *panel = weak;
        if (!panel.viewIfLoaded.window || panel.navigationController.isBeingDismissed || ![panel currentList]) return;
        LTFollowPaging state = LTFollowPageState(panel.source, panel.director);
        if (state == LTFollowBusy && attempt < 29) {
            [panel awaitPage:attempt + 1];
            return;
        }
        NSArray *rows = LTLoadedFollowRows(panel.source);
        // Request completion can precede the adapter's section update.
        if (attempt < 3 && state != LTFollowUnavailable && [rows isEqual:panel.rows]) {
            [panel awaitPage:attempt + 1];
            return;
        }
        panel.stalled = state == LTFollowBusy || (state == LTFollowReady && [rows isEqual:panel.rows]);
        panel.paging = state == LTFollowBusy ? LTFollowReady : state;
        panel.rows = rows;
        [panel updatePagingButton];
        [panel searchBar:panel.search textDidChange:panel.search.text ?: @""];
    });
}

- (void)displayRows:(NSArray *)rows {
    self.matches = rows;
    [self updatePagingButton];
    self.title = [NSString stringWithFormat:LTTitle(@"Найдено %lu из %lu", @"Found %lu of %lu"),
        (unsigned long)rows.count, (unsigned long)self.rows.count];
    [self.tableView reloadData];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)bar { [bar resignFirstResponder]; }

- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)query {
    if (![self currentList]) return;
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
                LTFollowSearch *panel = weak;
                if (panel.revision == revision && panel.viewIfLoaded.window && [panel currentList])
                    [panel displayRows:matches];
            });
        });
    });
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.matches.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (self.stalled) return LTTitle(@"Новых данных нет. Нажмите «Ещё», чтобы повторить.", @"No new data. Tap More to retry.");
    if (self.paging == LTFollowReady || self.paging == LTFollowBusy)
        return LTTitle(@"«Ещё» добавит следующую страницу к поиску. Нажмите на имя, чтобы скопировать.",
                       @"More includes the next page in your search. Tap a name to copy.");
    if (self.paging == LTFollowLimit) return LTTitle(@"Достигнут лимит списка TikTok.", @"TikTok’s list limit was reached.");
    if (!self.rows.count) return LTTitle(@"Нет доступных пользователей.", @"No users available.");
    if (!self.matches.count) return LTTitle(@"В загруженной части списка совпадений нет.", @"No matches in the loaded list.");
    return LTTitle(@"Нажмите, чтобы скопировать ник или имя.", @"Tap to copy username or name.");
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
    if (![self currentList] || path.row >= (NSInteger)self.matches.count) return;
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
    if (!LTEnabled(@"profile.followSearch")) {
        [button removeFromSuperview];
        objc_setAssociatedObject(view, &buttonKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!button) {
        __weak UIViewController *weak = page;
        UIAction *open = [UIAction actionWithHandler:^(UIAction *action) {
            UIViewController *source = weak;
            if (!source.viewIfLoaded.window.isKeyWindow || source.presentedViewController || !LTEnabled(@"profile.followSearch")) return;
            LTFollowSearch *search = [[LTFollowSearch alloc] initWithStyle:UITableViewStyleInsetGrouped];
            search.source = source;
            search.adapter = LTObject(source, @"adapter");
            search.director = LTObject(source, @"director");
            search.hasDirector = search.director != nil;
            search.account = viewerID();
            search.rows = LTLoadedFollowRows(source);
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:search];
            nav.modalPresentationStyle = UIModalPresentationPageSheet;
            [source presentViewController:nav animated:YES completion:nil];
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
    [button setTitle:LTTitle(@"Поиск по списку", @"Search list") forState:UIControlStateNormal];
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
