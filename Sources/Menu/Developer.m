#import "../Runtime.h"
#import "../Runtime/SelfChecks.h"
#import "../Region.h"

extern NSDictionary<NSString *, NSNumber *> *LTCompatibilityChecks(void);
extern NSURL *LTAPIOrigin(void);

static void runDiagnostics(NSMutableDictionary *result) {
    if (![result isKindOfClass:NSMutableDictionary.class]) return;
    result[@"tests"] = LTAlgorithmChecks();
    result[@"hooks"] = LTCompatibilityChecks();
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSString *mode = [prefs stringForKey:@"larptok.region.mode"] ?: @"off";
    NSString *target = LTRegionCode([prefs stringForKey:@"larptok.region.country"] ?: @"US");
    BOOL valid = [@[@"ru", @"off", @"basic", @"full"] containsObject:mode] &&
        ([mode isEqual:@"off"] || (target && !([target isEqual:@"RU"] && [mode isEqual:@"ru"])));
    result[@"regionMode"] = @(valid ? (NSInteger)LTReadRegionMode(mode) : -1);
    result[@"apiConfigured"] = @(LTAPIOrigin() != nil);
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    id token = [center addObserverForName:@"LTRegionStatus" object:nil queue:nil usingBlock:^(NSNotification *note) {
        for (NSString *key in @[@"available", @"reads", @"changes"]) {
            id value = note.userInfo[key];
            if ([value isKindOfClass:NSNumber.class]) result[key] = value;
        }
    }];
    [center postNotificationName:@"LTRegionQuery" object:nil];
    [center removeObserver:token];
}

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
    // Synchronous delivery: snapshot() posts and reads the filled result immediately.
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTDeveloperRun" object:nil
        queue:nil usingBlock:^(NSNotification *note) { runDiagnostics(note.object); }];
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTToggleExplorer" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { toggleExplorer(); }];
}
