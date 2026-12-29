#import "../Runtime.h"

extern void LTInstallBackground(void);

static __weak UIViewController *profile;
static char gestureKey;

static id profileUser(UIViewController *controller) {
    return LTObject(controller, @"user") ?: LTObject(LTObject(controller, @"headerAdaptor"), @"user");
}

static void trackProfile(NSString *name) {
    Class cls = NSClassFromString(name);
    SEL sel = @selector(viewDidAppear:);
    Method method = LTMethod(cls, sel, "v20@0:8B16");
    LTRecord(name, method ? 0 : -1);
    if (!method) return;
    IMP prior = method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^(UIViewController *controller, BOOL animated) {
        ((void(*)(id, SEL, BOOL))prior)(controller, sel, animated);
        profile = controller;
        LTRecord(name, 1);
    });
    class_replaceMethod(cls, sel, hook, method_getTypeEncoding(method));
}

static NSString *stringField(id object, NSString *field) {
    id value = LTObject(object, field);
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

static void profileInfo(void) {
    UIViewController *page = profile;
    UIWindow *window = page.viewIfLoaded.window;
    UIViewController *top = LTTopController(window);
    if (!top || [top isKindOfClass:UIAlertController.class]) return;
    id user = window && !page.view.hidden ? profileUser(page) : nil;
    NSMutableArray *details = [NSMutableArray array];
    NSString *handle = stringField(user, @"uniqueIDForShow") ?: stringField(user, @"mentionUniqueID");
    if (handle) [details addObject:[handle hasPrefix:@"@"] ? handle : [@"@" stringByAppendingString:handle]];
    for (NSArray *pair in @[@[@"awemeCount", LTTitle(@"Посты", @"Posts")],
                             @[@"followerCount", LTTitle(@"Подписчики", @"Followers")],
                             @[@"followingCount", LTTitle(@"Подписки", @"Following")],
                             @[@"favoritedCount", LTTitle(@"Лайки", @"Likes")]]) {
        NSNumber *count = LTObject(user, pair[0]);
        if ([count isKindOfClass:NSNumber.class]) {
            [details addObject:[NSString stringWithFormat:@"%@ · %@", pair[1], count]];
        }
    }
    NSString *bio = stringField(user, @"signature");
    if (bio) [details addObject:bio];
    NSString *title = stringField(user, @"nickname") ?: LTTitle(@"Профиль", @"Profile");
    NSString *summary = details.count ? [details componentsJoinedByString:@"\n"]
        : LTTitle(@"Сначала откройте страницу профиля.", @"Open a profile first.");
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:title message:summary
        preferredStyle:UIAlertControllerStyleAlert];
    if (details.count) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Скопировать сведения", @"Copy details")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                UIPasteboard.generalPasteboard.string = [NSString stringWithFormat:@"%@\n%@", title, summary];
            }]];
    }
    NSString *url = stringField(LTObject(user, @"shareInfo"), @"shareURL");
    if ([url hasPrefix:@"https://"]) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Скопировать ссылку", @"Copy link")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { UIPasteboard.generalPasteboard.string = url; }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Закрыть", @"Close") style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:sheet animated:YES completion:nil];
}

@interface LTBioGesture : UILongPressGestureRecognizer
@end

@implementation LTBioGesture
- (void)optionChanged:(NSNotification *)note {
    if ([note.object isEqual:@"profile.copy"]) self.enabled = LTEnabled(@"profile.copy");
}
- (void)copyBio {
    if (self.state != UIGestureRecognizerStateBegan || !LTEnabled(@"profile.copy")) return;
    UIViewController *page = profile;
    if (!page.viewIfLoaded.window || ![self.view isDescendantOfView:page.view]) return;
    NSString *bio = stringField(profileUser(page), @"signature");
    if (!bio) return;
    UIPasteboard.generalPasteboard.string = bio;
    LTRecord(@"profile.copy", 1);
    [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess];
}
@end

static void installAvatar(void) {
    Class cls = NSClassFromString(@"TTKProfileAvatarNormalComponent");
    SEL sel = NSSelectorFromString(@"p_handleLongPress:");
    Method m = LTMethod(cls, sel, "v24@0:8@16");
    LTRecord(@"profile.save", m ? 0 : -1);
    if (!m) return;
    IMP original = method_getImplementation(m);
    IMP hook = imp_implementationWithBlock(^(id owner, id gesture) {
        UIImageView *icon = LTObject(LTObject(owner, @"avatar"), @"avatarImageView");
        if (!LTEnabled(@"profile.save") || ![gesture isKindOfClass:UILongPressGestureRecognizer.class] ||
            ![icon isKindOfClass:UIImageView.class] || !icon.window || !icon.image) {
            ((void(*)(id, SEL, id))original)(owner, sel, gesture);
            return;
        }
        if ([(UILongPressGestureRecognizer *)gesture state] != UIGestureRecognizerStateBegan) return;
        UIViewController *top = LTTopController(icon.window);
        UIActivityViewController *share = [[UIActivityViewController alloc]
            initWithActivityItems:@[icon.image] applicationActivities:nil];
        share.popoverPresentationController.sourceView = icon;
        share.popoverPresentationController.sourceRect = icon.bounds;
        [top presentViewController:share animated:YES completion:nil];
        LTRecord(@"profile.save", 1);
    });
    class_replaceMethod(cls, sel, hook, method_getTypeEncoding(m));
}

void LTInstallProfile(void) {
    trackProfile(@"TTKProfileOtherViewController");
    trackProfile(@"TTKProfileHomeViewController");
    installAvatar();
    LTInstallBackground();
    LTAfter(@"TTKProfileBIOSignatureView", @"didMoveToWindow", ^(id owner) {
        UIView *view = owner;
        if (!view.window || objc_getAssociatedObject(view, &gestureKey)) return;
        LTBioGesture *gesture = [[LTBioGesture alloc] initWithTarget:nil action:nil];
        [gesture addTarget:gesture action:@selector(copyBio)];
        gesture.cancelsTouchesInView = NO;
        gesture.enabled = LTEnabled(@"profile.copy");
        [view addGestureRecognizer:gesture];
        objc_setAssociatedObject(view, &gestureKey, gesture, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [NSNotificationCenter.defaultCenter addObserver:gesture selector:@selector(optionChanged:)
            name:@"LTOptionChanged" object:nil];
    });
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTProfileInfo" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { profileInfo(); }];
}
