#import "../Runtime.h"
#import "MediaShortcut.h"

static char buttonKey;

@interface LTMediaSaveButton : UIButton
@property(nonatomic, weak) id displayedMessage;
@end
@implementation LTMediaSaveButton
@end

static void hideShortcut(UIViewController *viewer) {
    LTMediaSaveButton *button = objc_getAssociatedObject(viewer.viewIfLoaded, &buttonKey);
    [button cancelTrackingWithEvent:nil];
    button.displayedMessage = nil;
    button.hidden = YES;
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
    void (^layout)(id) = ^(id owner) {
        if (!NSThread.isMainThread) return;
        UIViewController *viewer = owner;
        UIView *view = viewer.viewIfLoaded;
        LTMediaSaveButton *button = objc_getAssociatedObject(view, &buttonKey);
        id message = LTEnabled(@"chat.saveMedia") ? LTObject(owner, @"message") : nil;
        CGRect area = view.safeAreaLayoutGuide.layoutFrame;
        if (!view.window.isKeyWindow || area.size.width < 160 || area.size.height < 210 ||
            !LTCanSaveChatMedia(viewer, message)) {
            if (button && !button.hidden) hideShortcut(viewer);
            return;
        }
        if (!button) {
            __weak UIViewController *weakViewer = viewer;
            UIAction *save = [UIAction actionWithTitle:LTTitle(@"Сохранить", @"Save") image:nil identifier:nil
                handler:^(UIAction *action) {
                    UIViewController *current = weakViewer;
                    LTMediaSaveButton *sender = objc_getAssociatedObject(current.viewIfLoaded, &buttonKey);
                    if (!sender.window.isKeyWindow || sender.hidden || current.presentedViewController ||
                        !LTEnabled(@"chat.saveMedia") || !LTCanSaveChatMedia(current, sender.displayedMessage)) return;
                    Method tap = LTMethod(current.class, download, "v16@0:8");
                    if (!tap) return;
                    LTRecord(@"chat.saveMedia", 1);
                    ((void (*)(id, SEL))method_getImplementation(tap))(current, download);
                }];
            button = [LTMediaSaveButton new];
            [button setTitle:save.title forState:UIControlStateNormal];
            [button addAction:save forControlEvents:UIControlEventPrimaryActionTriggered];
            button.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.65];
            button.tintColor = UIColor.whiteColor;
            button.layer.cornerRadius = 22;
            objc_setAssociatedObject(view, &buttonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [view addSubview:button];
        }
        if (button.displayedMessage != message) {
            [button cancelTrackingWithEvent:nil];
            button.displayedMessage = message;
        }
        button.hidden = NO;
        button.frame = CGRectMake(CGRectGetMaxX(area) - 128, CGRectGetMaxY(area) - 108, 116, 44);
        if (view.subviews.lastObject != button) [view bringSubviewToFront:button];
    };
    for (NSString *event in @[@"viewDidLayoutSubviews", @"p_didRenderFirstFrame", @"p_publishBottomRightAccessoryState"])
        LTAfter(name, event, layout);
    for (NSString *event in @[@"containerDidEndDisplaying", @"p_reset"])
        LTAfter(name, event, ^(id viewer) { hideShortcut(viewer); });
    SEL display = NSSelectorFromString(@"containerDidFullyDisplayWithReason:");
    Method displayed = LTMethod(cls, display, "v24@0:8q16");
    if (!displayed) return;
    void (*original)(id, SEL, NSInteger) = (void *)method_getImplementation(displayed);
    IMP hook = imp_implementationWithBlock(^(id viewer, NSInteger reason) {
        original(viewer, display, reason);
        layout(viewer);
    });
    class_replaceMethod(cls, display, hook, method_getTypeEncoding(displayed));
}
