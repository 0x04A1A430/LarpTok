#import "../Runtime.h"
#import "Embed.h"

static BOOL installChannel(NSString *name) {
    Class cls = NSClassFromString(name);
    SEL share = NSSelectorFromString(@"share");
    Method method = LTMethod(cls, share, "B16@0:8");
    Class model = NSClassFromString(@"AWEAwemeModel");
    if (!model || !method || !LTMethod(cls, NSSelectorFromString(@"context"), "@16@0:8")) return NO;
    _Bool (*original)(id, SEL) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, share, imp_implementationWithBlock(^_Bool(id channel) {
        if (!NSThread.isMainThread || !LTEnabled(@"media.embedLinks")) return original(channel, share);
        id post = LTObject(LTObject(channel, @"context"), @"aweme");
        if (![post isKindOfClass:model]) return original(channel, share);
        NSString *itemID = LTObject(post, @"itemID");
        if (![itemID isKindOfClass:NSString.class] || !itemID.length) return original(channel, share);
        UIPasteboard *board = UIPasteboard.generalPasteboard;
        NSInteger before = board.changeCount;
        _Bool success = original(channel, share);
        // Never observe subsequent clipboard changes. Only inspect the single
        // write made by TikTok's successful, synchronous Copy Link operation.
        if (!success || board.changeCount == before || !LTEnabled(@"media.embedLinks") ||
            !LTShareWroteLink(before, board.changeCount, board.numberOfItems) ||
            ![itemID isEqual:LTObject(post, @"itemID")]) return success;
        NSString *link = board.string ?: board.URL.absoluteString;
        NSDictionary *item = LTSharedPlayerItem(link, itemID, LTObject(post, @"shareURL"),
                                                LTObject(LTObject(post, @"shareInfo"), @"shareUrl"));
        if (item && LTShareWroteLink(before, board.changeCount, board.numberOfItems)) {
            board.items = @[item];
            LTRecord(@"media.embedCopied", 1);
        }
        return success;
    }), method_getTypeEncoding(method));
    return YES;
}

void LTInstallEmbedLinks(void) {
    BOOL legacy = installChannel(@"AWECopyLinkShareChannel");
    BOOL current = installChannel(@"TTKShareCopyChannel");
    LTRecord(@"media.embedLinks", legacy || current ? 0 : -1);
}
