#pragma once
#import "../ModelAccess.h"

static NSString *const LTSettingsID = @"LarpTokSettings";

static inline BOOL LTNeedsSettingsRow(id manager, id plugin, NSString *identifier, Class accountClass) {
    if (!accountClass || ![plugin isKindOfClass:accountClass] || ![identifier isKindOfClass:NSString.class] || ![identifier isEqual:@"Account"]) return NO;
    NSArray *ids = LTObject(manager, @"pluginIdentifiers");
    return [ids isKindOfClass:NSArray.class] && ![ids containsObject:LTSettingsID];
}
