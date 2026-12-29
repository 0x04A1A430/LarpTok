#import "../Runtime.h"

static char buttonKey;

static BOOL canSave(UIViewController *owner) {
    return LTEnabled(@"chat.saveMedia") && LTObject(owner, @"message") &&
        LTFlag(owner, @"p_showsTopDownloadButton");
}

void LTInstallChatMedia(void) {
    NSString *name = @"AWEIMChatRoomDMMediaDetailCellController";
    Class cls = NSClassFromString(name);
    SEL download = NSSelectorFromString(@"didTapDownloadButton");
    if (![cls isSubclassOfClass:UIViewController.class] ||
        !LTMethod(cls, @selector(viewDidLayoutSubviews), "v16@0:8") ||
        !LTMethod(cls, NSSelectorFromString(@"p_showsTopDownloadButton"), "B16@0:8") ||
        !LTMethod(cls, NSSelectorFromString(@"message"), "@16@0:8") ||
        !LTMethod(cls, download, "v16@0:8")) {
        LTRecord(@"chat.saveMedia", -1);
        return;
    }
    LTRecord(@"chat.saveMedia", 0);
    LTAfter(name, @"viewDidLayoutSubviews", ^(id owner) {
        UIViewController *viewer = owner;
        UIView *view = viewer.viewIfLoaded;
        UIButton *button = objc_getAssociatedObject(view, &buttonKey);
        CGRect area = view.safeAreaLayoutGuide.layoutFrame;
        if (area.size.width < 160 || area.size.height < 210 || !canSave(viewer)) {
            button.hidden = YES;
            return;
        }
        if (!button) {
            __weak UIViewController *weakViewer = viewer;
            UIAction *save = [UIAction actionWithTitle:LTTitle(@"Сохранить", @"Save") image:nil identifier:nil
                handler:^(UIAction *action) {
                    UIViewController *current = weakViewer;
                    if (!current.viewIfLoaded.window.isKeyWindow || current.presentedViewController || !canSave(current)) return;
                    Method tap = LTMethod(current.class, download, "v16@0:8");
                    if (!tap) return;
                    LTRecord(@"chat.saveMedia", 1);
                    ((void (*)(id, SEL))method_getImplementation(tap))(current, download);
                }];
            button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:save];
            button.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.65];
            button.tintColor = UIColor.whiteColor;
            button.layer.cornerRadius = 22;
            objc_setAssociatedObject(view, &buttonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [view addSubview:button];
        }
        button.hidden = NO;
        button.frame = CGRectMake(CGRectGetMaxX(area) - 128, CGRectGetMaxY(area) - 108, 116, 44);
        if (view.subviews.lastObject != button) [view bringSubviewToFront:button];
    });
}
