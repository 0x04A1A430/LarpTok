#pragma once
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <string.h>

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
    return method && ((_Bool (*)(id, SEL))method_getImplementation(method))(object, sel);
}
