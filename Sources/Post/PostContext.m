#import "PostContext.h"
#import "../ModelAccess.h"

id LTDisplayedPost(id page, Class awemeClass) {
    // Detail pages don't expose the home tab's "isCurrentFeedVCEqualsSelf".
    // Prefer what is displayed over a preloaded or still playing neighbouring item.
    for (NSString *key in @[@"currentDisplayingAweme", @"currentAweme", @"currentPlayingAweme", @"awemeModel"]) {
        id post = LTObject(page, key);
        if ([post isKindOfClass:awemeClass]) return post;
    }
    return nil;
}

id LTPanelPost(id panel, Class awemeClass) {
    if (!awemeClass) return nil;
    id extensions = LTObject(panel, @"extensionSet");
    NSMutableOrderedSet *sources = [extensions isKindOfClass:NSOrderedSet.class] ?
        [extensions mutableCopy] : [NSMutableOrderedSet orderedSet];
    SEL get = NSSelectorFromString(@"extensionOfClass:");
    Method getter = LTMethod(object_getClass(panel), get, "@24@0:8#16");
    Class contextClass = NSClassFromString(@"TTKCISharePanelExtension");
    if (getter && contextClass) {
        id extension = ((id(*)(id,SEL,Class))method_getImplementation(getter))(panel, get, contextClass);
        if (extension) [sources addObject:extension];
    }
    id post = nil;
    for (id extension in sources) {
        if (LTObject(extension, @"sharePanel") != panel) continue;
        id candidate = LTObject(LTObject(extension, @"context"), @"aweme");
        if (![candidate isKindOfClass:awemeClass]) continue;
        // A mixed panel must never export an unrelated item from the underlying feed.
        if (post && post != candidate) return nil;
        post = candidate;
    }
    return post;
}

NSString *LTRecommendation(id post) {
    id reason = LTObject(post, @"recReason");
    NSMutableOrderedSet *lines = [NSMutableOrderedSet orderedSet];
    for (NSString *key in @[@"recTitle", @"recBody", @"recSubBody"]) {
        id value = LTObject(reason, key);
        if (![value isKindOfClass:NSString.class]) continue;
        NSString *text = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (text.length) [lines addObject:text];
    }
    if (lines.count) return [lines.array componentsJoinedByString:@"\n"];
    id tag = LTObject(LTObject(post, @"recReasonTag"), @"desc");
    return [tag isKindOfClass:NSString.class] ?
        [tag stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : nil;
}
