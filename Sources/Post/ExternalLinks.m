#import "../Runtime.h"
#import "ExternalLinks.h"
#if __has_include(<WebKit/WKNavigationDelegate.h>)
#import <WebKit/WKNavigationDelegate.h>
#import <WebKit/WKNavigationAction.h>
#import <WebKit/WKFrameInfo.h>
#endif

static BOOL optedIn(void) {
    return NSThread.isMainThread && LTEnabled(@"media.externalBrowser") &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
}

static void openExternal(NSURL *url, void (^completion)(BOOL)) {
    [UIApplication.sharedApplication openURL:url options:@{} completionHandler:^(BOOL success) {
        LTRecord(success ? @"media.externalBrowser" : @"media.externalFailed", 1);
        completion(success);
    }];
}

static void installSocialLinks(void) {
    Class cls = NSClassFromString(@"TTKProfileSocialEntrancesComponent");
    SEL sel = NSSelectorFromString(@"p_openUrlWithInAppBrowser:");
    Method method = LTMethod(cls, sel, "v24@0:8@16");
    LTRecord(@"media.socialLink", method ? 0 : -1);
    if (!method) return;
    void (*original)(id,SEL,id) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(id owner, id value) {
        NSURL *url = optedIn() ? LTExternalProfileURL(value) : nil;
        if (!url) { original(owner, sel, value); return; }
        openExternal(url, ^(BOOL success) {
            if (!success) original(owner, sel, value);
        });
    }), method_getTypeEncoding(method));
}

#if __has_include(<WebKit/WKNavigationDelegate.h>)
typedef void (^LTPolicy)(WKNavigationActionPolicy);

static void installProfileNavigation(void) {
    Class cls = NSClassFromString(@"TTKProfileSparkManager");
    SEL sel = NSSelectorFromString(@"webView:decidePolicyForNavigationAction:decisionHandler:");
    Method method = LTMethod(cls, sel, "v40@0:8@16@24@?32");
    LTRecord(@"media.profileNavigation", method ? 0 : -1);
    if (!method) return;
    void (*original)(id,SEL,id,id,LTPolicy) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(id owner, id browser, WKNavigationAction *action, LTPolicy decide) {
        if (!decide || !optedIn() || ![action isKindOfClass:NSClassFromString(@"WKNavigationAction")] ||
            action.navigationType != WKNavigationTypeLinkActivated || !action.sourceFrame.isMainFrame ||
            !action.targetFrame.isMainFrame || ![action.request.HTTPMethod isEqual:@"GET"] ||
            action.request.HTTPBody || action.request.HTTPBodyStream) {
            original(owner, sel, browser, action, decide);
            return;
        }
        NSURL *url = LTExternalProfileURL(action.request.URL);
        if (!url) { original(owner, sel, browser, action, decide); return; }
        // Respect the original safety decision before passing a link to iOS.
        original(owner, sel, browser, action, ^(WKNavigationActionPolicy policy) {
            if (policy != WKNavigationActionPolicyAllow || !optedIn() || LTFlag(owner, @"pendingLinkSafety")) {
                decide(policy);
                return;
            }
            openExternal(url, ^(BOOL success) { decide(success ? WKNavigationActionPolicyCancel : policy); });
        });
    }), method_getTypeEncoding(method));
}
#endif

void LTInstallExternalLinks(void) {
    installSocialLinks();
#if __has_include(<WebKit/WKNavigationDelegate.h>)
    installProfileNavigation();
#endif
}
