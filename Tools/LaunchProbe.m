#import <UIKit/UIKit.h>
#import "../Sources/Runtime/SelfChecks.h"
#import "../Sources/Runtime/Host.h"

extern NSDictionary<NSString *, NSNumber *> *LTCompatibilityChecks(void);

// Separate diagnostic binary. No production entry point, swizzling, account
// access, API client or persistent preference writes are linked into this build.
@interface LTLaunchProbeGesture : UILongPressGestureRecognizer
@end

@implementation LTLaunchProbeGesture
- (void)inspect {
    UIWindow *window = self.view.window;
    if (self.state != UIGestureRecognizerStateBegan || !window.isKeyWindow ||
        window.windowScene.activationState != UISceneActivationStateForegroundActive) return;
    UIViewController *top = window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if (!top.viewIfLoaded.window || top.isBeingDismissed || [top isKindOfClass:UIAlertController.class]) return;
    NSDictionary *tests = LTAlgorithmChecks();
    NSDictionary *methods = LTCompatibilityChecks();
    NSMutableString *log = [NSMutableString stringWithFormat:
        @"LarpTok diagnostic only · %@ · iOS %@\nModules off. Tests %lu / signatures %lu\n",
        [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"],
        UIDevice.currentDevice.systemVersion, (unsigned long)tests.count, (unsigned long)methods.count];
    for (NSString *key in [tests.allKeys sortedArrayUsingSelector:@selector(compare:)])
        [log appendFormat:@"%@ %@\n", [tests[key] boolValue] ? @"OK" : @"FAIL", key];
    [log appendString:@"1=match, -1=class missing, -2=method missing, -3=signature mismatch\n"];
    for (NSString *key in [methods.allKeys sortedArrayUsingSelector:@selector(compare:)])
        [log appendFormat:@"%@ %@\n", methods[key], key];
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[log.copy]
        applicationActivities:nil];
    share.popoverPresentationController.sourceView = top.view;
    share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds),
        CGRectGetMidY(top.view.bounds), 1, 1);
    [top presentViewController:share animated:YES completion:nil];
}
@end

static void attachProbe(void) {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (!window.isKeyWindow || window.windowLevel != UIWindowLevelNormal || !window.rootViewController) continue;
            for (UIGestureRecognizer *gesture in window.gestureRecognizers)
                if ([gesture isKindOfClass:LTLaunchProbeGesture.class]) return;
            LTLaunchProbeGesture *probe = [[LTLaunchProbeGesture alloc] initWithTarget:nil action:nil];
            [probe addTarget:probe action:@selector(inspect)];
            probe.minimumPressDuration = 0.65;
            probe.numberOfTouchesRequired = 2;
            probe.cancelsTouchesInView = NO;
            [window addGestureRecognizer:probe];
            return;
        }
    }
}

__attribute__((constructor))
static void startProbe(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSBundle *bundle = NSBundle.mainBundle;
        if (!LTIsTikTokHost(bundle.bundlePath, bundle.infoDictionary)) return;
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
                dispatch_async(dispatch_get_main_queue(), ^{ attachProbe(); });
            }];
        attachProbe();
    });
}
