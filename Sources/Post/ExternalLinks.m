#import "../Runtime.h"
#import "ExternalLinks.h"
#import "LinkRequest.h"
#if __has_include(<WebKit/WKNavigationDelegate.h>)
#import <WebKit/WKNavigationDelegate.h>
#import <WebKit/WKNavigationAction.h>
#import <WebKit/WKFrameInfo.h>
#else
// The Windows SDK checkout stores WebKit under Cryptexes, outside the framework search path.
// Only delegate argument types are needed here. Keep WebKit unlinked.
typedef NSInteger WKNavigationActionPolicy;
enum {
    WKNavigationActionPolicyCancel = 0, WKNavigationActionPolicyAllow = 1
};
enum { WKNavigationTypeLinkActivated = 0 };
@interface WKFrameInfo : NSObject
@property(nonatomic, readonly, getter=isMainFrame) BOOL mainFrame;
@property(nonatomic, readonly, copy) NSURLRequest *request;
@end
@interface WKNavigationAction : NSObject
@property(nonatomic, readonly) NSInteger navigationType;
@property(nonatomic, readonly) BOOL shouldPerformDownload;
@property(nonatomic, readonly, copy) NSURLRequest *request;
@property(nonatomic, readonly, copy) WKFrameInfo *sourceFrame, *targetFrame;
@end
#endif

static BOOL optedIn(void) {
    return NSThread.isMainThread && LTEnabled(@"media.externalBrowser") &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
}

static void openExternal(NSURL *url, void (^completion)(BOOL)) {
    // Both profile delegates can resolve the same tap. A failed external
    // launch must fall back locally, without another attempt by the caller.
    static NSMutableDictionary *opening;
    if (!opening) opening = [NSMutableDictionary dictionary];
    NSURL *identity = LTBrowserIdentity(url);
    if (!LTBeginLink(opening, identity, completion)) return;
    [UIApplication.sharedApplication openURL:url options:@{} completionHandler:^(BOOL success) {
        LTRecord(success ? @"media.externalBrowser" : @"media.externalFailed", 1);
        LTFinishLink(opening, identity, success);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 750 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            [opening removeObjectForKey:identity];
        });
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

typedef void (^LTPolicy)(WKNavigationActionPolicy);

static void installStickerLinks(void) {
    Class ownerClass = NSClassFromString(@"TTKAttributionLinkStickerDisplayHandler");
    SEL tap = NSSelectorFromString(@"p_openURLWithUniversalLinkOrIAB:linkName:");
    Method handler = LTMethod(ownerClass, tap, "v32@0:8@16@24");
    if (handler) {
        void (*original)(id, SEL, id, id) = (void *)method_getImplementation(handler);
        class_replaceMethod(ownerClass, tap, imp_implementationWithBlock(^(id owner, id value, id name) {
            NSURL *url = optedIn() ? LTDirectWebLink(value) : nil;
            if (!url) { original(owner, tap, value, name); return; }
            openExternal(url, ^(BOOL success) {
                if (!success) original(owner, tap, value, name);
            });
        }), method_getTypeEncoding(handler));
    }
    Class header = NSClassFromString(@"AWEStickerDetailHeaderView");
    SEL select = NSSelectorFromString(@"didSelectLinkWithOpenURL:webUrl:webTitle:");
    Method detail = LTMethod(header, select, "v40@0:8@16@24@32");
    if (detail) {
        void (*original)(id, SEL, id, id, id) = (void *)method_getImplementation(detail);
        class_replaceMethod(header, select, imp_implementationWithBlock(^(id owner, id route, id web, id title) {
            NSURL *url = optedIn() ? LTStickerDestination(route, web) : nil;
            if (!url) { original(owner, select, route, web, title); return; }
            openExternal(url, ^(BOOL success) {
                if (!success) original(owner, select, route, web, title);
            });
        }), method_getTypeEncoding(detail));
    }
    LTRecord(@"media.stickerNavigation", handler || detail ? 0 : -1);
}

static void installNavigation(NSString *name, NSString *counter, BOOL alternate) {
    Class cls = NSClassFromString(name);
    SEL sel = NSSelectorFromString(alternate ? @"webView:decidePolicyForNaviAction:decisionHandler:" :
                                             @"webView:decidePolicyForNavigationAction:decisionHandler:");
    Method method = LTMethod(cls, sel, "v40@0:8@16@24@?32");
    LTRecord(counter, method ? 0 : -1);
    if (!method) return;
    void (*original)(id,SEL,id,id,LTPolicy) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(id owner, id browser, WKNavigationAction *action, LTPolicy decide) {
        if (!decide || !optedIn() || ![action isKindOfClass:NSClassFromString(@"WKNavigationAction")] ||
            action.navigationType != WKNavigationTypeLinkActivated || action.shouldPerformDownload ||
            !LTExternalFrames(action.sourceFrame.isMainFrame, action.targetFrame != nil, action.targetFrame.isMainFrame)) {
            original(owner, sel, browser, action, decide);
            return;
        }
        NSURL *url = LTExternalWebURL(action.sourceFrame.request, action.request);
        if (!url) { original(owner, sel, browser, action, decide); return; }
        // Consume only the first policy result, including when a delegate calls back off main.
        __block BOOL handled = NO;
        LTPolicy resolve = ^(WKNavigationActionPolicy policy) {
            if (handled) return;
            handled = YES;
            if (policy != WKNavigationActionPolicyAllow || !optedIn() || LTFlag(owner, @"pendingLinkSafety") ||
                LTFlag(owner, @"p_shouldShowLinkSafety") || LTObject(owner, @"redirectionUrl")) {
                decide(policy);
                return;
            }
            openExternal(url, ^(BOOL success) { decide(success ? WKNavigationActionPolicyCancel : policy); });
        };
        original(owner, sel, browser, action, ^(WKNavigationActionPolicy policy) {
            if (NSThread.isMainThread) resolve(policy);
            else dispatch_async(dispatch_get_main_queue(), ^{ resolve(policy); });
        });
    }), method_getTypeEncoding(method));
}

void LTInstallExternalLinks(void) {
    installSocialLinks();
    installStickerLinks();
    installNavigation(@"TTKProfileSparkManager", @"media.profileNavigation", NO);
    installNavigation(@"TTKProfileSparkManager", @"media.profileAlternateNavigation", YES);
    installNavigation(@"TTKSearchSparkNavigationBar", @"media.searchNavigation", NO);
    installNavigation(@"TTKMusicThirdPartyAnchorSparkNavigationBar", @"media.musicNavigation", NO);
    installNavigation(@"TTKPOIThirdPartyWebSparkViewController", @"media.placeNavigation", NO);
}
