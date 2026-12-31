#pragma once
#import "../ModelAccess.h"
#include <math.h>

typedef struct {
    double nameWidth;
    BOOL showTime;
} LTAuthorLayout;

// The native label's width is based on the nickname, not the replacement handle.
static inline LTAuthorLayout LTAuthorFit(double available, double name, double time) {
    if (!isfinite(available) || !isfinite(name) || available <= 0 || name <= 0)
        return (LTAuthorLayout){0, NO};
    double width = MIN(floor(available), ceil(name) + 1);
    return (LTAuthorLayout){width, time > 0 && width + ceil(time) + 1 <= available};
}

// A photo tag can start immediately after a very short native nickname.
// Prefer a full line above the tag over shrinking the replacement handle.
static inline BOOL LTPhotoNeedsLine(double available, double fullWidth, double name, double time) {
    double needed = ceil(name) + 1 + (time > 0 ? ceil(time) + 1 : 0);
    return available < needed && fullWidth > available && fullWidth >= 48;
}

static inline double LTAuthorRightEdge(double edge, double left, double center,
                                       double x, double y, double height) {
    if (x > left && y <= center && center <= y + height) return MIN(edge, x - 5);
    return edge;
}

static inline id LTAuthorTextLabel(id button) {
    // On 48.3.0 authorLabel is a composite AWEUserNameLabel with separate badges.
    id container = LTObject(button, @"authorLabel");
    return LTObject(container, @"nameLabel") ?: container;
}

static inline NSString *LTAuthorHandle(id user) {
    for (NSString *key in @[@"uniqueIDForShow", @"mentionUniqueID", @"tiktokDisplayID",
                            @"uniqueId", @"uniqueID", @"username", @"userName"]) {
        id raw = LTObject(user, key);
        if (![raw isKindOfClass:NSString.class]) continue;
        NSString *value = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if ([value hasPrefix:@"@"]) value = [value substringFromIndex:1];
        if (value.length && ![value hasPrefix:@"@"] &&
            [value rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location == NSNotFound)
            return value;
    }
    return nil;
}
