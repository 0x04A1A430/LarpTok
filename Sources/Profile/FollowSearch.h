#pragma once
#import "../ModelAccess.h"

typedef enum {
    LTFollowUnavailable, LTFollowBusy, LTFollowReady, LTFollowEnd, LTFollowLimit
} LTFollowPaging;

static inline LTFollowPaging LTFollowPageState(id page, id director) {
    if (!director || LTObject(page, @"director") != director ||
        !LTMethod(object_getClass(page), NSSelectorFromString(@"loadMore"), "v16@0:8"))
        return LTFollowUnavailable;
    for (NSString *name in @[@"isRequesting", @"isSortChanging", @"isSearching", @"hasReachedListEnd"])
        if (!LTMethod(object_getClass(page), NSSelectorFromString(name), "B16@0:8")) return LTFollowUnavailable;
    for (NSString *name in @[@"hasListMore", @"reachMaximumUserCount"])
        if (!LTMethod(object_getClass(director), NSSelectorFromString(name), "B16@0:8")) return LTFollowUnavailable;
    if (LTFlag(page, @"isSearching") || LTFlag(director, @"isSearching") ||
        LTFlag(page, @"isSortChanging")) return LTFollowUnavailable;
    if (LTFlag(page, @"isRequesting")) return LTFollowBusy;
    if (LTFlag(director, @"reachMaximumUserCount")) return LTFollowLimit;
    if (!LTFlag(director, @"hasListMore") || LTFlag(page, @"hasReachedListEnd")) return LTFollowEnd;
    return LTFollowReady;
}

static inline BOOL LTLoadFollowPage(id page, id director) {
    if (LTFollowPageState(page, director) != LTFollowReady) return NO;
    SEL action = NSSelectorFromString(@"loadMore");
    Method handler = LTMethod(object_getClass(page), action, "v16@0:8");
    ((void (*)(id, SEL))method_getImplementation(handler))(page, action);
    return YES;
}

static inline NSString *LTFollowText(id user, NSString *field) {
    id value = LTObject(user, field);
    if (![value isKindOfClass:NSString.class]) return @"";
    return [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static inline void LTAppendFollowUsers(id users, NSMutableSet *seen, NSMutableArray *rows) {
    if (![users isKindOfClass:NSArray.class]) return;
    for (id user in users) {
        NSString *identifier = LTFollowText(user, @"userID");
        if ([identifier isEqual:@"0"]) identifier = @"";
        if (identifier.length && [seen containsObject:identifier]) continue;
        NSString *name = LTFollowText(user, @"nickname");
        if (!name.length) name = LTFollowText(user, @"displayName");
        NSString *handle = LTFollowText(user, @"uniqueIDForShow");
        if (!handle.length) handle = LTFollowText(user, @"mentionUniqueID");
        if ([handle hasPrefix:@"@"]) handle = [handle substringFromIndex:1];
        if (!name.length && !handle.length) continue;
        // Names need not be unique, even when TikTok omits an ID.
        id key = identifier.length ? identifier : (handle.length ? [@"@" stringByAppendingString:handle.lowercaseString]
                                                               : [NSValue valueWithNonretainedObject:user]);
        if (!identifier.length && [seen containsObject:key]) continue;
        [seen addObject:key];
        [rows addObject:@[[name copy], [handle copy]]];
    }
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
    id director = LTObject(page, @"director");
    BOOL includeLoaded = director && LTMethod(object_getClass(director), NSSelectorFromString(@"reachMaximumUserCount"), "B16@0:8") &&
        !LTFlag(director, @"reachMaximumUserCount") && !LTFlag(page, @"isSearching") && !LTFlag(director, @"isSearching");
    for (id section in sections) {
        if (![section isKindOfClass:fans] && ![section isKindOfClass:following]) continue;
        id users = LTObject(section, @"users");
        LTAppendFollowUsers(users, seen, rows);
        // 48.3.0 can keep earlier pages separately from the rendered section.
        if (!includeLoaded || LTFlag(section, @"showFollowerTruncationNoticeInOtherFollowerList")) continue;
        id loaded = LTObject(section, @"loadedUsers");
        if (loaded != users) LTAppendFollowUsers(loaded, seen, rows);
    }
    return rows.copy;
}

static inline NSArray *LTFilterFollowRows(NSArray *rows, NSString *query) {
    NSString *term = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!term.length) return rows;
    BOOL handleOnly = [term hasPrefix:@"@"];
    if (handleOnly) term = [term substringFromIndex:1];
    NSMutableArray *exact = [NSMutableArray array], *prefix = [NSMutableArray array], *matches = [NSMutableArray array];
    NSStringCompareOptions options = NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch | NSWidthInsensitiveSearch;
    for (NSArray<NSString *> *row in rows) {
        if (!term.length) {
            if (row[1].length) [matches addObject:row];
            continue;
        }
        NSRange handle = [row[1] rangeOfString:term options:options];
        NSRange name = handleOnly ? NSMakeRange(NSNotFound, 0) : [row[0] rangeOfString:term options:options];
        if ((handle.location == 0 && handle.length == row[1].length) ||
            (name.location == 0 && name.length == row[0].length)) [exact addObject:row];
        else if (handle.location == 0 || name.location == 0) [prefix addObject:row];
        else if (handle.location != NSNotFound || name.location != NSNotFound) [matches addObject:row];
    }
    [exact addObjectsFromArray:prefix];
    [exact addObjectsFromArray:matches];
    return exact.copy;
}
