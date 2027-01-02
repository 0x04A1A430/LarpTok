#pragma once
#import "../ModelAccess.h"

static NSString *const LTPositionsKey = @"larptok.photo.positions";

static inline NSUInteger LTSlideCount(id post) {
    if (!LTFlag(post, @"isPhotoClip") || LTFlag(post, @"isAds")) return 0;
    id photos = LTObject(LTObject(post, @"photoAlbum"), @"photos");
    return [photos isKindOfClass:NSArray.class] ? [photos count] : 0;
}

id LTVisibleAlbumController(void);

// Current visible slide of an opened photo post (AWEPlayPhotoAlbumViewController),
// read live from its currentIndex getter so swiping to another photo is honored.
static inline NSUInteger LTVisibleSlideIndex(id controller, NSUInteger count) {
    SEL sel = NSSelectorFromString(@"currentIndex");
    Method getter = LTMethod(object_getClass(controller), sel, "Q16@0:8");
    if (!getter) return 0;
    NSUInteger index = ((NSUInteger (*)(id, SEL))method_getImplementation(getter))(controller, sel);
    return count == 0 || index < count ? index : 0;
}

static inline BOOL LTValidPhotoID(id key) {
    return [key isKindOfClass:NSString.class] && [key length] > 0 && [key length] <= 64;
}

static inline NSInteger LTInitialSlide(NSUserDefaults *prefs, id key, NSUInteger count, NSInteger original) {
    // Keep an explicit destination (e.g. a link into an album) and native sentinel values.
    if (original != 0 || count < 2 || !LTValidPhotoID(key)) return original;
    for (id row in [prefs arrayForKey:LTPositionsKey]) {
        if (![row isKindOfClass:NSDictionary.class] || ![key isEqual:row[@"id"]]) continue;
        id value = row[@"index"];
        if (![value isKindOfClass:NSNumber.class]) return original;
        NSInteger index = [value integerValue];
        return index > 0 && (NSUInteger)index < count ? index : original;
    }
    return original;
}

static inline void LTRememberSlide(NSUserDefaults *prefs, id key, NSUInteger count, NSUInteger index) {
    if (count < 2 || index >= count || !LTValidPhotoID(key)) return;
    NSArray *previous = [prefs arrayForKey:LTPositionsKey];
    if (!index && !previous.count) return;
    NSMutableArray *next = [NSMutableArray array];
    // Going back to the first slide cancels the last saved position.
    if (index) [next addObject:@{@"id": key, @"index": @(index)}];
    for (id row in previous) {
        if (![row isKindOfClass:NSDictionary.class] || !LTValidPhotoID(row[@"id"]) ||
            ![row[@"index"] isKindOfClass:NSNumber.class] || [key isEqual:row[@"id"]]) continue;
        [next addObject:row];
        if (next.count == 100) break;
    }
    if (![next isEqualToArray:previous]) [prefs setObject:next forKey:LTPositionsKey];
}
