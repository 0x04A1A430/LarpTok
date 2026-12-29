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
}
