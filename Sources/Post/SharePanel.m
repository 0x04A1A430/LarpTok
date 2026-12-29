#import "../Runtime.h"
#import "PostContext.h"

extern void LTShowPost(UIViewController *, id, BOOL, BOOL);
extern NSArray<UIAction *> *LTPanelActions(UIViewController *panel, id post);

static char panelButton;
static char panelRow;

static void detach(UIViewController *panel) {
    UIView *row = objc_getAssociatedObject(panel, &panelRow);
    if (!row) return;
    UITableView *table = LTObject(panel, @"tableView");
    if ([table isKindOfClass:UITableView.class] && table.tableHeaderView == row) table.tableHeaderView = nil;
    objc_setAssociatedObject(panel, &panelRow, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL addRow(UIViewController *panel, NSArray<UIAction *> *actions) {
    UITableView *table = LTObject(panel, @"tableView");
    if (![table isKindOfClass:UITableView.class] || table.tableHeaderView || table.bounds.size.width < 160) return NO;
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 0, table.bounds.size.width, 60)];
    scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    scroll.directionalLockEnabled = YES;
    scroll.showsHorizontalScrollIndicator = NO;
    CGFloat x = 14;
    for (UIAction *action in actions) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:action];
        button.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        button.tintColor = UIColor.labelColor;
        button.backgroundColor = UIColor.secondarySystemBackgroundColor;
        button.layer.cornerRadius = 16;
        button.frame = CGRectMake(x, 8, MAX(72, ceil(button.intrinsicContentSize.width) + 24), 44);
        [scroll addSubview:button];
        x = CGRectGetMaxX(button.frame) + 8;
    }
    scroll.contentSize = CGSizeMake(x + 6, 60);
    objc_setAssociatedObject(panel, &panelRow, scroll, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    table.tableHeaderView = scroll;
    return YES;
}

static void attach(UIViewController *panel) {
    UIButton *button = objc_getAssociatedObject(panel, &panelButton);
    detach(panel);
    if (!LTEnabled(@"media.panel")) { button.hidden = YES; return; }
    id model = LTPanelPost(panel, NSClassFromString(@"AWEAwemeModel"));
    if (!model) {
        LTRecord(@"panel.noPost", 1);
        button.hidden = YES;
        return;
    }
    NSArray<UIAction *> *actions = LTPanelActions(panel, model);
    if (!actions.count) { button.hidden = YES; return; }
    if (addRow(panel, actions)) {
        button.hidden = YES;
        LTRecord(@"panel.inline", 1);
        return;
    }
    if (!button) {
        __weak UIViewController *weakPanel = panel;
        UIAction *open = [UIAction actionWithHandler:^(UIAction *action) {
            UIViewController *current = weakPanel;
            id post = LTPanelPost(current, NSClassFromString(@"AWEAwemeModel"));
            if (!post || !current.viewIfLoaded.window || current.presentedViewController) return;
            LTRecord(@"panel.open", 1);
            LTShowPost(current, post, NO, YES);
        }];
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:open];
        button.accessibilityLabel = LTTitle(@"Действия LarpTok", @"LarpTok actions");
        button.backgroundColor = UIColor.secondarySystemBackgroundColor;
        button.tintColor = UIColor.labelColor;
        button.layer.cornerRadius = 22;
        [button setTitle:@"LarpTok" forState:UIControlStateNormal];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [panel.view addSubview:button];
        UILayoutGuide *safe = panel.view.safeAreaLayoutGuide;
        [NSLayoutConstraint activateConstraints:@[
            [button.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
            [button.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
            [button.widthAnchor constraintEqualToConstant:84],
            [button.heightAnchor constraintEqualToConstant:44]
        ]];
        objc_setAssociatedObject(panel, &panelButton, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        LTRecord(@"panel.attached", 1);
    }
    button.hidden = NO;
}

void LTInstallSharePanel(void) {
    SEL sel = @selector(viewDidAppear:);
    for (NSString *name in @[@"TTKNSharePanelViewController", @"TTKNSharePanelV2ViewController"]) {
        Class cls = NSClassFromString(name);
        Method method = LTMethod(cls, sel, "v20@0:8B16");
        LTRecord(name, method ? 0 : -1);
        if (!method) continue;
        IMP prior = method_getImplementation(method);
        class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIViewController *owner, BOOL animated) {
            ((void(*)(id, SEL, BOOL))prior)(owner, sel, animated);
            attach(owner);
        }), method_getTypeEncoding(method));
        SEL hide = @selector(viewDidDisappear:);
        Method end = LTMethod(cls, hide, "v20@0:8B16");
        if (!end) continue;
        IMP previous = method_getImplementation(end);
        class_replaceMethod(cls, hide, imp_implementationWithBlock(^(UIViewController *owner, BOOL animated) {
            ((void(*)(id, SEL, BOOL))previous)(owner, hide, animated);
            detach(owner);
        }), method_getTypeEncoding(end));
    }
}
