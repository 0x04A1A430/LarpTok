#import "../Runtime.h"
#import "Areas.h"

static NSHashTable<UIVisualEffectView *> *pollViews;
static char originalKey, appliedKey;

static void updatePoll(UIVisualEffectView *view) {
    UIVisualEffect *applied = objc_getAssociatedObject(view, &appliedKey);
    BOOL enabled = LTUsePollGlass(NSUserDefaults.standardUserDefaults) && !UIAccessibilityIsReduceTransparencyEnabled();
    if (applied) {
        BOOL unchanged = view.effect == applied;
        if (unchanged && enabled) return;
        if (unchanged) view.effect = objc_getAssociatedObject(view, &originalKey);
        objc_setAssociatedObject(view, &appliedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(view, &originalKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!enabled || ![view.effect isKindOfClass:UIBlurEffect.class]) return;
    Class glass = NSClassFromString(@"UIGlassEffect");
    SEL factory = NSSelectorFromString(@"effectWithStyle:");
    Method create = LTMethod(object_getClass(glass), factory, "@24@0:8q16") ?:
                    LTMethod(object_getClass(glass), factory, "@24@0:8Q16");
    if (!create) return;
    id effect = ((id (*)(id, SEL, NSInteger))method_getImplementation(create))(glass, factory, 0);
    if (![effect isKindOfClass:UIVisualEffect.class]) return;
    UIVisualEffect *original = view.effect;
    view.effect = effect;
    objc_setAssociatedObject(view, &originalKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // UIKit may copy the supplied effect. Only undo our own change.
    objc_setAssociatedObject(view, &appliedKey, view.effect, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void installPolls(void) {
    if (!NSClassFromString(@"UIGlassEffect")) return;
    pollViews = NSHashTable.weakObjectsHashTable;
    for (NSString *name in @[@"GBLPollEntranceView", @"GBLGiftPollEntranceView"]) {
        NSArray *keys = [name isEqual:@"GBLPollEntranceView"] ? @[@"leftGlassView", @"rightGlassView"] : @[@"rightGlassView"];
        LTAfter(name, @"_setupLayout", ^(id owner) {
            if (!NSThread.isMainThread) return;
            for (NSString *key in keys) {
                UIVisualEffectView *view = LTObject(owner, key);
                if (![view isKindOfClass:UIVisualEffectView.class]) continue;
                [pollViews addObject:view];
                updatePoll(view);
            }
        });
    }
    for (NSString *name in @[@"LarpTokGlassChanged", @"LTOptionChanged", UIAccessibilityReduceTransparencyStatusDidChangeNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) {
                if ([name isEqual:@"LTOptionChanged"] && ![note.object isEqual:@"glass.area.extras"]) return;
                for (UIVisualEffectView *view in pollViews.allObjects) updatePoll(view);
            }];
    }
}
static void installAreas(Class cls, NSDictionary<NSString *, NSArray<NSString *> *> *areas) {
    for (NSString *area in areas) {
        [NSUserDefaults.standardUserDefaults registerDefaults:@{[@"larptok." stringByAppendingString:area]: @YES}];
        for (NSString *getter in areas[area]) {
            if (LTGlassAreaFlag(cls, getter, area, NSUserDefaults.standardUserDefaults))
                LTRecord([area stringByAppendingString:@".available"], 1);
        }
    }
}

void LTInstallGlassAreas(void) {
    // Keep platform eligibility and the independent tab bar layout untouched.
    if (![NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){26, 0, 0}]) return;
    installPolls();
    installAreas(NSClassFromString(@"_TtC12TUXSwiftBase14TUXExperiments"), @{
        @"glass.area.controls": @[@"isLiquidGlassButtonEnabled", @"isLiquidGlassMenuEnabled"],
        @"glass.area.surfaces": @[@"isLiquidGlassModalEnabled", @"isLiquidGlassPopoverEnabled", @"isLiquidGlassSheetEnabled",
                       @"isLiquidGlassDialogEnabled", @"isLiquidGlassIntroPanelEnabled"],
        @"glass.area.notifications": @[@"isLiquidGlassToastEnabled", @"isLiquidGlassCenterToastEnabled",
                            @"isLiquidGlassBottomToastEnabled", @"isLiquidGlassFloatingNoticeEnabled",
                            @"isLiquidGlassInAppPushEnabled"]
    });
    NSDictionary *flags = @{
        @"glass.area.feed": @[@"ugFeedCardLiquidGlassEnable", @"enableBigCardLiquidGlass",
                   @"enableLiquidGlassForSmallerThan450DevicesServer"],
        @"glass.area.controls": @[@"feedStandardButtonEnableLiquidGlass"],
        @"glass.area.notifications": @[@"innerPushLiquidGlassEnableFlag", @"innerPushLiquidGlassInteractiveEnableFlag"],
        @"glass.area.stories": @[@"studioMusicDetailBottomButtonLiquidGlass", @"studioTextEditorAdaptLiquidGlass",
                      @"enableStoryLiquidGlassVideoBottomPlaceholder", @"enableStoryLiquidGlassImageBottomBlur",
                      @"storyGuideCardLikeLiquidGlass"],
        @"glass.area.extras": @[@"ecPdpStoreV2EnableLiquidGlass", @"ecMixMallLiquidGlassEnabled"]
    };
    installAreas(object_getClass(NSClassFromString(@"TTKABTest")), flags);
    installAreas(NSClassFromString(@"ABTestCodeGen"), flags);
    installAreas(NSClassFromString(@"TTKStoryConfigImpl"), @{
        @"glass.area.stories": @[@"enableLiquidGlassVideoBottomPlaceholder", @"enableLiquidGlassImageBottomBlur"]
    });
    installAreas(object_getClass(NSClassFromString(@"_TtC18TikTokLiveBusiness27TTKLivePreviewCardUIUtility")),
                 @{@"glass.area.extras": @[@"isLiquidGlassStyleEnabled"]});
}
