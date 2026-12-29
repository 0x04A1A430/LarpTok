#pragma once
#import "../ModelAccess.h"

static NSString *const LTSettingsID = @"LarpTokSettings";

static inline BOOL LTNeedsSettingsRow(id manager, id plugin, NSString *identifier, Class accountClass) {
    if (!accountClass || object_getClass(plugin) != accountClass || ![identifier isEqual:@"Account"]) return NO;
    NSArray *ids = LTObject(manager, @"pluginIdentifiers");
    return [ids isKindOfClass:NSArray.class] && ![ids containsObject:LTSettingsID];
}
