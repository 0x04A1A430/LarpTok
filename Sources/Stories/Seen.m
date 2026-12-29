#import "../Runtime.h"
#import "StoryModel.h"
#import "Seen.h"

@interface LTStorySeen : UILabel
@property(nonatomic, weak) UIViewController *page;
@property(nonatomic, strong) NSTimer *timer;
@property(nonatomic, copy) NSString *account, *item;
@property(nonatomic) NSTimeInterval expiration;
@property(nonatomic) BOOL enabled, cleared, reattached;
@end

static BOOL storyVisible(UIViewController *page, UIWindow *window) {
    if (!page || !window.isKeyWindow || window.windowScene.activationState != UISceneActivationStateForegroundActive ||
        page.presentedViewController || page.isBeingDismissed || page.isMovingFromParentViewController) return NO;
    UIView *view = page.viewIfLoaded;
    UIView *visible = page.navigationController.visibleViewController.viewIfLoaded;
    if (page.navigationController && (!visible || ![view isDescendantOfView:visible])) return NO;
    for (UIView *parent = view; parent; parent = parent.superview) {
        if (parent.hidden || parent.alpha < 0.01) return NO;
    }
    return CGRectIntersectsRect(window.bounds, [view convertRect:view.bounds toView:window]);
}

@implementation LTStorySeen
- (void)dealloc { [_timer invalidate]; }

- (void)historyReset:(NSNotification *)note {
    if (![self.account isEqual:note.object]) return;
    self.hidden = YES;
    self.text = nil;
    self.expiration = 0;
    // Dismissing a full-screen menu can reattach the same story to its window.
    self.cleared = YES;
}

- (void)tick {
    UIViewController *page = self.page;
    if (!self.enabled || !storyVisible(page, self.window)) {
        if (!self.hidden) self.hidden = YES;
        return;
    }
    NSString *account = LTObject(LTObject(NSClassFromString(@"AWEUser"), @"currentUser"), @"userID");
    NSString *item = LTStoryIdentifier(account) ? LTDisplayedStoryIdentifier(page) : nil;
    LTStoryVisit visit = LTStoryVisitForItem(account, item, self.account, self.item, self.reattached, self.cleared);
    if (visit == LTStoryVisitHidden) {
        if (!self.hidden) self.hidden = YES;
        return;
    }
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    if (visit == LTStoryVisitNew) {
        BOOL accountChanged = ![account isEqual:self.account];
        self.reattached = NO;
        self.cleared = NO;
        self.account = account;
        self.item = item;
        NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
        BOOL replay = LTRememberStory(prefs, account, item, now);
        self.expiration = replay ? now + LTStoryRemainingForItem(prefs, account, item, now) : 0;
        self.text = replay ? LTTitle(@"Уже смотрели", @"Seen before") : nil;
        // Replaying an item keeps the original timestamp. Its ring already has an expiration timer.
        if (!replay || accountChanged)
            [NSNotificationCenter.defaultCenter postNotificationName:@"LTStorySeenChanged" object:nil];
    }
    BOOL hidden = !self.text.length || now >= self.expiration || now < self.expiration - 86400;
    if (self.hidden != hidden) self.hidden = hidden;
}

- (void)updateTimer:(NSNotification *)note {
    if ([note.name isEqual:@"LTOptionChanged"] && ![note.object isEqual:@"story.localSeen"]) return;
    self.enabled = LTEnabled(@"story.localSeen");
    [self.timer invalidate];
    self.timer = nil;
    self.hidden = YES;
    if (!self.enabled || !self.window || [note.name isEqual:UIApplicationWillResignActiveNotification] ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    [self tick];
    __weak LTStorySeen *weak = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:0.45 repeats:YES block:^(NSTimer *timer) {
        [weak tick];
    }];
    self.timer.tolerance = 0.1;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    self.reattached = self.window != nil;
    [self updateTimer:nil];
}
@end

void LTUpdateStorySeen(UIViewController *page) {
    static char seenKey;
    UIView *view = page.viewIfLoaded;
    if (!view) return;
    LTStorySeen *seen = objc_getAssociatedObject(view, &seenKey);
    if (!LTEnabled(@"story.localSeen")) {
        if (!seen) return;
        [seen removeFromSuperview];
        objc_setAssociatedObject(view, &seenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!seen) {
        seen = [LTStorySeen new];
        [NSNotificationCenter.defaultCenter addObserver:seen selector:@selector(historyReset:)
            name:@"LTStoryHistoryReset" object:nil];
        for (NSString *name in @[@"LTOptionChanged", UIApplicationWillResignActiveNotification,
                                 UIApplicationDidBecomeActiveNotification]) {
            [NSNotificationCenter.defaultCenter addObserver:seen selector:@selector(updateTimer:) name:name object:nil];
        }
        seen.hidden = YES;
        seen.page = page;
        seen.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        seen.textAlignment = NSTextAlignmentCenter;
        seen.textColor = UIColor.whiteColor;
        seen.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.5];
        seen.layer.cornerRadius = 12;
        seen.clipsToBounds = YES;
        objc_setAssociatedObject(view, &seenKey, seen, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [view addSubview:seen];
    }
    CGRect safe = view.safeAreaLayoutGuide.layoutFrame;
    CGRect frame = CGRectMake(CGRectGetMinX(safe) + 12, CGRectGetMinY(safe) + 64, 112, 24);
    if (!CGRectEqualToRect(seen.frame, frame)) seen.frame = frame;
}
