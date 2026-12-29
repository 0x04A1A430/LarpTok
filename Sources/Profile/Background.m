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
@end
@implementation LTBackgroundSource
@end

static void rememberPhoto(UIViewController *source, id request) {
    if (![source isKindOfClass:UIViewController.class]) return;
    UIWindow *window = source.viewIfLoaded.window;
    if (!window) return;
    objc_setAssociatedObject(window, &pendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!LTEnabled(@"profile.background")) return;
    Class other = NSClassFromString(@"TTKProfileOtherViewController");
    while (source && ![source isKindOfClass:other]) source = source.parentViewController;
    NSURL *url = LTBackgroundPhoto(request, LTObject(source, @"user"));
    if (!url) return;
    LTBackgroundSource *photo = [LTBackgroundSource new];
    photo.page = source;
    photo.identifier = LTObject(request, @"userID");
    photo.url = url;
    // The Swift preview has no Objective-C getter for its request. Consume the pending
    // photo once, only in the same window and presentation chain.
    objc_setAssociatedObject(window, &pendingKey, photo, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (objc_getAssociatedObject(window, &pendingKey) == photo)
            objc_setAssociatedObject(window, &pendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    });
}

static BOOL hasSave(UIView *view, UIViewController *preview) {
    if (view.hidden || view.alpha < 0.01) return NO;
    if ([view isKindOfClass:UIControl.class]) {
        UIControl *control = (UIControl *)view;
        if ([[control actionsForTarget:preview forControlEvent:UIControlEventTouchUpInside] containsObject:@"saveTapped"] ||
            [[control actionsForTarget:preview forControlEvent:UIControlEventPrimaryActionTriggered] containsObject:@"saveTapped"]) return YES;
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
    LTBackgroundSource *photo = objc_getAssociatedObject(window, &pendingKey);
    if (!photo || !photo.page || !LTEnabled(@"profile.background")) return;
    UIViewController *presenter = preview.presentingViewController;
    if (!presenter) return;
    UIViewController *ancestor = photo.page;
    while (ancestor && ancestor != presenter) ancestor = ancestor.parentViewController;
    if (!ancestor || !LTBackgroundUser(LTObject(photo.page, @"user"), photo.identifier)) return;
    objc_setAssociatedObject(window, &pendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (hasSave(view, preview)) return;
    __weak UIViewController *weakPreview = preview;
    UIAction *save = [UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"arrow.down.to.line"]
        identifier:nil handler:^(UIAction *action) {
            UIViewController *page = weakPreview;
            if (!page.viewIfLoaded.window || page.presentedViewController || !LTEnabled(@"profile.background") ||
                !LTBackgroundUser(LTObject(photo.page, @"user"), photo.identifier)) return;
            LTRecord(@"profile.background", 1);
            LTExportFiles(page, @[photo.url], @"Background", LTImage);
        }];
    button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:save];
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

void LTInstallBackground(void) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    BOOL flags = LTEnableWallpaper(object_getClass(NSClassFromString(@"TTKABTest")), prefs);
    BOOL generated = LTEnableWallpaper(NSClassFromString(@"ABTestCodeGen"), prefs);
    LTRecord(@"profile.enableBackground", (flags || generated) ? 0 : -1);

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
        if (NSThread.isMainThread) rememberPhoto(source, request);
        ((void(*)(id, SEL, id, id, id))prior)(owner, start, source, request, completion);
    });
    class_replaceMethod(coordinator, start, hook, method_getTypeEncoding(m));
    LTAfter(preview, @"viewDidLayoutSubviews", ^(id owner) { layoutDownload(owner); });
}
