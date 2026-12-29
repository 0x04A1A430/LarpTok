#pragma once
#import "../ModelAccess.h"
#import "../Post/VideoSource.h"

static inline BOOL LTBackgroundUser(id user, NSString *identifier) {
    if (![identifier isKindOfClass:NSString.class] || !identifier.length ||
        ![identifier isEqual:LTObject(user, @"userID")]) return NO;
    for (NSString *flag in @[@"isPrivateAccount", @"privateAccount", @"forcePrivateAccount", @"isGeoBlockedProfile"]) {
        if (!LTMethod(object_getClass(user), NSSelectorFromString(flag), "B16@0:8") || LTFlag(user, flag)) return NO;
    }
    return YES;
}

static inline NSURL *LTBackgroundPhoto(id request, id user) {
    if (!LTMethod(object_getClass(request), NSSelectorFromString(@"isCurrentUser"), "B16@0:8") ||
        LTFlag(request, @"isCurrentUser") || !LTBackgroundUser(user, LTObject(request, @"userID"))) return nil;
    id info = LTObject(request, @"bgInfo");
    if (!LTFlag(info, @"isPhoto")) return nil;
    for (NSString *field in @[@"imageUrlList", @"previewURLStrings"]) {
        id urls = LTObject(info, field);
        if (![urls isKindOfClass:NSArray.class]) continue;
        for (id candidate in urls) {
            NSURL *url = LTPublicURL(candidate);
            if (url) return url;
        }
    }
    return nil;
}
