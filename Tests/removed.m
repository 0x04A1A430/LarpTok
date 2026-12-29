#import "../Sources/Feed/Removed.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        NSMutableDictionary *counts = [NSMutableDictionary dictionary];
        LTFeedRules rules = {.keywords = "match", .authors = "creator", .hidePhotos = true, .keepChatPosts = true};
        LTFeedPost post = {.caption = "match match", .username = "creator", .displayName = "creator", .photo = true};
        assert(LTCountRemoved(counts, rules, post));
        NSDictionary *expected = @{@"total": @1, @"words": @1, @"authors": @1, @"photos": @1};
        assert([counts isEqual:expected]);
        post.sharedInChat = true;
        assert(!LTCountRemoved(counts, rules, post));
        assert([counts isEqual:expected]);
        LTStoreRemoved(prefs, counts);
        [counts removeAllObjects];
        assert(!LTCountRemoved(counts, rules, (LTFeedPost){0}));
        LTStoreRemoved(prefs, counts);
        assert([[prefs dictionaryForKey:@"larptok.feed.removed"] isEqual:expected]);
        assert(LTCountRemoved(counts, rules, (LTFeedPost){.photo = true}));
        LTStoreRemoved(prefs, counts);
        expected = @{@"total": @2, @"words": @1, @"authors": @1, @"photos": @2};
        assert([[prefs dictionaryForKey:@"larptok.feed.removed"] isEqual:expected]);
    }
}
