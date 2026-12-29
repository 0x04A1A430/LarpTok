#pragma once
#import "../ModelAccess.h"

static inline id LTAuthorTextLabel(id button) {
    // On 48.3.0 authorLabel is a composite AWEUserNameLabel with separate badges.
    id container = LTObject(button, @"authorLabel");
    return LTObject(container, @"nameLabel") ?: container;
}

static inline NSString *LTAuthorHandle(id user) {
    for (NSString *key in @[@"uniqueIDForShow", @"mentionUniqueID", @"tiktokDisplayID"]) {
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
