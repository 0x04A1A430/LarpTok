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
    NSHashTable<UIViewController *> *viewers = [NSHashTable weakObjectsHashTable];
    void (^layout)(id) = ^(id owner) {
        if (!NSThread.isMainThread) return;
        UIViewController *viewer = owner;
        UIView *view = viewer.viewIfLoaded;
        if (!view) return;
        [viewers addObject:viewer];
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
        }
        // The native viewer can rebuild its controls without replacing the root view.
        if (button.superview != view) [view addSubview:button];
        if (button.displayedMessage != message) {
            [button cancelTrackingWithEvent:nil];
            button.displayedMessage = message;
        }
        if (button.hidden) button.hidden = NO;
        CGRect frame = CGRectMake(CGRectGetMaxX(area) - 128, CGRectGetMaxY(area) - 108, 116, 44);
        if (!CGRectEqualToRect(frame, button.frame)) button.frame = frame;
        if (view.subviews.lastObject != button) [view bringSubviewToFront:button];
    };
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    for (NSString *name in @[@"LTOptionChanged", UIWindowDidBecomeKeyNotification, UIApplicationDidBecomeActiveNotification]) {
        [center addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([name isEqual:@"LTOptionChanged"] && ![note.object isEqual:@"chat.saveMedia"]) return;
            for (UIViewController *viewer in viewers.allObjects) {
                UIWindow *window = viewer.viewIfLoaded.window;
                if (!window || ([name isEqual:UIWindowDidBecomeKeyNotification] && note.object != window)) continue;
                layout(viewer);
            }
        }];
    }
    for (NSString *event in @[@"viewDidLayoutSubviews", @"containerWillDisplay", @"p_didRenderFirstFrame",
                              @"p_publishBottomRightAccessoryState", @"p_trackTopDownloadButtonDisplayedIfNeeded"])
        LTAfter(name, event, layout);
    for (NSString *event in @[@"containerDidEndDisplaying", @"p_reset"])
        LTAfter(name, event, ^(id viewer) {
            if (!NSThread.isMainThread) return;
            [viewers removeObject:viewer];
            hideShortcut(viewer);
        });
    for (NSString *event in @[@"containerDidFullyDisplayWithReason:", @"pageLifecycleDidChange:"]) {
        SEL display = NSSelectorFromString(event);
        Method displayed = LTMethod(cls, display, "v24@0:8q16");
        if (!displayed) continue;
        void (*original)(id, SEL, NSInteger) = (void *)method_getImplementation(displayed);
        IMP hook = imp_implementationWithBlock(^(id viewer, NSInteger reason) {
            original(viewer, display, reason);
            layout(viewer);
        });
        class_replaceMethod(cls, display, hook, method_getTypeEncoding(displayed));
    }
    // Photos need not render a video frame after the user unmasks them.
    SEL unmask = NSSelectorFromString(@"didUnmaskMediaMessage:");
    Method unmasked = LTMethod(cls, unmask, "v24@0:8@16");
    if (unmasked) {
        void (*original)(id, SEL, id) = (void *)method_getImplementation(unmasked);
        class_replaceMethod(cls, unmask, imp_implementationWithBlock(^(id viewer, id message) {
            original(viewer, unmask, message);
            layout(viewer);
        }), method_getTypeEncoding(unmasked));
    }
}
