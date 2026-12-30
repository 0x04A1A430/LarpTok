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
}
