#import "../Runtime.h"
#import "ChatAccess.h"
#import "Folders.h"

static __weak id section;
static __weak UIViewController *inbox;
static char buttonKey;
static __weak UINavigationController *folderPanel;

static void closeFolders(void) {
    UINavigationController *panel = folderPanel;
    if (!panel) return;
    folderPanel = nil;
    [panel willMoveToParentViewController:nil];
    [panel.view removeFromSuperview];
    [panel removeFromParentViewController];
}

static NSString *accountKey(void) {
    id uid = LTObject(LTObject(NSClassFromString(@"AWEUser"), @"currentUser"), @"userID");
    if (![uid isKindOfClass:NSString.class] || ![uid length] || [uid isEqual:@"0"]) return nil;
    return [@"larptok.chat.folders." stringByAppendingString:uid];
}

@interface LTFolders : UITableViewController
@property(nonatomic, copy) NSString *key;
@property(nonatomic, strong) NSMutableDictionary *folders;
@property(nonatomic, copy) NSArray *names, *groups;
@property(nonatomic, weak) id source;
@property(nonatomic, strong) NSMutableSet<NSString *> *collapsed;
@end

@implementation LTFolders
- (BOOL)valid {
    return self.source && self.source == section && [self.key isEqual:accountKey()] && LTEnabled(@"chat.folders");
}

- (void)reload {
    if (![self valid]) { [self done]; return; }
    self.names = [self.folders.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    NSDictionary *membership = LTFolderMembership(self.names, self.folders);
    NSMutableArray *groups = [NSMutableArray array];
    for (NSUInteger i = 0; i <= self.names.count; i++) [groups addObject:[NSMutableArray array]];
    id models = LTObject(self.source, @"chatModels");
    Class chatClass = NSClassFromString(@"AWEIMChatModel");
    if ([models isKindOfClass:NSArray.class]) for (id chat in models) {
        if (!chatClass || ![chat isKindOfClass:chatClass]) continue;
        NSString *identifier = LTChatID(chat);
        if (!identifier) continue;
        NSNumber *match = membership[identifier];
        NSUInteger index = match ? match.unsignedIntegerValue : self.names.count;
        [groups[index] addObject:chat];
    }
    self.groups = groups;
    [self.tableView reloadData];
}

- (void)save {
    if (![self valid]) { [self done]; return; }
    [NSUserDefaults.standardUserDefaults setObject:self.folders forKey:self.key];
    [self reload];
}

- (void)done {
    if (self.navigationController == folderPanel) closeFolders();
}

- (void)toggle:(UIButton *)sender {
    if (![self valid] || (NSUInteger)sender.tag >= self.groups.count) { [self reload]; return; }
    NSString *name = (NSUInteger)sender.tag < self.names.count ? self.names[sender.tag] : @"";
    if ([self.collapsed containsObject:name]) [self.collapsed removeObject:name];
    else [self.collapsed addObject:name];
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:sender.tag] withRowAnimation:UITableViewRowAnimationAutomatic];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = LTTitle(@"Папки", @"Folders");
    self.collapsed = [NSMutableSet set];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(done)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:LTTitle(@"Создать", @"Create")
        style:UIBarButtonItemStylePlain target:self action:@selector(createFolder)];
    NSDictionary *stored = [NSUserDefaults.standardUserDefaults dictionaryForKey:self.key];
    NSMutableDictionary *clean = [NSMutableDictionary dictionary];
    NSMutableSet *seenNames = [NSMutableSet set];
    if ([stored isKindOfClass:NSDictionary.class]) for (id key in stored) {
        id value = stored[key];
        if (![key isKindOfClass:NSString.class] || ![value isKindOfClass:NSArray.class]) continue;
        NSString *name = [key stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!name.length || name.length > 40 ||
            [name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].length) continue;
        NSString *lower = name.lowercaseString;
        if ([seenNames containsObject:lower]) continue;
        [seenNames addObject:lower];
        NSMutableArray *items = [NSMutableArray array];
        NSMutableSet *seenItems = [NSMutableSet set];
        for (id item in value) {
            if (![item isKindOfClass:NSString.class] || ![item length] || [item length] > 256) continue;
            if ([seenItems containsObject:item]) continue;
            [seenItems addObject:item];
            [items addObject:item];
        }
        clean[name] = items;
    }
    self.folders = clean;
    [self reload];
}

- (void)editName:(NSString *)old {
    NSString *title = old ? LTTitle(@"Переименовать", @"Rename") : LTTitle(@"Новая папка", @"New folder");
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:LTTitle(@"Уникальное имя до 40 символов", @"Unique name up to 40 characters") preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:nil];
    UITextField *field = alert.textFields.firstObject;
    field.text = old;
    [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Сохранить", @"Save") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSMutableArray *names = [self.names mutableCopy];
        if (old) [names removeObject:old];
        NSString *name = LTFolderName(field.text, names);
        if (!name) { dispatch_async(dispatch_get_main_queue(), ^{ [self editName:old]; }); return; }
        NSArray *items = old ? self.folders[old] : @[];
        if (old) {
            [self.folders removeObjectForKey:old];
            if ([self.collapsed containsObject:old]) {
                [self.collapsed removeObject:old];
                [self.collapsed addObject:name];
            }
        }
        self.folders[name] = items;
        [self save];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)createFolder { [self editName:nil]; }

- (void)manage:(UIButton *)sender {
    if (![self valid] || (NSUInteger)sender.tag >= self.names.count) { [self reload]; return; }
    NSString *name = self.names[sender.tag];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:name
        message:LTTitle(@"При удалении папки чаты останутся во входящих.", @"Deleting a folder keeps chats in the inbox.")
        preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Переименовать", @"Rename")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { [self editName:name]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Удалить папку", @"Delete folder")
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            [self.folders removeObjectForKey:name];
            [self.collapsed removeObject:name];
            [self save];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)index {
    UIButton *title = [UIButton buttonWithType:UIButtonTypeSystem];
    title.tag = index;
    NSString *name = [self tableView:tableView titleForHeaderInSection:index];
    NSUInteger rowCount = index >= 0 && index < (NSInteger)self.groups.count ? [self.groups[index] count] : 0;
    NSString *caption = [NSString stringWithFormat:@"%@ · %lu", name, (unsigned long)rowCount];
    [title setTitle:caption forState:UIControlStateNormal];
    title.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    title.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    title.tintColor = UIColor.labelColor;
    title.titleLabel.numberOfLines = 0;
    [title addTarget:self action:@selector(toggle:) forControlEvents:UIControlEventTouchUpInside];
    [title.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    title.accessibilityValue = [self.collapsed containsObject:index < (NSInteger)self.names.count ? name : @""]
        ? LTTitle(@"Свёрнуто", @"Collapsed") : LTTitle(@"Развёрнуто", @"Expanded");
    UIButton *edit = [UIButton buttonWithType:UIButtonTypeSystem];
    [edit setTitle:LTTitle(@"Править", @"Edit") forState:UIControlStateNormal];
    [edit addTarget:self action:@selector(manage:) forControlEvents:UIControlEventTouchUpInside];
    [edit setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    edit.tag = index;
    edit.hidden = index >= (NSInteger)self.names.count;
    UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[title, edit]];
    header.layoutMarginsRelativeArrangement = YES;
    header.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(6, 16, 6, 16);
    header.spacing = 12;
    return header;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.groups.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.groups.count) return 0;
    if ([self.collapsed containsObject:index < (NSInteger)self.names.count ? self.names[index] : @""]) return 0;
    return [self.groups[index] count];
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)index {
    return index < (NSInteger)self.names.count ? self.names[index] : LTTitle(@"Без папки", @"Unfiled");
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)index {
    return index == (NSInteger)self.names.count ? LTTitle(@"Только загруженные чаты. Нажмите на чат, чтобы открыть или переместить его.",
        @"Loaded chats only. Tap a chat to open or move it.") : nil;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"folder"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"folder"];
    id chat = path.section >= 0 && path.section < (NSInteger)self.groups.count &&
              path.row >= 0 && path.row < (NSInteger)[self.groups[path.section] count]
        ? self.groups[path.section][path.row] : nil;
    id name = LTObject(chat, @"name");
    cell.textLabel.text = [name isKindOfClass:NSString.class] && [name length] ? name : LTTitle(@"Чат", @"Chat");
    return cell;
}
- (void)openChat:(NSString *)chat {
    if (![self valid]) { [self reload]; return; }
    [self done];
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *page = inbox;
        if (![self valid] || !page.viewIfLoaded.window.isKeyWindow || page.presentedViewController) return;
        id controller = LTObject(self.source, @"handlerSectionController");
        SEL select = NSSelectorFromString(@"didSelectItemAtIndex:");
        Method action = LTMethod(object_getClass(controller), select, "v24@0:8q16");
        if (action && [controller isKindOfClass:NSClassFromString(@"AWEIMInboxDMSectionController")] &&
            LTObject(controller, @"viewModel") == self.source && LTObject(controller, @"viewController") == page) {
            NSInteger index = LTFolderIndex(controller, chat, NSClassFromString(@"AWEIMInboxCellViewModel"));
            if (index != NSNotFound) {
                ((void (*)(id, SEL, NSInteger))method_getImplementation(action))(controller, select, index);
                return;
            }
        }
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:LTTitle(@"Чат недоступен в списке", @"Chat unavailable in inbox")
            message:LTTitle(@"Обновите входящие и повторите попытку.", @"Refresh your inbox and try again.")
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [page presentViewController:alert animated:YES completion:nil];
    });
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (path.section >= (NSInteger)self.groups.count ||
        path.row >= (NSInteger)[self.groups[path.section] count]) { [self reload]; return; }
    NSString *chat = LTChatID(self.groups[path.section][path.row]);
    if (![self valid] || !chat) { [self reload]; return; }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:LTTitle(@"Чат", @"Chat")
        message:self.names.count ? LTTitle(@"Откройте чат или выберите папку для перемещения.", @"Open chat or select a destination folder.") : nil
        preferredStyle:UIAlertControllerStyleActionSheet];
    [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Открыть чат", @"Open chat")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { [self openChat:chat]; }]];
    if (!self.names.count) [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Создать папку", @"Create folder")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { [self createFolder]; }]];
    for (NSInteger i = 0; i < (NSInteger)self.groups.count; i++) {
        if (i == path.section) continue;
        NSString *name = i < (NSInteger)self.names.count ? self.names[i] : nil;
        [alert addAction:[UIAlertAction actionWithTitle:[self tableView:tableView titleForHeaderInSection:i]
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                LTFolderMove(self.folders, chat, name);
                [self save];
            }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    alert.popoverPresentationController.sourceView = tableView;
    alert.popoverPresentationController.sourceRect = [tableView rectForRowAtIndexPath:path];
    [self presentViewController:alert animated:YES completion:nil];
}
@end

static void updateFolders(UIViewController *page) {
    UIView *view = page.viewIfLoaded;
    if (!view) return;
    UIButton *button = objc_getAssociatedObject(view, &buttonKey);
    if (!LTEnabled(@"chat.folders")) { closeFolders(); button.hidden = YES; return; }
    if (!button) {
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithHandler:^(UIAction *action) {
            UIViewController *page = inbox;
            NSString *key = accountKey();
            if (!page.viewIfLoaded.window.isKeyWindow || page.presentedViewController || folderPanel) return;
            if (!key || !section) {
                UIAlertController *alert = [UIAlertController alertControllerWithTitle:LTTitle(@"Чаты не загружены", @"Chats unavailable")
                    message:nil preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
                [page presentViewController:alert animated:YES completion:nil];
                return;
            }
            LTFolders *list = [[LTFolders alloc] initWithStyle:UITableViewStyleInsetGrouped];
            list.key = key;
            list.source = section;
            UINavigationController *panel = LTMenuNavigation(list, YES);
            folderPanel = panel;
            [page addChildViewController:panel];
            panel.view.translatesAutoresizingMaskIntoConstraints = NO;
            [page.view addSubview:panel.view];
            UILayoutGuide *safe = page.view.safeAreaLayoutGuide;
            [NSLayoutConstraint activateConstraints:@[
                [panel.view.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
                [panel.view.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
                [panel.view.topAnchor constraintEqualToAnchor:safe.topAnchor],
                [panel.view.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor]
            ]];
            [panel didMoveToParentViewController:page];
        }]];
        button.backgroundColor = UIColor.secondarySystemBackgroundColor;
        button.layer.cornerRadius = 22;
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [view addSubview:button];
        [NSLayoutConstraint activateConstraints:@[
            [button.leadingAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.leadingAnchor constant:12],
            [button.bottomAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.bottomAnchor constant:-12],
            [button.heightAnchor constraintEqualToConstant:44], [button.widthAnchor constraintGreaterThanOrEqualToConstant:96]
        ]];
        objc_setAssociatedObject(view, &buttonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    button.hidden = NO;
    [button setTitle:LTTitle(@"Папки", @"Folders") forState:UIControlStateNormal];
}

void LTInstallFolders(void) {
    NSString *name = @"TTKInboxWidgetViewController";
    LTAfter(@"AWEIMInboxDMSectionViewModel", @"viewControllerDidAppear", ^(id owner) { section = owner; });
    for (NSString *event in @[@"didFinishLogin", @"didFinishLogout"])
        LTAfter(name, event, ^(id owner) { closeFolders(); section = nil; });
    SEL sel = @selector(viewDidAppear:);
    Class cls = NSClassFromString(name);
    Method method = LTMethod(cls, sel, "v20@0:8B16");
    if (!method) return;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIViewController *owner, BOOL animated) {
        ((void(*)(id,SEL,BOOL))prior)(owner, sel, animated);
        if (inbox != owner) closeFolders();
        inbox = owner;
        LTFolders *list = (LTFolders *)folderPanel.topViewController;
        if ([list isKindOfClass:LTFolders.class]) [list reload];
        updateFolders(owner);
    }), method_getTypeEncoding(method));
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"chat.folders"]) updateFolders(inbox);
        }];
}
