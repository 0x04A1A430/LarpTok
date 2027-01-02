#import "Usage.h"

static LTUsage usage;
static NSInteger day;
static __weak UIViewController *feed;
static NSString *lastPost;
static UIView *cover;
static NSTimer *timer;
static double lastTick, lastSaved;

LTBudget LTLimitValues(BOOL extra) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSInteger posts = [prefs integerForKey:extra ? @"larptok.limit.extraPosts" : @"larptok.limit.posts"];
    NSInteger minutes = [prefs integerForKey:extra ? @"larptok.limit.extraMinutes" : @"larptok.limit.minutes"];
    return (LTBudget){(int)MIN(100000, MAX(0, posts)), MIN(1440, MAX(0, minutes)) * 60.0};
}

void LTFlushUsage(void) {
    if (!day) return;
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSMutableDictionary *days = [[prefs dictionaryForKey:@"larptok.limit.days"] mutableCopy] ?: [NSMutableDictionary dictionary];
    days[@(day).stringValue] = @{@"posts": @(usage.used.posts), @"seconds": @(usage.used.seconds),
        @"postCap": @(usage.extended.posts), @"timeCap": @(usage.extended.seconds), @"open": @(usage.unlocked)};
    for (NSString *key in days.allKeys) {
        if (key.integerValue < day - 6 || key.integerValue > day) [days removeObjectForKey:key];
    }
    [prefs setObject:days forKey:@"larptok.limit.days"];
    lastSaved = NSProcessInfo.processInfo.systemUptime;
}

static void refreshDay(void) {
    NSInteger today = [NSCalendar.currentCalendar ordinalityOfUnit:NSCalendarUnitDay
        inUnit:NSCalendarUnitEra forDate:NSDate.date];
    if (day == today) return;
    LTFlushUsage();
    day = today;
    NSDictionary *d = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"larptok.limit.days"][@(day).stringValue];
    usage = (LTUsage){{[d[@"posts"] intValue], [d[@"seconds"] doubleValue]},
                      {[d[@"postCap"] intValue], [d[@"timeCap"] doubleValue]}, [d[@"open"] boolValue]};
    lastPost = nil;
    lastTick = 0;
    [cover removeFromSuperview];
    cover = nil;
}

void LTResetToday(void) {
    refreshDay();
    usage = (LTUsage){0};
    lastPost = nil;
    lastTick = 0;
    LTFlushUsage();
}

static void dismissLimit(void) {
    [cover removeFromSuperview];
    cover = nil;
    lastTick = 0;
}

static void pauseFeed(void) {
    SEL pause = NSSelectorFromString(@"pause");
    Method method = LTMethod(feed.class, pause, "v16@0:8");
    if (method) ((void(*)(id, SEL))method_getImplementation(method))(feed, pause);
}

static UIButton *actionButton(NSString *title, void (^callback)(void)) {
    return [UIButton buttonWithType:UIButtonTypeSystem primaryAction:
        [UIAction actionWithTitle:title image:nil identifier:nil handler:^(UIAction *action) { callback(); }]];
}

static id inboxTarget(void) {
    SEL action = NSSelectorFromString(@"selectTabWithType:");
    id manager = LTObject(NSClassFromString(@"TTKTabBarManager"), @"sharedInstance");
    return LTMethod(object_getClass(manager), action, "v24@0:8q16") ? manager : nil;
}

static void showLimit(void) {
    if (cover.superview == feed.view) return;
    dismissLimit();
    LTFlushUsage();
    LTRecord(@"limit.reached", 1);
    cover = [[UIView alloc] initWithFrame:feed.view.bounds];
    cover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    cover.backgroundColor = UIColor.systemBackgroundColor;
    [feed.view addSubview:cover];
    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [cover addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:cover.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:cover.safeAreaLayoutGuide.centerYAnchor],
        [stack.widthAnchor constraintEqualToAnchor:cover.widthAnchor multiplier:0.9]
    ]];
    UILabel *label = [UILabel new];
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
    label.text = [NSString stringWithFormat:LTTitle(@"Лимит на сегодня\n%d рол. · %d мин", @"Daily limit reached\n%d videos · %d min"),
                  usage.used.posts, (int)usage.used.seconds / 60];
    [stack addArrangedSubview:label];
    if (inboxTarget()) {
        [stack addArrangedSubview:actionButton(LTTitle(@"Во входящие", @"Go to Inbox"), ^{
            id manager = inboxTarget();
            SEL select = NSSelectorFromString(@"selectTabWithType:");
            Method m = LTMethod(object_getClass(manager), select, "v24@0:8q16");
            if (m) ((void(*)(id, SEL, NSInteger))method_getImplementation(m))(manager, select, 3);
        })];
    }
    if (LTEnabled(@"limit.snooze")) {
        LTBudget extra = LTLimitValues(YES);
        if (extra.posts || extra.seconds) {
            NSString *title = LTTitle(@"Отложить", @"Snooze");
            if (extra.posts) title = [title stringByAppendingFormat:LTTitle(@" · %d рол.", @" · %d videos"), extra.posts];
            if (extra.seconds) title = [title stringByAppendingFormat:LTTitle(@" · %d мин", @" · %d min"), (int)extra.seconds / 60];
            [stack addArrangedSubview:actionButton(title, ^{
                LTGrant(&usage, LTLimitValues(NO), extra);
                LTFlushUsage();
                dismissLimit();
            })];
        }
        [stack addArrangedSubview:actionButton(LTTitle(@"Снять до завтра", @"Unlock for today"), ^{
            usage.unlocked = true;
            LTFlushUsage();
            dismissLimit();
        })];
    }
    [stack addArrangedSubview:actionButton(LTTitle(@"Настройки лимита", @"Limit settings"), ^{ LTShowBudget(feed); })];
}

static void tick(void) {
    refreshDay();
    UIView *view = feed.viewIfLoaded;
    BOOL active = view.window && view.window.windowScene.activationState == UISceneActivationStateForegroundActive
        && LTFlag(feed, @"isCurrentFeedVCEqualsSelf");
    if (!active || !LTEnabled(@"limit.enabled")) {
        if (lastTick) LTFlushUsage();
        lastTick = 0;
        dismissLimit();
        return;
    }
    if (view.window.rootViewController.presentedViewController || feed.presentedViewController) {
        lastTick = 0;
        return;
    }
    NSString *post = LTObject(feed, @"currentAwemeID") ?: LTObject(LTObject(feed, @"currentAweme"), @"itemID");
    if (![post isKindOfClass:NSString.class] || !post.length) { lastTick = 0; return; }
    BOOL next = ![post isEqualToString:lastPost];
    if (!LTCanWatch(usage, LTLimitValues(NO), next)) {
        if (LTFlag(feed, @"isPlaying")) pauseFeed();
        showLimit();
        lastTick = 0;
        return;
    }
    if (cover) dismissLimit();
    if (!LTFlag(feed, @"isPlaying")) { lastTick = 0; return; }
    double now = NSProcessInfo.processInfo.systemUptime;
    LTCredit(&usage, next, lastTick ? now - lastTick : 0);
    lastTick = now;
    lastPost = [post copy];
    if (next || now - lastSaved >= 10) LTFlushUsage();
}

static void configure(void) {
    LTFlushUsage();
    [timer invalidate];
    timer = nil;
    lastTick = 0;
    dismissLimit();
    if (!LTEnabled(@"limit.enabled")) return;
    timer = [NSTimer timerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *t) { tick(); }];
    timer.tolerance = 0.1;
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
}

void LTInstallLimit(void) {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{
        @"larptok.limit.posts": @30, @"larptok.limit.extraMinutes": @5
    }];
    LTAfter(@"AWENewFeedTableViewController", @"viewDidLayoutSubviews", ^(id owner) {
        UIViewController *controller = owner;
        if (controller.viewIfLoaded.window && (!feed.viewIfLoaded.window || LTFlag(owner, @"isCurrentFeedVCEqualsSelf"))) feed = controller;
    });
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:@"LTLimitSettings" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            UIViewController *top = [note.object isKindOfClass:UIViewController.class] ? note.object : nil;
            if (!top) top = LTTopController(nil);
            if (top) LTShowBudget(top);
        }];
    [center addObserverForName:@"LTLimitChanged" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            if (!LTEnabled(@"limit.snooze")) {
                usage.extended = (LTBudget){0};
                usage.unlocked = false;
            }
            configure();
        }];
    [center addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { LTFlushUsage(); lastTick = 0; }];
    configure();
}
