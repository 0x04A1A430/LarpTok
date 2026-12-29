#import "../Runtime.h"

static void flag(Class cls, NSString *getter, NSString *key) {
    SEL sel = NSSelectorFromString(getter);
    Method method = LTMethod(cls, sel, "B16@0:8");
    LTRecord(getter, method ? 0 : -1);
    if (!method) return;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^BOOL(id owner) {
        return LTEnabled(key) || ((BOOL(*)(id,SEL))prior)(owner, sel);
    }), method_getTypeEncoding(method));
}

void LTInstallLayouts(void) {
    Class glass = object_getClass(NSClassFromString(@"TTKTabBarLiquidGlassConfig"));
    flag(glass, @"pillFirstDeferredTabSwitchEnabled", @"tabs.defer");
    flag(glass, @"scrollScaleEnabled", @"tabs.scale");
    flag(glass, @"foldScreenLiquidGlassEnabled", @"tabs.duoGlass");
    flag(glass, @"nonFullScreenLiquidGlassEnabled", @"tabs.duoGlass");
    Class adaptive = object_getClass(NSClassFromString(@"TTKFeedAdaptiveLayoutGate"));
    flag(adaptive, @"isEnabled", @"tabs.adaptive");
    SEL threshold = NSSelectorFromString(@"appWidthThreshold");
    Method method = LTMethod(adaptive, threshold, "d16@0:8");
    if (method) {
        IMP prior = method_getImplementation(method);
        class_replaceMethod(adaptive, threshold, imp_implementationWithBlock(^double(id owner) {
            return LTEnabled(@"tabs.adaptive") ? 0.0 : ((double(*)(id,SEL))prior)(owner, threshold);
        }), method_getTypeEncoding(method));
    }
    Class screen = object_getClass(NSClassFromString(@"AWEFeedInteractionElementScreenAdaptor"));
    SEL crop = NSSelectorFromString(@"p_shouldUseDuoFoldVideoLayoutForViewportWidth:");
    method = LTMethod(screen, crop, "B24@0:8d16");
    if (method) {
        IMP prior = method_getImplementation(method);
        class_replaceMethod(screen, crop, imp_implementationWithBlock(^BOOL(id owner, double width) {
            return LTEnabled(@"tabs.crop") || ((BOOL(*)(id,SEL,double))prior)(owner, crop, width);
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
