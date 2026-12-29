#import "../Runtime.h"
#import "Preview.h"

static NSMapTable<UILabel *, NSString *> *fields;
static char originalKey, appliedKey, badgeKey;
static __weak UIViewController *home;
static BOOL queued;

static void restoreCount(UILabel *label) {
    NSString *applied = objc_getAssociatedObject(label, &appliedKey);
    if (!applied) return;
    if ([label.text isEqual:applied]) label.attributedText = objc_getAssociatedObject(label, &originalKey);
    objc_setAssociatedObject(label, &originalKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, &appliedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void showCount(UILabel *label, NSNumber *number) {
    NSString *value = number ? LTPreviewCountString(number) : nil;
    if (value && [label.text isEqual:value]) return;
    restoreCount(label);
    if (!value || !label.text.length) return;
    NSAttributedString *original = label.attributedText ?: [[NSAttributedString alloc] initWithString:label.text];
    objc_setAssociatedObject(label, &originalKey, original, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(label, &appliedKey, value, OBJC_ASSOCIATION_COPY_NONATOMIC);
    label.text = value;
}

static void showBadge(UILabel *label, BOOL enabled) {
    UIImageView *badge = objc_getAssociatedObject(label, &badgeKey);
    if (!enabled || !label.text.length) {
        badge.hidden = YES;
        return;
    }
    if (!badge) {
        badge = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.seal.fill"]];
        badge.tintColor = [UIColor colorWithRed:0.1 green:0.71 blue:0.93 alpha:1];
        badge.isAccessibilityElement = YES;
        badge.accessibilityLabel = LTTitle(@"Значок предпросмотра", @"Preview badge");
        objc_setAssociatedObject(label, &badgeKey, badge, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [label addSubview:badge];
    }
    CGFloat side = MIN(17, label.bounds.size.height);
    CGRect text = [label textRectForBounds:label.bounds limitedToNumberOfLines:label.numberOfLines];
    badge.frame = CGRectMake(CGRectGetMaxX(text) + 3, CGRectGetMidY(text) - side / 2, side, side);
    badge.hidden = NO;
}

void LTRefreshProfileHeader(UIViewController *page) {
    home = [page isKindOfClass:NSClassFromString(@"TTKProfileHomeViewController")] ? page : nil;
    id user = LTObject(home, @"user") ?: LTObject(LTObject(home, @"headerAdaptor"), @"user");
    NSString *key = LTPreviewKey(LTObject(user, @"userID"));
    NSDictionary *draft = key ? [NSUserDefaults.standardUserDefaults dictionaryForKey:key] : nil;
    BOOL enabled = LTPreviewOn(draft, @"enabled") && LTPreviewOn(draft, @"onProfile");
    for (UILabel *label in fields.keyEnumerator.allObjects) {
        NSString *field = [fields objectForKey:label];
        BOOL local = enabled && home.viewIfLoaded && [label isDescendantOfView:home.viewIfLoaded];
        if ([field isEqual:@"badge"]) showBadge(label, local && LTPreviewOn(draft, field));
        else showCount(label, local ? LTPreviewValue(draft, field, nil) : nil);
    }
}

void LTInstallProfileHeader(void) {
    fields = [NSMapTable weakToStrongObjectsMapTable];
    NSDictionary *components = @{
        @"TTKProfileExternalUserRelationInfoFollowerComponent": @"followerCount",
        @"TTKProfileExternalUserRelationInfoFollowingComponent": @"followingCount",
        @"TTKProfileExternalUserRelationInfoLikeComponent": @"favoritedCount",
        @"TTKProfileExternalInfoUserNameComponent": @"badge"
    };
    for (NSString *name in components) {
        NSString *field = components[name];
        NSString *getter = [field isEqual:@"badge"] ? @"userNameLabel" : @"countLabel";
        void (^capture)(id) = ^(id component) {
            if (!NSThread.isMainThread) return;
            UILabel *label = LTObject(component, getter);
            if (![label isKindOfClass:UILabel.class]) return;
            [fields setObject:field forKey:label];
            if (queued) return;
            queued = YES;
            dispatch_async(dispatch_get_main_queue(), ^{
                queued = NO;
                LTRefreshProfileHeader(home);
            });
        };
        LTAfter(name, @"updateUI", capture);
        if ([field isEqual:@"followerCount"]) LTAfter(name, @"refreshUI", capture);
    }
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTProfileDraftChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { LTRefreshProfileHeader(home); }];
}
