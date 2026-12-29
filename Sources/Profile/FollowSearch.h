#pragma once
#import "../ModelAccess.h"

static inline NSString *LTFollowText(id user, NSString *field) {
    id value = LTObject(user, field);
    if (![value isKindOfClass:NSString.class]) return @"";
    return [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

// Copy only the display fields. No live TikTok model crosses the main queue.
static inline NSArray *LTLoadedFollowRows(id page) {
    id adapter = LTObject(page, @"adapter");
    SEL objects = NSSelectorFromString(@"objectsForListAdapter:");
    Method getter = LTMethod(object_getClass(page), objects, "@24@0:8@16");
    if (!adapter || !getter) return @[];
    id sections = ((id (*)(id, SEL, id))method_getImplementation(getter))(page, objects, adapter);
    if (![sections isKindOfClass:NSArray.class]) return @[];
    Class fans = NSClassFromString(@"TTKFanStarFollowerSectionModel");
    Class following = NSClassFromString(@"TTKFanStarFollowingSectionModel");
    NSMutableArray *rows = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (id section in sections) {
        if (![section isKindOfClass:fans] && ![section isKindOfClass:following]) continue;
        id users = LTObject(section, @"users");
        if (![users isKindOfClass:NSArray.class]) continue;
        for (id user in users) {
            NSString *identifier = LTFollowText(user, @"userID");
            if (identifier.length && [seen containsObject:identifier]) continue;
            NSString *name = LTFollowText(user, @"nickname");
            NSString *handle = LTFollowText(user, @"uniqueIDForShow");
            if (!handle.length) handle = LTFollowText(user, @"mentionUniqueID");
            if ([handle hasPrefix:@"@"]) handle = [handle substringFromIndex:1];
            if (!name.length && !handle.length) continue;
            if (identifier.length) [seen addObject:identifier];
            [rows addObject:@[[name copy], [handle copy]]];
        }
    }
    return rows.copy;
}

static inline NSArray *LTFilterFollowRows(NSArray *rows, NSString *query) {
    NSString *term = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!term.length) return rows;
    BOOL handleOnly = [term hasPrefix:@"@"];
    if (handleOnly) term = [term substringFromIndex:1];
    NSMutableArray *matches = [NSMutableArray array];
    for (NSArray<NSString *> *row in rows) {
        if ((!handleOnly && [row[0] localizedCaseInsensitiveContainsString:term]) ||
            (row[1].length && (!term.length || [row[1] localizedCaseInsensitiveContainsString:term])))
            [matches addObject:row];
    }
    return matches.copy;
}
