#pragma once
#import "../ModelAccess.h"

static inline BOOL LTUsePollGlass(NSUserDefaults *settings) {
    if (![settings boolForKey:@"larptok.glass.overrideAreas"]) return NO;
    id extras = [settings objectForKey:@"larptok.glass.area.extras"];
    return ![extras isKindOfClass:NSNumber.class] || [extras boolValue];
}

static inline BOOL LTGlassAreaFlag(Class cls, NSString *getter, NSString *area, NSUserDefaults *settings) {
    SEL sel = NSSelectorFromString(getter);
    Method method = LTMethod(cls, sel, "B16@0:8");
    if (!method) return NO;
    IMP prior = method_getImplementation(method);
    NSString *key = [@"larptok." stringByAppendingString:area];
    IMP replacement = imp_implementationWithBlock(^_Bool(id owner) {
        if (![settings boolForKey:@"larptok.glass.overrideAreas"])
            return ((_Bool (*)(id, SEL))prior)(owner, sel);
        NSNumber *choice = [settings objectForKey:key];
        return [choice isKindOfClass:NSNumber.class] ? choice.boolValue : YES;
    });
    class_replaceMethod(cls, sel, replacement, method_getTypeEncoding(method));
    return YES;
}
