#import "../Runtime.h"
#import "Warnings.h"

static char originalAlpha;
static NSHashTable<UIView *> *notices;

static void restoreNotice(UIView *view) {
    NSNumber *prior = objc_getAssociatedObject(view, &originalAlpha);
    if (!prior) return;
    if (view.alpha == 0) view.alpha = prior.doubleValue;
    objc_setAssociatedObject(view, &originalAlpha, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL interactiveNotice(UIView *view) {
    if ([view isKindOfClass:UIControl.class] || (view.accessibilityTraits & (UIAccessibilityTraitButton | UIAccessibilityTraitLink)))
        return YES;
    for (UIGestureRecognizer *gesture in view.gestureRecognizers) if (gesture.enabled) return YES;
    for (UIView *child in view.subviews) if (!child.hidden && interactiveNotice(child)) return YES;
    return NO;
}

// Only the passive text and icon container. Don't touch interstitials, consent or playback.
static void refreshNotice(UIView *view) {
    if (!view || !NSThread.isMainThread) return;
    UILabel *label = LTObject(view, @"warningLabel");
    BOOL all = LTEnabled(@"hide.feedWarnings");
    BOOL sensitive = LTEnabled(@"hide.sensitiveNotice"), stunt = LTEnabled(@"hide.stuntNotice");
    if (!(all || sensitive || stunt) || ![label isKindOfClass:UILabel.class] ||
        ![label isDescendantOfView:view] || interactiveNotice(view) ||
        !LTHidePassiveNotice(label.text.length ? label.text : label.attributedText.string,
            label.accessibilityIdentifier.length ? label.accessibilityIdentifier : view.accessibilityIdentifier,
            all, sensitive, stunt)) {
        restoreNotice(view);
        return;
    }
    if (objc_getAssociatedObject(view, &originalAlpha) && view.alpha == 0) return;
    objc_setAssociatedObject(view, &originalAlpha, @(view.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    view.alpha = 0;
    LTRecord(all ? @"hide.feedWarnings" : sensitive && !stunt ? @"hide.sensitiveNotice" :
        stunt && !sensitive ? @"hide.stuntNotice" : @"hide.noticeFiltered", 1);
}

void LTInstallFeedNotices(void) {
    notices = NSHashTable.weakObjectsHashTable;
    Class legacy = NSClassFromString(@"AWEPlayInteractionWarningElementView");
    SEL update = NSSelectorFromString(@"updateContent:");
    Method content = LTMethod(legacy, update, "v24@0:8@16");
    if (content && [legacy isSubclassOfClass:UIView.class]) {
        IMP prior = method_getImplementation(content);
        class_replaceMethod(legacy, update, imp_implementationWithBlock(^(UIView *view, id value) {
            restoreNotice(view);
            ((void (*)(id, SEL, id))prior)(view, update, value);
            [notices addObject:view];
            refreshNotice(view);
        }), method_getTypeEncoding(content));
    }
    NSString *name = @"TTKPlayInteractionWarningElementView";
    Class current = NSClassFromString(name);
    SEL refresh = NSSelectorFromString(@"updateWarningElementView");
    Method method = LTMethod(current, refresh, "v16@0:8");
    if (method && [current isSubclassOfClass:UIView.class]) {
        IMP prior = method_getImplementation(method);
        class_replaceMethod(current, refresh, imp_implementationWithBlock(^(UIView *view) {
            restoreNotice(view);
            ((void (*)(id, SEL))prior)(view, refresh);
            [notices addObject:view];
            refreshNotice(view);
        }), method_getTypeEncoding(method));
    }
    // Both renderers can attach a cached label after the initial model update.
    for (NSString *type in @[@"AWEPlayInteractionWarningElementView", name]) {
        if (![NSClassFromString(type) isSubclassOfClass:UIView.class]) continue;
        LTAfter(type, @"didMoveToWindow", ^(UIView *view) {
            if (view.window) {
                [notices addObject:view];
                refreshNotice(view);
            } else {
                restoreNotice(view);
                [notices removeObject:view];
            }
        });
        LTAfter(type, @"layoutSubviews", ^(UIView *view) {
            if (view.window) refreshNotice(view);
        });
    }
    LTAfter(@"TTKPlayInteractionWarningElement", @"fadeWhenShowingWarning", ^(id owner) {
        UIView *view = LTObject(owner, @"warningView");
        if ([view isKindOfClass:current]) refreshNotice(view);
    });
    LTRecord(@"hide.feedWarnings", content || method ? 0 : -1);
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            if (![@[@"hide.feedWarnings", @"hide.sensitiveNotice", @"hide.stuntNotice"] containsObject:note.object]) return;
            for (UIView *view in notices.allObjects) refreshNotice(view);
        }];
}
