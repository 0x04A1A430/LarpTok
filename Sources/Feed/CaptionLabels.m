#import "../Runtime.h"
#import "../Runtime/Visibility.h"

// Suppress only feed tag owners. Models still carry the original disclosure
// and AI flags for feed filters, detail screens and sharing.
static void hideLabels(id owner, NSArray<NSString *> *getters) {
    if (!NSThread.isMainThread) return;
    for (NSString *getter in getters) {
        UIView *label = LTObject(owner, getter);
        if ([label isKindOfClass:UIView.class] && !label.hidden) label.hidden = YES;
    }
}

static void bindLabels(NSString *name, NSArray<NSString *> *getters, NSArray<NSString *> *events) {
    Class cls = NSClassFromString(name);
    if (!cls) return;
    LTDisableLabelMount(cls);
    void (^hide)(id) = ^(id owner) { hideLabels(owner, getters); };
    for (NSString *event in @[@"componentMount", @"mountStateDidUpdate", @"containerWillDisplay"])
        LTAfter(name, event, hide);
    for (NSString *event in events) LTAfter(name, event, hide);

    SEL sel = NSSelectorFromString(@"updateWithModel:");
    Method m = LTMethod(cls, sel, "v24@0:8@16");
    if (!m) return;
    void (*original)(id, SEL, id) = (void *)method_getImplementation(m);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(id owner, id model) {
        original(owner, sel, model);
        hide(owner);
    }), method_getTypeEncoding(m));
}


@interface LTBadgeState : NSObject
@property(nonatomic, strong) NSHashTable<UIView *> *views;
@property(nonatomic, strong) NSMapTable<UIView *, NSNumber *> *saved;
@end
@implementation LTBadgeState
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _views = [NSHashTable weakObjectsHashTable];
    _saved = [NSMapTable weakToStrongObjectsMapTable];
    return self;
}
- (void)remember:(UIView *)view {
    if (!view || [self.views containsObject:view]) return;
    [self.views addObject:view];
    [self.saved setObject:@(view.hidden) forKey:view];
}
- (void)apply {
    for (UIView *view in self.views.allObjects) {
        if (!view.hidden) view.hidden = YES;
    }
}
- (void)restore {
    for (UIView *view in self.views.allObjects) {
        NSNumber *prior = [self.saved objectForKey:view];
        if (prior && view.hidden) view.hidden = prior.boolValue;
    }
    [self.views removeAllObjects];
    [self.saved removeAllObjects];
}
@end

static char badgeKey;

static BOOL LTStateMediaBadge(NSString *value) {
    if (!value.length || value.length > 120) return NO;
    NSString *text = value.lowercaseString;
    if (![text containsString:@"media"] && ![text containsString:@"сми"] && ![text containsString:@"медиа"]) return NO;
    NSArray *phrases = @[@"state-controlled media", @"state controlled media", @"state-affiliated media",
                         @"state affiliated media", @"government-controlled media", @"government controlled media",
                         @"state-owned media", @"state owned media", @"state-funded media", @"state funded media"];
    for (NSString *phrase in phrases) if ([text containsString:phrase]) return YES;
    NSRange media = [text rangeOfString:@"сми"];
    if (media.location == NSNotFound) media = [text rangeOfString:@"медиа"];
    if (media.location != NSNotFound) {
        for (NSString *word in @[@"государственн", @"под контролем государства", @"госконтрол"]) {
            if ([text rangeOfString:word].location != NSNotFound) return YES;
        }
    }
    return NO;
}

static BOOL LTSafeBadgeContainer(UIView *view, UILabel *badge) {
    if (![view isKindOfClass:UIView.class]) return NO;
    if ([view isKindOfClass:UICollectionViewCell.class] || [view isKindOfClass:UITableViewCell.class] ||
        [view isKindOfClass:UIScrollView.class] || [view isKindOfClass:UIWindow.class] ||
        [view isKindOfClass:UIControl.class] || [view isKindOfClass:UITextView.class]) return NO;
    CGFloat height = view.bounds.size.height;
    if (height <= 0 || height > 72) return NO;
    if (view.subviews.count > 10) return NO;
    NSMutableArray *pending = [NSMutableArray arrayWithObject:view];
    NSUInteger visited = 0;
    while (pending.count && visited++ < 40) {
        UIView *node = pending.firstObject;
        [pending removeObjectAtIndex:0];
        for (UIView *child in node.subviews) {
            if (child == badge) continue;
            if ([child isKindOfClass:UILabel.class]) {
                UILabel *label = (UILabel *)child;
                NSString *text = label.text.length ? label.text : label.attributedText.string;
                text = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                if (text.length && !LTStateMediaBadge(text) &&
                    [text rangeOfCharacterFromSet:NSCharacterSet.alphanumericCharacterSet].location != NSNotFound)
                    return NO;
            } else if ([child isKindOfClass:UITextView.class] || [child isKindOfClass:UIControl.class]) {
                return NO;
            } else {
                [pending addObject:child];
            }
        }
    }
    return YES;
}

static void suppressMediaBadge(UILabel *label) {
    if (!NSThread.isMainThread || ![label isKindOfClass:UILabel.class]) return;
    NSString *text = label.text.length ? label.text : label.attributedText.string;
    BOOL match = LTStateMediaBadge(text);
    LTBadgeState *state = objc_getAssociatedObject(label, &badgeKey);
    if (!match) {
        if (state) { [state restore]; objc_setAssociatedObject(label, &badgeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    if (!state) {
        state = [LTBadgeState new];
        objc_setAssociatedObject(label, &badgeKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!label.hidden) { [state remember:label]; label.hidden = YES; }
    UIView *parent = label.superview;
    for (int depth = 0; depth < 3 && parent; depth++) {
        if (!LTSafeBadgeContainer(parent, label)) break;
        if (!parent.hidden) { [state remember:parent]; parent.hidden = YES; }
        UIView *next = parent.superview;
        if (parent.backgroundColor && ![parent.backgroundColor isEqual:UIColor.clearColor] &&
            CGColorGetAlpha(parent.backgroundColor.CGColor) > 0.01) break;
        if (parent.layer.cornerRadius > 0) break;
        parent = next;
    }
}

void LTInstallCaptionLabels(void) {
    NSArray *tag = @[@"viewIfLoaded", @"tagView"];
    bindLabels(@"TTKPlayInteractionPaidPartnershipLabelElement", tag, @[@"fcpDecisionCompleted"]);
    bindLabels(@"TTKPlayInteractionPaidPartnershipTagElement",
               @[@"viewIfLoaded", @"sponsorLabel", @"sponsorTag", @"featuredTag"], @[@"configTagStyleSponsorElement"]);
    bindLabels(@"AWEPlayInteractionPromotedTagElement", @[@"viewIfLoaded", @"promotedLabel"], @[]);
    bindLabels(@"TTKPlayInteractionAIGCLabelElement", tag, @[@"updateContentView"]);
    bindLabels(@"TTKFeedBottomLabelAIGCElement", tag, @[@"updateContentView"]);
    bindLabels(@"AWEPlayInteractionAIGCLabelElement", @[@"viewIfLoaded", @"aigcTag"], @[]);
    bindLabels(@"TTKPlayInteractionAdTagElement",
               @[@"viewIfLoaded", @"adTagContainerView", @"adTagView", @"aigcTagView", @"byTextLabel",
                 @"followerTagView", @"byRecommendTagsView"], @[@"updateAdTagView", @"updateLayout"]);
    bindLabels(@"AWEPlayInteractionMultiLabelTagElement", @[@"viewIfLoaded", @"tagView", @"multiTagView"],
               @[@"updateTagView", @"updateMultiTagView"]);
    bindLabels(@"AWEPlayInteractionNormalLabelTagElement", @[@"viewIfLoaded", @"tagView", @"tagsView"],
               @[@"updateTagView"]);
    bindLabels(@"TTKFeedStandardBottomTagContainerElement", @[@"viewIfLoaded"], @[@"componentViewDidLoad"]);

    // Some TikTok builds render country media badges with plain UIKit labels
    // and no stable element class. Suppress the label and its small pill wrapper
    // whenever the text matches a state-controlled media disclosure.
    for (Class cls = UILabel.class; cls; cls = class_getSuperclass(cls)) {
        for (NSString *name in @[@"setText:", @"setAttributedText:"]) {
            SEL sel = NSSelectorFromString(name);
            Method method = LTMethod(cls, sel, "v24@0:8@16");
            if (!method) continue;
            IMP prior = method_getImplementation(method);
            class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UILabel *label, id value) {
                ((void (*)(id, SEL, id))prior)(label, sel, value);
                suppressMediaBadge(label);
                NSString *text = [value isKindOfClass:NSString.class] ? value :
                    ([value isKindOfClass:NSAttributedString.class] ? [(NSAttributedString *)value string] : nil);
                if (LTStateMediaBadge(text)) dispatch_async(dispatch_get_main_queue(), ^{ suppressMediaBadge(label); });
            }), method_getTypeEncoding(method));
        }
        break;
    }
    LTAfter(@"UILabel", @"didMoveToWindow", ^(id label) { suppressMediaBadge(label); });
}
