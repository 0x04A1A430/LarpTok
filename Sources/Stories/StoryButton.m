#import "../Runtime.h"
#import "StoryModel.h"

extern void LTUpdateStorySeen(UIViewController *page);
extern void LTShowPost(UIViewController *presenter, id post, BOOL tap, BOOL panel);

@interface LTStoryButton : UIButton
@property(nonatomic, weak) UIViewController *owner;
@property(nonatomic, weak) id pressedStory;
@end

@implementation LTStoryButton
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.tintColor = UIColor.whiteColor;
    self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.23];
    self.layer.cornerRadius = 22;
    [self setImage:[UIImage systemImageNamed:@"arrow.down"] forState:UIControlStateNormal];
    [self addTarget:self action:@selector(pressed) forControlEvents:UIControlEventTouchDown];
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    [self addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)]];
    return self;
}

- (void)pressed { self.pressedStory = LTCurrentPublicStory(self.owner); }
- (void)tapped { [self openWithTap:YES]; }
- (void)held:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) [self openWithTap:NO];
}
- (BOOL)accessibilityActivate {
    [self pressed];
    return [self openWithTap:YES];
}

- (BOOL)openWithTap:(BOOL)tap {
    if (!self.window || !LTEnabled(@"display.post")) return NO;
    UIViewController *presenter = LTTopController(self.window);
    if (![self isDescendantOfView:presenter.viewIfLoaded] || presenter.isBeingDismissed) return NO;
    // Stories may advance between touch-down and recognition of a long press.
    id post = LTCurrentPublicStory(self.owner);
    if (!post || post != self.pressedStory) {
        LTRecord(@"story.unavailable", 1);
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"LarpTok"
            message:LTTitle(@"Не удалось подтвердить текущую публичную историю.",
                            @"Could not confirm the current public story.")
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [presenter presentViewController:alert animated:YES completion:nil];
        return NO;
    }
    self.pressedStory = nil;
    LTRecord(@"story.actions", 1);
    LTShowPost(presenter, post, tap, NO);
    return YES;
}
@end

static void updateStoryButton(UIViewController *controller) {
    UIView *view = controller.viewIfLoaded;
    if (!view) return;
    static char buttonKey;
    LTStoryButton *button = objc_getAssociatedObject(view, &buttonKey);
    if (!LTEnabled(@"display.post")) { button.hidden = YES; return; }
    if (!button) {
        button = [[LTStoryButton alloc] initWithFrame:CGRectMake(0, 0, 44, 44)];
        button.owner = controller;
        [view addSubview:button];
        objc_setAssociatedObject(view, &buttonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    button.hidden = NO;
    button.accessibilityLabel = LTTitle(@"Действия с историей", @"Story actions");
    button.accessibilityHint = LTTitle(@"Удерживайте для полного меню", @"Hold for the full menu");
    CGRect safe = view.safeAreaLayoutGuide.layoutFrame;
    button.center = CGPointMake(CGRectGetMaxX(safe) - 28, CGRectGetMinY(safe) + 76);
}

void LTInstallStoryButton(void) {
    NSString *name = @"TTKStory2FeedViewController";
    Method layout = LTMethod(NSClassFromString(name), @selector(viewDidLayoutSubviews), "v16@0:8");
    LTRecord(@"story.actions", layout ? 0 : -1);
    if (!layout) return;
    NSHashTable<UIViewController *> *pages = [NSHashTable weakObjectsHashTable];
    LTAfter(name, @"viewDidLayoutSubviews", ^(id owner) {
        [pages addObject:owner];
        LTUpdateStorySeen(owner);
        updateStoryButton(owner);
    });
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"story.localSeen"]) {
                for (UIViewController *page in pages.allObjects) LTUpdateStorySeen(page);
            } else if ([note.object isEqual:@"display.post"]) {
                for (UIViewController *page in pages.allObjects) updateStoryButton(page);
            }
        }];
}
