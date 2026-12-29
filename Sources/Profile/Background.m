#import "../Runtime.h"
#import "../Post/Formats.h"
#import "Background.h"
#import "Wallpaper.h"

extern void LTExportFiles(UIViewController *, NSArray<NSURL *> *, NSString *, LTMediaType);

static char pendingKey, buttonKey;

@interface LTBackgroundSource : NSObject
@property(nonatomic, weak) UIViewController *page;
@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, strong) NSURL *url;
@property(nonatomic) LTMediaType type;
@end
@implementation LTBackgroundSource
@end

static void rememberBackground(UIViewController *source, id request) {
    if (![source isKindOfClass:UIViewController.class]) return;
    UIWindow *window = source.viewIfLoaded.window;
    if (!window) return;
    objc_setAssociatedObject(window, &pendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!LTEnabled(@"profile.background")) return;
    Class other = NSClassFromString(@"TTKProfileOtherViewController");
    while (source && ![source isKindOfClass:other]) source = source.parentViewController;
    LTMediaType type = LTImage;
    NSURL *url = LTBackgroundMedia(request, LTObject(source, @"user"), &type);
    if (!url) return;
    LTBackgroundSource *media = [LTBackgroundSource new];
    media.page = source;
    media.identifier = LTObject(request, @"userID");
    media.url = url;
    media.type = type;
    // The Swift preview has no Objective-C getter for its request. Consume the pending
    // media once, only in the same window and presentation chain.
    objc_setAssociatedObject(window, &pendingKey, media, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (objc_getAssociatedObject(window, &pendingKey) == media)
            objc_setAssociatedObject(window, &pendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    });
}

static BOOL hasSave(UIView *view, UIViewController *preview) {
    if (view.hidden || view.alpha < 0.01) return NO;
    if ([view isKindOfClass:UIControl.class]) {
        UIControl *control = (UIControl *)view;
        for (id target in control.allTargets) {
            if (target != preview && ![target isKindOfClass:NSClassFromString(
                @"_TtC21TikTokUserProfileImpl43TTKProfileBackgroundVideoPreviewContentView")]) continue;
            if ([[control actionsForTarget:target forControlEvent:UIControlEventTouchUpInside] containsObject:@"saveTapped"] ||
                [[control actionsForTarget:target forControlEvent:UIControlEventPrimaryActionTriggered] containsObject:@"saveTapped"]) return YES;
        }
    }
    for (UIView *child in view.subviews) if (hasSave(child, preview)) return YES;
    return NO;
}

static void layoutDownload(UIViewController *preview) {
    UIView *view = preview.viewIfLoaded;
    UIWindow *window = view.window;
    if (!window) return;
    UIButton *button = objc_getAssociatedObject(preview, &buttonKey);
    if (button) {
        button.hidden = !LTEnabled(@"profile.background") || hasSave(view, preview);
        return;
    }
    LTBackgroundSource *media = objc_getAssociatedObject(window, &pendingKey);
    if (!media || !media.page || !LTEnabled(@"profile.background")) return;
    UIViewController *presenter = preview.presentingViewController;
    if (!presenter) return;
    UIViewController *ancestor = media.page;
    while (ancestor && ancestor != presenter) ancestor = ancestor.parentViewController;
    if (!ancestor || !LTBackgroundUser(LTObject(media.page, @"user"), media.identifier)) return;
    objc_setAssociatedObject(window, &pendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    BOOL nativeSave = hasSave(view, preview);
    __weak UIViewController *weakPreview = preview;
    UIAction *save = [UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"arrow.down.to.line"]
        identifier:nil handler:^(UIAction *action) {
            UIViewController *page = weakPreview;
            if (!page.viewIfLoaded.window || page.presentedViewController || !LTEnabled(@"profile.background") ||
                !LTBackgroundUser(LTObject(media.page, @"user"), media.identifier)) return;
            LTRecord(@"profile.background", 1);
            LTExportFiles(page, @[media.url], @"Background", media.type);
        }];
    button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:save];
    button.hidden = nativeSave;
    button.accessibilityLabel = LTTitle(@"Сохранить фон профиля", @"Save profile background");
    button.backgroundColor = [UIColor colorWithWhite:0 alpha:0.42];
    button.tintColor = UIColor.whiteColor;
    button.layer.cornerRadius = 22;
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [view addSubview:button];
    [NSLayoutConstraint activateConstraints:@[
        [button.widthAnchor constraintEqualToConstant:44], [button.heightAnchor constraintEqualToConstant:44],
        [button.trailingAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.trailingAnchor constant:-16],
        [button.bottomAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.bottomAnchor constant:-16]
    ]];
    objc_setAssociatedObject(preview, &buttonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static NSString *editorAccount(void) {
    return LTObject(LTObject(NSClassFromString(@"AWEUser"), @"currentUser"), @"userID");
}

static BOOL needsEditorEntry(UIViewController *page) {
    if (!LTWallpaperOwner(page, editorAccount(), NSUserDefaults.standardUserDefaults)) return NO;
    UIView *native = LTObject(page, @"profileBackgroundChangeButton");
    if (!native) return YES;
    if (![native isKindOfClass:UIView.class] ||
        ([native isKindOfClass:UIControl.class] && ![(UIControl *)native isEnabled])) return NO;
    // A visible child of a collapsed header has no usable edit button.
    // Do not mistake a scrolled-off header for a missing control.
    for (UIView *node = native; node; node = node.superview) {
        if (node.hidden || node.alpha < 0.01) return YES;
        if (node == page.viewIfLoaded) return NO;
    }
    return !native.window;
}

static void layoutEditor(UIViewController *page) {
    static char footerKey, barKey;
    UIButton *button = objc_getAssociatedObject(page, &footerKey);
    UIBarButtonItem *item = objc_getAssociatedObject(page, &barKey);
    if (!button && !item && !LTEnabled(@"profile.enableBackground")) return;
    UITableView *table = LTObject(page, @"tableView");
    if (![table isKindOfClass:UITableView.class]) return;
    NSArray *items = page.navigationItem.rightBarButtonItems ?: @[];
    BOOL show = needsEditorEntry(page);
    LTEditorSlot slot = LTBackgroundSlot(show, !table.tableFooterView || table.tableFooterView == button,
        page.navigationController && !page.navigationController.navigationBarHidden,
        !table.tableHeaderView || table.tableHeaderView == button);
    BOOL footer = slot == LTEditorFooter, bar = slot == LTEditorBar, header = slot == LTEditorHeader;
    BOOL available = show && !LTFlag(page, @"p_isProfileBackgroundChangeButtonSpinnerVisible") &&
        !LTFlag(page, @"p_isSocialAvatarGenerationFailed");
    if (button && button.enabled != available) button.enabled = available;
    if (item && item.enabled != available) item.enabled = available;
    if (!footer && button && table.tableFooterView == button) table.tableFooterView = nil;
    if (!header && button && table.tableHeaderView == button) table.tableHeaderView = nil;
    if (!bar && item && [items containsObject:item]) {
        NSMutableArray *other = items.mutableCopy;
        [other removeObjectIdenticalTo:item];
        page.navigationItem.rightBarButtonItems = other.count ? other : nil;
    }
    if (slot == LTEditorHidden || (footer && button && table.tableFooterView == button) ||
        (header && button && table.tableHeaderView == button) ||
        (bar && item && [items containsObject:item])) return;
    __weak UIViewController *weakPage = page;
    UIAction *edit = [UIAction actionWithTitle:LTTitle(@"Фон профиля", @"Profile background") image:nil
        identifier:nil handler:^(UIAction *action) {
            UIViewController *owner = weakPage;
            UIWindow *window = owner.viewIfLoaded.window;
            if (!window.isKeyWindow || window.windowScene.activationState != UISceneActivationStateForegroundActive ||
                owner.presentedViewController || owner.isBeingDismissed || owner.isMovingFromParentViewController ||
                (owner.navigationController && owner.navigationController.visibleViewController != owner) ||
                !needsEditorEntry(owner)) return;
            if (LTStartWallpaperEditor(owner, editorAccount(), NSUserDefaults.standardUserDefaults))
                LTRecord(@"profile.editBackground", 1);
        }];
    if (footer || header) {
        if (!button) {
            button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:edit];
            button.enabled = available;
            button.frame = CGRectMake(0, 0, CGRectGetWidth(table.bounds), 52);
            button.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            objc_setAssociatedObject(page, &footerKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (header) table.tableHeaderView = button;
        else table.tableFooterView = button;
    } else if (bar) {
        if (!item) {
            item = [[UIBarButtonItem alloc] initWithPrimaryAction:edit];
            item.enabled = available;
            objc_setAssociatedObject(page, &barKey, item, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        page.navigationItem.rightBarButtonItems = [items arrayByAddingObject:item];
    }
}

static BOOL installEditor(void) {
    NSString *name = @"TIKTOKProfileEditMainViewController";
    Class cls = NSClassFromString(name);
    if (![cls isSubclassOfClass:UIViewController.class] || !LTWallpaperEditorSupported(cls) ||
        !LTMethod(cls, NSSelectorFromString(@"tableView"), "@16@0:8") ||
        !LTMethod(cls, @selector(viewDidLayoutSubviews), "v16@0:8")) return NO;
    NSHashTable *pages = NSHashTable.weakObjectsHashTable;
    LTAfter(name, @"viewDidLayoutSubviews", ^(UIViewController *page) {
        [pages addObject:page];
        layoutEditor(page);
    });
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"profile.enableBackground"])
                for (UIViewController *page in pages.allObjects) [page.viewIfLoaded setNeedsLayout];
        }];
    return YES;
}

void LTInstallBackground(void) {
    LTRecord(@"profile.enableBackground", installEditor() ? 0 : -1);

    Class coordinator = NSClassFromString(@"_TtC25TikTokProfilePlatformImpl31TTKProfileBackgroundCoordinator");
    NSString *preview = @"_TtC25TikTokProfilePlatformImpl41TTKProfileBackgroundPreviewViewController";
    SEL start = NSSelectorFromString(@"startEditFlowFrom:request:completion:");
    Method m = LTMethod(coordinator, start, "v40@0:8@16@24@?32");
    if (!m || !LTMethod(NSClassFromString(preview), @selector(viewDidLayoutSubviews), "v16@0:8")) {
        LTRecord(@"profile.background", -1);
        return;
    }
    LTRecord(@"profile.background", 0);
    IMP prior = method_getImplementation(m);
    IMP hook = imp_implementationWithBlock(^(id owner, id source, id request, id completion) {
        if (NSThread.isMainThread) rememberBackground(source, request);
        ((void(*)(id, SEL, id, id, id))prior)(owner, start, source, request, completion);
    });
    class_replaceMethod(coordinator, start, hook, method_getTypeEncoding(m));
    LTAfter(preview, @"viewDidLayoutSubviews", ^(id owner) { layoutDownload(owner); });
}
