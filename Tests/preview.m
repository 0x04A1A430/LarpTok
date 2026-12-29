#import "../Sources/Profile/Preview.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        assert(!LTPreviewKey(nil) && !LTPreviewKey(@"0") && !LTPreviewKey(@42));
        assert(![LTPreviewKey(@"123") isEqual:LTPreviewKey(@"456")]);
        assert([LTPreviewAccountKey(@"123", @"123") isEqual:LTPreviewKey(@"123")]);
        assert(!LTPreviewAccountKey(@"123", @"456"));
        assert(!LTPreviewAccountKey(@"123", nil));
        assert(!LTPreviewAccountKey(nil, nil));
        assert(!LTPreviewAccountKey(@"0", @"0"));
        assert([LTPreviewFieldForTitle(@" FOLLOWING ") isEqual:@"followingCount"]);
        assert([LTPreviewFieldForTitle(@"Подписчики") isEqual:@"followerCount"]);
        assert([LTPreviewFieldForTitle(@"Лайки") isEqual:@"favoritedCount"]);
        assert([LTPreviewFieldForTitle(@"Подписки") isEqual:@"followingCount"]);
        assert([LTPreviewFieldForTitle(@"Followers") isEqual:@"followerCount"]);
        assert([LTPreviewFieldForTitle(@"Likes") isEqual:@"favoritedCount"]);
        assert(!LTPreviewFieldForTitle(@"Friends"));
        assert(!LTPreviewFieldForTitle(nil));
        assert(!LTPreviewNumber(@"") && !LTPreviewNumber(@"-1") && !LTPreviewNumber(@"3.5"));
        assert(!LTPreviewNumber(@"9223372036854775808"));
        assert(LTPreviewNumber(@"9223372036854775807").longLongValue == LLONG_MAX);
        assert([LTPreviewNumber(@"000") isEqual:@0]);
        assert([LTPreviewCountString(@0) isEqual:@"0"]);
        assert([LTPreviewCountString(@9999) isEqual:@"9999"]);
        assert([LTPreviewCountString(@10000) isEqual:@"10K"]);
        assert([LTPreviewCountString(@1234567) isEqual:@"1.2M"]);
        assert([LTPreviewCountString(@(LLONG_MAX)) isEqual:@"9.2Qi"]);
        NSMutableDictionary *draft = [@{@"followerCount": @0, @"followingCount": @250, @"favoritedCount": @1234} mutableCopy];
        assert([LTPreviewValue(draft, @"followingCount", @12) isEqual:@12]);
        draft[@"enabled"] = @YES;
        assert([LTPreviewValue(draft, @"followerCount", @12) isEqual:@0]);
        assert([LTPreviewValue(draft, @"followingCount", @12) isEqual:@250]);
        assert([LTPreviewValue(draft, @"favoritedCount", nil) isEqual:@1234]);
        [draft removeObjectForKey:@"favoritedCount"];
        assert([LTPreviewValue(draft, @"favoritedCount", @9) isEqual:@9]);
        draft[@"followerCount"] = @"invalid";
        assert(!LTPreviewValue(draft, @"followerCount", nil));
        assert(!LTPreviewValue(draft, @"followerCount", @(-1)));
        draft[@"enabled"] = @NO;
        assert([LTPreviewValue(draft, @"followingCount", @12) isEqual:@12]);
    }
}
