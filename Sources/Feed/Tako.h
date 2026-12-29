#pragma once
#import "../ModelAccess.h"

// Only replace a known presentation predicate with its exact ABI. No hooks on
// UIKit base classes, model identity, network requests or message delivery.
static inline BOOL LTTakoGate(Class cls, NSString *name, const char *encoding, id block) {
    SEL sel = NSSelectorFromString(name);
    Method method = LTMethod(cls, sel, encoding);
    if (!method) return NO;
    class_replaceMethod(cls, sel, imp_implementationWithBlock(block), method_getTypeEncoding(method));
    return YES;
}

static inline BOOL LTTakoFlag(Class cls, NSString *name, BOOL value) {
    return LTTakoGate(cls, name, "B16@0:8", ^_Bool(__unused id owner) { return value; });
}

static inline BOOL LTTakoContext(Class cls, NSString *name) {
    return LTTakoGate(cls, name, "B24@0:8@16", ^_Bool(__unused id owner, __unused id context) { return false; });
}

static inline BOOL LTTakoPair(Class cls, NSString *name) {
    return LTTakoGate(cls, name, "B32@0:8@16@24", ^_Bool(__unused id owner, __unused id post, __unused id context) {
        return false;
    });
}

static inline BOOL LTTakoPost(Class cls, NSString *name) {
    return LTTakoGate(cls, name, "B40@0:8@16@24@32", ^_Bool(__unused id owner, __unused id post, __unused id ref, __unused id page) {
        return false;
    });
}

static inline BOOL LTTakoServiceGates(Class cls) {
    BOOL general = LTTakoFlag(cls, @"shouldShowTakoEntranceForGeneralCondition", NO);
    BOOL feed = LTTakoPost(cls, @"shouldShowTakoEntranceWithAwemeModel:referString:playlistPreviousPage:");
    LTTakoPost(cls, @"shouldShowCommentTakoEntranceWithAwemeModel:referString:playlistPreviousPage:");
    LTTakoContext(cls, @"shouldShowTakoSmartSearchEntranceWith:");
    LTTakoFlag(cls, @"shouldShowFYPTabOrSearchInflowTakoEntrance", NO);
    LTTakoFlag(cls, @"shouldShowTakoInboxEntrance", NO);
    return general && feed;
}

// The banner view is shared with unrelated content. Restore the last native
// visibility request before rebinding and never change the underlying model.
static inline BOOL LTTakoBanner(Class cls, Class tako) {
    SEL update = NSSelectorFromString(@"updateDataWithViewModel:");
    SEL hide = NSSelectorFromString(@"setHidden:");
    Method bind = LTMethod(cls, update, "v24@0:8@16");
    Method setter = LTMethod(cls, hide, "v20@0:8B16");
    if (!bind || !setter || !tako || !LTMethod(cls, NSSelectorFromString(@"isHidden"), "B16@0:8")) return NO;
    static char requested;
    void (*setHidden)(id, SEL, _Bool) = (void *)method_getImplementation(setter);
    void (*original)(id, SEL, id) = (void *)method_getImplementation(bind);
    class_replaceMethod(cls, hide, imp_implementationWithBlock(^(id view, _Bool hidden) {
        if (objc_getAssociatedObject(view, &requested)) {
            objc_setAssociatedObject(view, &requested, @(hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            hidden = true;
        }
        setHidden(view, hide, hidden);
    }), method_getTypeEncoding(setter));
    class_replaceMethod(cls, update, imp_implementationWithBlock(^(id view, id model) {
        NSNumber *prior = objc_getAssociatedObject(view, &requested);
        if (prior) {
            objc_setAssociatedObject(view, &requested, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            setHidden(view, hide, prior.boolValue);
        }
        original(view, update, model);
        if (![model isKindOfClass:tako]) return;
        objc_setAssociatedObject(view, &requested, @(LTFlag(view, @"isHidden")), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        setHidden(view, hide, true);
    }), method_getTypeEncoding(bind));
    return YES;
}
