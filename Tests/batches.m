#import "../Sources/Chat/Batches.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        assert(LTStartPhotoGroup(0) && !LTStartPhotoGroup(1) && !LTStartPhotoGroup(8) && LTStartPhotoGroup(9));
        NSUInteger groups = 0, photos = 0;
        for (NSUInteger n = 1; n <= 300; n++) {
            if (LTStartPhotoGroup(photos)) {
                groups++;
                photos = 0;
            }
            photos++;
            assert(photos <= 9 && groups == (n + 8) / 9);
        }
        assert(!LTVideoParts(NAN) && !LTVideoParts(INFINITY) && !LTVideoParts(0));
        assert(!LTVideoParts(-1) && LTVideoParts(86400) > 0 && !LTVideoParts(86400.01));
        assert(LTVideoParts(60) == 1 && LTVideoParts(60.01) == 2 && LTVideoParts(180) == 4);
        for (int i = 1; i < 86400; i++) assert(i / (double)LTVideoParts(i) <= 60);
    }
}
