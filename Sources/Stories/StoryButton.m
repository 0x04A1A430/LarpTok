#import "../Runtime.h"
#import "StoryModel.h"

extern void LTUpdateStorySeen(UIViewController *page);
extern UIButton *LTPostButton(id (^resolve)(void));

static void updateStoryButton(UIViewController *controller) {
    UIView *view = controller.viewIfLoaded;
    if (!view) return;
    static char buttonKey;
    UIButton *button = objc_getAssociatedObject(view, &buttonKey);
    CGRect safe = view.safeAreaLayoutGuide.layoutFrame;
    if (!LTEnabled(@"display.post") || safe.size.width < 56 || safe.size.height < 120) {
        if (button && !button.hidden) {
            [button cancelTrackingWithEvent:nil];
            button.hidden = YES;
        }
        return;
    }
    if (!button) {
        __weak UIViewController *weakOwner = controller;
        button = LTPostButton(^id{
            UIViewController *page = weakOwner;
            if (!page.viewIfLoaded.window.isKeyWindow || !LTEnabled(@"display.post")) return nil;
            return LTCurrentPublicStory(page);
        });
        button.tintColor = UIColor.whiteColor;
        button.backgroundColor = [UIColor colorWithWhite:0 alpha:0.23];
        button.layer.cornerRadius = 22;
        [button setImage:[UIImage systemImageNamed:@"arrow.down"] forState:UIControlStateNormal];
        button.accessibilityLabel = LTTitle(@"Скачать историю", @"Download story");
        objc_setAssociatedObject(view, &buttonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (button.superview != view) [view addSubview:button];
    if (button.hidden) button.hidden = NO;
    CGRect frame = CGRectMake(CGRectGetMaxX(safe) - 50, CGRectGetMinY(safe) + 54, 44, 44);
    if (!CGRectEqualToRect(frame, button.frame)) button.frame = frame;
    if (view.subviews.lastObject != button) [view bringSubviewToFront:button];
}

void LTInstallStoryButton(void) {
    NSString *name = @"TTKStory2FeedViewController";
    Method layout = LTMethod(NSClassFromString(name), @selector(viewDidLayoutSubviews), "v16@0:8");
    LTRecord(@"story.actions", layout ? 0 : -1);
    if (!layout) return;
    NSHashTable<UIViewController *> *pages = [NSHashTable weakObjectsHashTable];
    void (^refresh)(UIViewController *) = ^(UIViewController *owner) {
        if (!NSThread.isMainThread) return;
        [pages addObject:owner];
        LTUpdateStorySeen(owner);
        updateStoryButton(owner);
    };
    LTAfter(name, @"viewDidLayoutSubviews", refresh);
    // TikTok adds transition views after the first layout and may remove our button.
    SEL appear = @selector(viewDidAppear:);
    Class cls = NSClassFromString(name);
    Method method = LTMethod(cls, appear, "v20@0:8B16");
    if (method) {
        void (*original)(id, SEL, BOOL) = (void *)method_getImplementation(method);
        class_replaceMethod(cls, appear, imp_implementationWithBlock(^(UIViewController *page, BOOL animated) {
            original(page, appear, animated);
            refresh(page);
        }), method_getTypeEncoding(method));
    }
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"story.localSeen"]) {
                for (UIViewController *page in pages.allObjects) LTUpdateStorySeen(page);
            } else if ([note.object isEqual:@"display.post"]) {
                for (UIViewController *page in pages.allObjects) updateStoryButton(page);
            }
        }];
}
