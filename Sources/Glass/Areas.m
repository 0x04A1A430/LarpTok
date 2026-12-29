#import "../Runtime.h"
#import "Areas.h"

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
