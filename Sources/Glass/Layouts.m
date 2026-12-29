#import "../Runtime.h"
#import "Duo.h"

static void flag(Class cls, NSString *getter, NSString *key) {
    SEL sel = NSSelectorFromString(getter);
    Method method = LTMethod(cls, sel, "B16@0:8");
    LTRecord(getter, method ? 0 : -1);
    if (!method) return;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^BOOL(id owner) {
        NSNumber *choice = LTDuoChoice(key);
        if ([key isEqual:@"tabs.duoGlass"] && choice) return choice.boolValue;
        return choice.boolValue || ((BOOL(*)(id,SEL))prior)(owner, sel);
    }), method_getTypeEncoding(method));
}

void LTInstallLayouts(void) {
    Class glass = object_getClass(NSClassFromString(@"TTKTabBarLiquidGlassConfig"));
    flag(glass, @"pillFirstDeferredTabSwitchEnabled", @"tabs.defer");
    flag(glass, @"scrollScaleEnabled", @"tabs.scale");
    flag(glass, @"liquidGlassABEnabled", @"tabs.duoGlass");
    flag(glass, @"foldScreenLiquidGlassEnabled", @"tabs.duoGlass");
    flag(glass, @"nonFullScreenLiquidGlassEnabled", @"tabs.duoGlass");
    LTRecord(@"tabs.adaptive", LTInstallAdaptiveFold(NSClassFromString(@"TTKFeedAdaptiveLayoutGate")) ? 0 : -1);
    Class screen = object_getClass(NSClassFromString(@"AWEFeedInteractionElementScreenAdaptor"));
    SEL crop = NSSelectorFromString(@"p_shouldUseDuoFoldVideoLayoutForViewportWidth:");
    Method method = LTMethod(screen, crop, "B24@0:8d16");
    if (method) {
        IMP prior = method_getImplementation(method);
        class_replaceMethod(screen, crop, imp_implementationWithBlock(^BOOL(id owner, double width) {
            NSNumber *choice = LTDuoChoice(@"tabs.crop");
            return choice ? choice.boolValue : ((BOOL(*)(id,SEL,double))prior)(owner, crop, width);
        }), method_getTypeEncoding(method));
    }
    Class service = NSClassFromString(@"AWEFeedModuleService");
    SEL scheme = NSSelectorFromString(@"isDuoSchemeDHomeLayoutForPageScene:");
    method = LTMethod(service, scheme, "B24@0:8q16");
    if (method) {
        IMP prior = method_getImplementation(method);
        class_replaceMethod(service, scheme, imp_implementationWithBlock(^BOOL(id owner, NSInteger scene) {
            return LTEnabled(@"tabs.schemeD") || ((BOOL(*)(id,SEL,NSInteger))prior)(owner, scheme, scene);
        }), method_getTypeEncoding(method));
    }
}
