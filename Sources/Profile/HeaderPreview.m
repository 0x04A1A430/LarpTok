#import "../Runtime.h"
#import "Preview.h"

static NSMapTable<UILabel *, NSString *> *fields;
static char originalKey, appliedKey;
static __weak UIViewController *home;
static BOOL queued;

static void restoreLabel(UILabel *label) {
    NSAttributedString *applied = objc_getAssociatedObject(label, &appliedKey);
    if (!applied) return;
    // A reused label may already contain the new account's text.
    if ([label.attributedText isEqualToAttributedString:applied])
        label.attributedText = objc_getAssociatedObject(label, &originalKey);
    objc_setAssociatedObject(label, &originalKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, &appliedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void showPreview(UILabel *label, NSNumber *number, BOOL badge) {
    NSAttributedString *applied = objc_getAssociatedObject(label, &appliedKey);
    NSString *value = number ? LTPreviewCountString(number) : nil;
    if (applied && [label.attributedText isEqualToAttributedString:applied] &&
        (badge || [value isEqual:label.text])) return;
    restoreLabel(label);
    if ((!badge && !number) || !label.text.length) return;
    NSAttributedString *original = label.attributedText ?: [[NSAttributedString alloc] initWithString:label.text];
    if (!original.length) return;
    NSMutableAttributedString *replacement = original.mutableCopy;
    if (badge) {
        // Keep the preview inside the label's layout. Never replace a native verification icon.
        if ([original.string containsString:@"\uFFFC"]) return;
        NSTextAttachment *icon = [NSTextAttachment new];
        UIColor *tint = [UIColor colorWithRed:0.1 green:0.71 blue:0.93 alpha:1];
        icon.image = [[UIImage systemImageNamed:@"checkmark.seal.fill"] imageWithTintColor:tint
            renderingMode:UIImageRenderingModeAlwaysOriginal];
        CGFloat side = MIN(18, label.font.pointSize);
        icon.bounds = CGRectMake(0, (label.font.capHeight - side) / 2, side, side);
        [replacement appendAttributedString:[[NSAttributedString alloc] initWithString:@"\u2009"]];
        [replacement appendAttributedString:[NSAttributedString attributedStringWithAttachment:icon]];
    } else {
        if ([original.string isEqual:value]) return;
        [replacement replaceCharactersInRange:NSMakeRange(0, original.length) withString:value];
    }
    objc_setAssociatedObject(label, &originalKey, original, OBJC_ASSOCIATION_COPY_NONATOMIC);
    label.attributedText = replacement;
    objc_setAssociatedObject(label, &appliedKey, label.attributedText, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

void LTRefreshProfileHeader(UIViewController *page) {
    home = ([page isKindOfClass:NSClassFromString(@"TTKProfileHomeViewController")] ||
            LTFlag(page, @"isCurrentUser")) ? page : nil;
    id user = LTObject(home, @"user") ?: LTObject(LTObject(home, @"headerAdaptor"), @"user");
    NSString *key = LTCurrentPreviewKey(user);
    NSDictionary *draft = key ? [NSUserDefaults.standardUserDefaults dictionaryForKey:key] : nil;
    BOOL enabled = LTPreviewOn(draft, @"enabled") && LTPreviewOn(draft, @"onProfile");
    for (UILabel *label in fields.keyEnumerator.allObjects) {
        NSString *field = [fields objectForKey:label];
        BOOL local = enabled && home.viewIfLoaded && [label isDescendantOfView:home.viewIfLoaded];
        if (!local) restoreLabel(label);
        else if ([field isEqual:@"badge"]) showPreview(label, nil, LTPreviewOn(draft, field));
        else showPreview(label, LTPreviewValue(draft, field, nil), NO);
    }
}

void LTInstallProfileHeader(void) {
    fields = [NSMapTable weakToStrongObjectsMapTable];
    NSDictionary *components = @{
        @"TTKProfileExternalUserRelationInfoFollowerComponent": @"followerCount",
        @"TTKProfileExternalUserRelationInfoFollowingComponent": @"followingCount",
        @"TTKProfileExternalUserRelationInfoLikeComponent": @"favoritedCount",
        @"TTKProfileUserRelationInfoItemComponent": @"relation",
        @"TTKProfileExternalInfoUserNameComponent": @"badge"
    };
    for (NSString *name in components) {
        NSString *field = components[name];
        NSString *getter = [field isEqual:@"badge"] ? @"userNameLabel" : @"countLabel";
        void (^capture)(id) = ^(id component) {
            if (!NSThread.isMainThread) return;
            id container = LTObject(component, getter);
            UILabel *label = [container isKindOfClass:UILabel.class] ? container : LTObject(container, @"nameLabel");
            if (![label isKindOfClass:UILabel.class]) return;
            NSString *resolved = field;
            if ([field isEqual:@"relation"]) {
                UILabel *title = LTObject(component, @"titleLabel");
                resolved = [title isKindOfClass:UILabel.class] ? LTPreviewFieldForTitle(title.text) : nil;
            }
            if (!resolved || ([field isEqual:@"badge"] && LTFlag(component, @"shouldAddVerifyIcon"))) {
                restoreLabel(label);
                [fields removeObjectForKey:label];
                return;
            }
            [fields setObject:resolved forKey:label];
            if (queued) return;
            queued = YES;
            dispatch_async(dispatch_get_main_queue(), ^{
                queued = NO;
                LTRefreshProfileHeader(home);
            });
        };
        LTAfter(name, @"updateUI", capture);
        LTAfter(name, @"updatePreloadUser", capture);
        if ([field isEqual:@"followerCount"]) LTAfter(name, @"refreshUI", capture);
    }
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTProfileDraftChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { LTRefreshProfileHeader(home); }];
}
