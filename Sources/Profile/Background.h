#pragma once
#import "../ModelAccess.h"
#import "../Post/VideoSource.h"
#import "../Post/Formats.h"

typedef enum {
    LTEditorHidden, LTEditorFooter, LTEditorBar, LTEditorHeader
} LTEditorSlot;

static inline LTEditorSlot LTBackgroundSlot(BOOL needed, BOOL footerFree, BOOL barVisible, BOOL headerFree) {
    if (!needed) return LTEditorHidden;
    if (footerFree) return LTEditorFooter;
    if (barVisible) return LTEditorBar;
    return headerFree ? LTEditorHeader : LTEditorHidden;
}

static inline BOOL LTBackgroundUser(id user, NSString *identifier) {
    if (![identifier isKindOfClass:NSString.class] || !identifier.length ||
        ![identifier isEqual:LTObject(user, @"userID")]) return NO;
    for (NSString *flag in @[@"isPrivateAccount", @"privateAccount", @"forcePrivateAccount", @"isGeoBlockedProfile"]) {
        if (!LTMethod(object_getClass(user), NSSelectorFromString(flag), "B16@0:8") || LTFlag(user, flag)) return NO;
    }
    return YES;
}

static inline NSURL *LTBackgroundMedia(id request, id user, LTMediaType *type) {
    if (!LTMethod(object_getClass(request), NSSelectorFromString(@"isCurrentUser"), "B16@0:8") ||
        LTFlag(request, @"isCurrentUser") || !LTBackgroundUser(user, LTObject(request, @"userID"))) return nil;
    id info = LTObject(request, @"bgInfo");
    BOOL photo = LTFlag(info, @"isPhoto");
    BOOL movie = LTFlag(info, @"isVideo");
    if (photo == movie) return nil;
    if (movie) {
        id video = LTObject(LTObject(info, @"videoAweme"), @"video");
        // The preview URL list can contain a still cover even for video backgrounds.
        NSURL *url = LTMediaURL(LTObject(video, @"downloadURL")) ?: LTMediaURL(LTObject(video, @"playURL"));
        if (url && type) *type = LTVideo;
        return url;
    }
    for (NSString *field in @[@"imageUrlList", @"previewURLStrings"]) {
        id urls = LTObject(info, field);
        if (![urls isKindOfClass:NSArray.class]) continue;
        for (id candidate in urls) {
            NSURL *url = LTPublicURL(candidate);
            if (url) {
                if (type) *type = LTImage;
                return url;
            }
        }
    }
    return nil;
}
