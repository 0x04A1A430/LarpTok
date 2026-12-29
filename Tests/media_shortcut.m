#import "../Sources/Chat/MediaShortcut.h"
#include <assert.h>

@interface LTMediaFixture : NSObject
@property(nonatomic, strong) id message, viewOnceCountdown;
@property(nonatomic) _Bool isCurrentlyDisplaying, isMessageStateReadyForFollowUpActions, p_showsTopDownloadButton;
@property(nonatomic) _Bool didFailToLoad, needBlockScreenshot, hasDiscardedViewOnceMedia;
@property(nonatomic) _Bool isDisappearingMessage, recalled, isMasked, shouldForceMask, shouldShowANSAMask;
@end
@implementation LTMediaFixture
@end

int main(void) {
    @autoreleasepool {
        LTMediaFixture *viewer = [LTMediaFixture new], *message = [LTMediaFixture new];
        viewer.message = message;
        viewer.isCurrentlyDisplaying = viewer.isMessageStateReadyForFollowUpActions = 1;
        assert(!LTCanSaveChatMedia(viewer, message));
        viewer.p_showsTopDownloadButton = 1;
        assert(LTCanSaveChatMedia(viewer, message));
        for (NSString *field in @[@"isDisappearingMessage", @"recalled", @"isMasked", @"shouldForceMask", @"shouldShowANSAMask"]) {
            [message setValue:@YES forKey:field];
            assert(!LTCanSaveChatMedia(viewer, message));
            [message setValue:@NO forKey:field];
        }
        for (NSString *field in @[@"didFailToLoad", @"needBlockScreenshot", @"hasDiscardedViewOnceMedia", @"viewOnceCountdown"]) {
            [viewer setValue:@YES forKey:field];
            assert(!LTCanSaveChatMedia(viewer, message));
            [viewer setValue:@NO forKey:field];
        }
        viewer.viewOnceCountdown = nil;
        viewer.isCurrentlyDisplaying = 0;
        assert(!LTCanSaveChatMedia(viewer, message));
        viewer.isCurrentlyDisplaying = 1;
        viewer.isMessageStateReadyForFollowUpActions = 0;
        assert(!LTCanSaveChatMedia(viewer, message));
        viewer.isMessageStateReadyForFollowUpActions = 1;
        assert(LTCanSaveChatMedia(viewer, message));
        // A reused viewer must not act on the message from a previous touch.
        LTMediaFixture *next = [LTMediaFixture new];
        viewer.message = next;
        assert(!LTCanSaveChatMedia(viewer, message));
        assert(LTCanSaveChatMedia(viewer, next));
        next.isMasked = 1;
        assert(!LTCanSaveChatMedia(viewer, next));
        next.isMasked = 0;
        assert(LTCanSaveChatMedia(viewer, next));
        viewer.p_showsTopDownloadButton = 0;
        assert(!LTCanSaveChatMedia(viewer, next));
        viewer.p_showsTopDownloadButton = 1;
        viewer.message = [NSObject new];
        assert(!LTCanSaveChatMedia(viewer, message));
        assert(!LTCanSaveChatMedia(viewer, viewer.message));
        assert(!LTCanSaveChatMedia(viewer, nil));
    }
}
