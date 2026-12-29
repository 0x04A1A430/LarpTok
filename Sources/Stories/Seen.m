#import "../Runtime.h"
#import "StoryModel.h"
#import "Seen.h"

@interface LTStorySeen : UILabel
@property(nonatomic, weak) UIViewController *page;
@property(nonatomic, strong) NSTimer *timer;
@property(nonatomic, copy) NSString *account, *item;
@property(nonatomic) NSTimeInterval expiration;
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
    if (!view.window.isKeyWindow || self.page.presentedViewController || view.hidden || view.alpha < 0.01 ||
        (self.page.navigationController && self.page.navigationController.visibleViewController != self.page) ||
        !CGRectIntersectsRect(view.window.bounds, [view convertRect:view.bounds toView:view.window]) ||
        view.window.windowScene.activationState != UISceneActivationStateForegroundActive ||
        !LTEnabled(@"story.localSeen")) {
        self.hidden = YES;
        return;
    }
    NSString *account = LTObject(LTObject(NSClassFromString(@"AWEUser"), @"currentUser"), @"userID");
    NSString *item = LTDisplayedStoryIdentifier(self.page);
    if (!LTStoryIdentifier(account) || !LTStoryIdentifier(item) ||
        (self.account && ![self.account isEqual:account] && [self.item isEqual:item])) {
        self.hidden = YES;
        return;
    }
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    if (![account isEqual:self.account] || ![item isEqual:self.item]) {
        self.account = account;
        self.item = item;
        NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
        BOOL replay = LTRememberStory(prefs, account, item, now);
        self.expiration = now + LTStoryRemainingForItem(prefs, account, item, now);
        self.text = replay ? LTTitle(@"Уже смотрели", @"Seen before") : nil;
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTStorySeenChanged" object:nil];
    }
    self.hidden = !self.text.length || now >= self.expiration || now < self.expiration - 86400;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self.timer invalidate];
    self.timer = nil;
    self.hidden = YES;
    self.item = nil;
    if (!self.window) return;
    __weak LTStorySeen *weak = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:0.45 repeats:YES block:^(NSTimer *timer) {
        [weak tick];
    }];
    self.timer.tolerance = 0.1;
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
    seen.frame = CGRectMake(CGRectGetMinX(safe) + 12, CGRectGetMinY(safe) + 64, 112, 24);
}
