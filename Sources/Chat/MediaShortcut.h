#pragma once
#import "../ModelAccess.h"

static inline BOOL LTCanSaveChatMedia(id viewer, id message) {
    if (!message || LTObject(viewer, @"message") != message ||
        !LTFlag(viewer, @"isCurrentlyDisplaying") || !LTFlag(viewer, @"isMessageStateReadyForFollowUpActions") ||
        LTFlag(viewer, @"didFailToLoad") || LTFlag(viewer, @"needBlockScreenshot") ||
        LTFlag(viewer, @"hasDiscardedViewOnceMedia") || LTObject(viewer, @"viewOnceCountdown")) return NO;
    // Missing privacy information must never be treated as permission to save.
    for (NSString *flag in @[@"isDisappearingMessage", @"recalled", @"isMasked", @"shouldForceMask", @"shouldShowANSAMask"]) {
        if (!LTMethod(object_getClass(message), NSSelectorFromString(flag), "B16@0:8") || LTFlag(message, flag)) return NO;
    }
    return LTFlag(viewer, @"p_showsTopDownloadButton");
}
