#import "../Runtime.h"
#import "StoryModel.h"
#import "Seen.h"

@interface LTStorySeen : UILabel
@property(nonatomic, weak) UIViewController *page;
@property(nonatomic, strong) NSTimer *timer;
@property(nonatomic, copy) NSString *account, *item;
@property(nonatomic) NSTimeInterval expiration;
@property(nonatomic) BOOL enabled;
@end

@implementation LTStorySeen
- (void)dealloc { [_timer invalidate]; }

- (void)historyReset:(NSNotification *)note {
    self.hidden = YES;
    self.text = nil;
    self.expiration = 0;
    // Keep the current item until the user actually opens another story.
}

- (void)tick {
    UIView *view = self.superview;
    UIWindow *window = view.window;
    UIViewController *page = self.page;
    if (!window.isKeyWindow || window.windowScene.activationState != UISceneActivationStateForegroundActive ||
        !page || page.presentedViewController || view.hidden || view.alpha < 0.01 ||
        (page.navigationController && page.navigationController.visibleViewController != page) ||
        !CGRectIntersectsRect(window.bounds, [view convertRect:view.bounds toView:window]) || !self.enabled) {
        if (!self.hidden) self.hidden = YES;
        return;
    }
    NSString *account = LTObject(LTObject(NSClassFromString(@"AWEUser"), @"currentUser"), @"userID");
    NSString *item = LTStoryIdentifier(account) ? LTDisplayedStoryIdentifier(page) : nil;
    if (!LTStoryIdentifier(item) ||
        (self.account && ![self.account isEqual:account] && [self.item isEqual:item])) {
        if (!self.hidden) self.hidden = YES;
        return;
    }
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    BOOL accountChanged = ![account isEqual:self.account];
    if (accountChanged || ![item isEqual:self.item]) {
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
    __weak LTStorySeen *weak = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:0.45 repeats:YES block:^(NSTimer *timer) {
        [weak tick];
    }];
    self.timer.tolerance = 0.1;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    self.item = nil;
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
