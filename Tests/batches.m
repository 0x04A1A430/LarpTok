#import "../Sources/Chat/Batches.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        assert(!LTPhotoGroups(0) && LTPhotoGroups(9) == 1 && LTPhotoGroups(10) == 2);
        for (NSUInteger n = 0; n < 300; n++) {
            NSUInteger offset = 0;
            for (NSUInteger i = 0; i < LTPhotoGroups(n); i++) {
                NSRange r = LTPhotoGroup(n, i);
                assert(r.location == offset && r.length > 0 && r.length <= 9);
                offset = NSMaxRange(r);
            }
            assert(offset == n && !LTPhotoGroup(n, LTPhotoGroups(n)).length);
        }
        assert(!LTVideoParts(NAN) && !LTVideoParts(INFINITY) && !LTVideoParts(0));
        assert(LTVideoParts(60) == 1 && LTVideoParts(60.01) == 2 && LTVideoParts(180) == 4);
        for (int i = 1; i < 86400; i++) assert(i / (double)LTVideoParts(i) <= 60);
    }
}
