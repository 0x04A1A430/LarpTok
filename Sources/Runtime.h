#pragma once
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <string.h>

extern void LTRecord(NSString *key, NSInteger delta);

static inline BOOL LTEnabled(NSString *key) {
    return [NSUserDefaults.standardUserDefaults boolForKey:[@"larptok." stringByAppendingString:key]];
}

// Never replace an inherited implementation on its superclass.
static inline Method LTMethod(Class cls, SEL selector, const char *encoding) {
    Method method = cls ? class_getInstanceMethod(cls, selector) : NULL;
    return method && !strcmp(method_getTypeEncoding(method), encoding) ? method : NULL;
}

static inline id LTObject(id object, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    Method method = LTMethod(object_getClass(object), sel, "@16@0:8");
    if (!method) return nil;
    return ((id (*)(id, SEL))method_getImplementation(method))(object, sel);
}

static inline BOOL LTFlag(id object, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    Method method = LTMethod(object_getClass(object), sel, "B16@0:8");
    return method && ((BOOL (*)(id, SEL))method_getImplementation(method))(object, sel);
}

static inline void LTAfter(NSString *name, NSString *action, void (^callback)(id)) {
    Class cls = NSClassFromString(name);
    SEL sel = NSSelectorFromString(action);
    Method method = LTMethod(cls, sel, "v16@0:8");
    if (!method) return;
    void (*original)(id, SEL) = (void *)method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^(id object) {
        original(object, sel);
        callback(object);
    });
    class_replaceMethod(cls, sel, hook, method_getTypeEncoding(method));
}
