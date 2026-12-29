#import "../Sources/Feed/UploadDate.h"
#include <assert.h>
#include <math.h>

int main(void) {
    @autoreleasepool {
        NSDate *seconds = LTUploadDate(@1704067200);
        assert(seconds.timeIntervalSince1970 == 1704067200);
        assert([seconds isEqual:LTUploadDate(@1704067200000LL)]);
        assert(!LTUploadDate(nil) && !LTUploadDate(NSNull.null));
        assert(!LTUploadDate(@0) && !LTUploadDate(@(-1)));
        assert(!LTUploadDate(@(NAN)) && !LTUploadDate(@(INFINITY)));
        assert(!LTUploadDate(@4102444800LL) && !LTUploadDate(@4102444800000LL));
        assert(!LTUploadDate(@"1704067200junk") && !LTUploadLabel(nil, YES));
        NSString *small = [NSDateFormatter localizedStringFromDate:seconds
            dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterNoStyle];
        NSString *large = [NSDateFormatter localizedStringFromDate:seconds
            dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle];
        assert([LTUploadLabel(seconds, YES) isEqual:small]);
        assert([LTUploadLabel(seconds, NO) isEqual:large]);
    }
}
