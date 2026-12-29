#import "../Runtime.h"

// FLEX is optional and must already be present in the developer's app.
static void toggleExplorer(void) {
    if (!LTEnabled(@"show_all_settings") ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    UIViewController *top = LTTopController(nil);
    UIWindow *window = top.viewIfLoaded.window;
    if (!window.isKeyWindow || top.isBeingDismissed || [top isKindOfClass:UIAlertController.class]) return;
    id manager = LTObject(NSClassFromString(@"FLEXManager"), @"sharedManager");
    SEL toggle = NSSelectorFromString(@"toggleExplorer");
    Method method = LTMethod(object_getClass(manager), toggle, "v16@0:8");
    if (method) {
        ((void (*)(id, SEL))method_getImplementation(method))(manager, toggle);
        LTRecord(@"developer.flex", 1);
        return;
    }
    LTRecord(@"developer.flex", -1);
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"FLEX"
        message:LTTitle(@"В этой сборке нет совместимого FLEX.", @"This build has no compatible FLEX inspector.")
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:alert animated:YES completion:nil];
}

void LTInstallDeveloperMenu(void) {
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTToggleExplorer" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { toggleExplorer(); }];
}
