#import "../Sources/Feed/Warnings.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        assert(!LTHideNotice(nil, YES, YES, YES));
        assert(!LTHideNotice(NSNull.null, YES, YES, YES));
        assert(!LTHideNotice(@"Inappropriate content", NO, NO, YES));
        assert(LTHideNotice(@"Sensitive Content", NO, YES, NO));
        assert(LTHideNotice(@"Неприемлемый контент", NO, YES, NO));
        assert(!LTHideNotice(@"Обычная подпись", NO, YES, YES));
        assert(LTHideNotice(@"Обычная подпись", YES, NO, NO));
        assert(LTHideNotice(@"Действия выполнены профессионалами.", NO, NO, YES));
        assert(LTHideNotice(@"Performed by trained professionals", NO, NO, YES));
        assert(!LTHideNotice(@"Dangerous actions", NO, NO, NO));
    }
}
