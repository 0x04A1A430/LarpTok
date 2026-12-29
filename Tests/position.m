#import "../Sources/Player/PhotoPosition.h"
#include <assert.h>

@interface SlidePost : NSObject
@property(nonatomic) _Bool isPhotoClip, isAds;
@property(nonatomic, copy) NSArray *photos;
@end
@implementation SlidePost
- (id)photoAlbum { return self; }
@end

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        SlidePost *post = [SlidePost new];
        post.photos = @[@1, @2, @3];
        assert(LTSlideCount(post) == 0);
        post.isPhotoClip = 1;
        assert(LTSlideCount(post) == 3);
        post.isAds = 1;
        assert(LTSlideCount(post) == 0);
        LTRememberSlide(prefs, @"a", 3, 2);
        assert(LTInitialSlide(prefs, @"a", 3, 0) == 2);
        assert(LTInitialSlide(prefs, @"a", 3, 1) == 1);
        assert(LTInitialSlide(prefs, @"a", 3, -1) == -1);
        assert(LTInitialSlide(prefs, @"a", 2, 0) == 0);
        assert(LTInitialSlide(prefs, @"b", 3, 0) == 0);
        LTRememberSlide(prefs, @"a", 3, 3);
        assert(LTInitialSlide(prefs, @"a", 3, 0) == 2);
        LTRememberSlide(prefs, @"a", 3, 0);
        assert(LTInitialSlide(prefs, @"a", 3, 0) == 0);
        [prefs setObject:@[NSUUID.UUID.UUIDString, @{@"id": @"a", @"index": @"x"}] forKey:LTPositionsKey];
        assert(LTInitialSlide(prefs, @"a", 3, 0) == 0);
        for (NSInteger i = 0; i <= 100; ++i) LTRememberSlide(prefs, @(i).stringValue, 3, 1);
        LTRememberSlide(prefs, @"100", 3, 2);
        assert([prefs arrayForKey:LTPositionsKey].count == 100);
        assert(LTInitialSlide(prefs, @"0", 3, 0) == 0);
        assert(LTInitialSlide(prefs, @"1", 3, 0) == 1);
        assert(LTInitialSlide(prefs, @"100", 3, 0) == 2);
    }
}
