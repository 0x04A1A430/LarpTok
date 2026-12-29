#import "../Runtime.h"
#import "ChatAccess.h"
#import "Folders.h"

static __weak id section;
static __weak UIViewController *inbox;
static char buttonKey;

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
@end

@implementation LTFolders
- (BOOL)valid {
    return self.source && self.source == section && [self.key isEqual:accountKey()] && LTEnabled(@"chat.folders");
}

- (void)reload {
    if (![self valid]) { [self dismissViewControllerAnimated:YES completion:nil]; return; }
    self.names = [self.folders.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    NSMutableArray *groups = [NSMutableArray array];
    for (NSUInteger i = 0; i <= self.names.count; i++) [groups addObject:[NSMutableArray array]];
    id models = LTObject(self.source, @"chatModels");
    if ([models isKindOfClass:NSArray.class]) for (id chat in models) {
        if (![chat isKindOfClass:NSClassFromString(@"AWEIMChatModel")]) continue;
        NSString *identifier = LTChatID(chat);
        if (!identifier) continue;
        NSUInteger index = 0;
        for (NSString *name in self.names) {
            if ([self.folders[name] containsObject:identifier]) break;
            index++;
        }
        [groups[index] addObject:chat];
    }
    self.groups = groups;
    [self.tableView reloadData];
}

- (void)save {
    if (![self valid]) { [self dismissViewControllerAnimated:YES completion:nil]; return; }
    [NSUserDefaults.standardUserDefaults setObject:self.folders forKey:self.key];
    [self reload];
}

- (void)done { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = LTTitle(@"Папки", @"Folders");
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(done)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:LTTitle(@"Создать", @"Create")
        style:UIBarButtonItemStylePlain target:self action:@selector(createFolder)];
    self.folders = [[NSUserDefaults.standardUserDefaults dictionaryForKey:self.key] mutableCopy] ?: [NSMutableDictionary dictionary];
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
        if (!name) { [self editName:old]; return; }
        NSArray *items = old ? self.folders[old] : @[];
        if (old) [self.folders removeObjectForKey:old];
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
            [self save];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)index {
    UILabel *title = [UILabel new];
    title.text = [self tableView:tableView titleForHeaderInSection:index];
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    title.textColor = UIColor.secondaryLabelColor;
    title.numberOfLines = 0;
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
    id name = LTObject(self.groups[path.section][path.row], @"name");
    cell.textLabel.text = [name isKindOfClass:NSString.class] && [name length] ? name : LTTitle(@"Чат", @"Chat");
    return cell;
}
- (void)openChat:(NSString *)chat {
    if (![self valid]) { [self reload]; return; }
    [self dismissViewControllerAnimated:YES completion:^{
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
    }];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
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
    if (!LTEnabled(@"chat.folders")) { button.hidden = YES; return; }
    if (!button) {
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithHandler:^(UIAction *action) {
            UIViewController *page = inbox;
            NSString *key = accountKey();
            if (!page.viewIfLoaded.window.isKeyWindow || page.presentedViewController) return;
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
            [page presentViewController:[[UINavigationController alloc] initWithRootViewController:list] animated:YES completion:nil];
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
        LTAfter(name, event, ^(id owner) { section = nil; });
    SEL sel = @selector(viewDidAppear:);
    Class cls = NSClassFromString(name);
    Method method = LTMethod(cls, sel, "v20@0:8B16");
    if (!method) return;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIViewController *owner, BOOL animated) {
        ((void(*)(id,SEL,BOOL))prior)(owner, sel, animated);
        inbox = owner;
        updateFolders(owner);
    }), method_getTypeEncoding(method));
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"chat.folders"]) updateFolders(inbox);
        }];
}
