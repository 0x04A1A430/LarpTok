#pragma once
#import <UIKit/UIKit.h>
#import "ModelAccess.h"

extern UINavigationController *LTMenuNavigation(UIViewController *root, BOOL embedded);
extern void LTRecord(NSString *key, NSInteger delta);

static inline NSString *LTTitle(NSString *ru, NSString *en) {
    return [[NSUserDefaults.standardUserDefaults stringForKey:@"larptok.selected_language"] isEqual:@"en"] ? en : ru;
}

static inline UIViewController *LTTopController(UIWindow *window) {
    if (!window) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class] ||
                scene.activationState != UISceneActivationStateForegroundActive) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) if (w.isKeyWindow && !window) window = w;
        }
    }
    UIViewController *top = window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    return top;
}

static inline void LTStyleDownloadButton(UIButton *button) {
    button.backgroundColor = UIColor.clearColor;
    button.tintColor = UIColor.whiteColor;
    button.layer.shadowColor = UIColor.blackColor.CGColor;
    button.layer.shadowOpacity = 0.55;
    button.layer.shadowRadius = 2;
    button.layer.shadowOffset = CGSizeMake(0, 1);
}

static inline BOOL LTEnabled(NSString *key) {
    return [NSUserDefaults.standardUserDefaults boolForKey:[@"larptok." stringByAppendingString:key]];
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
