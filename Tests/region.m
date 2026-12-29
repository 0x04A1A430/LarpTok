#import "../Sources/Region.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        assert([LTRegionFlag(@"by") isEqual:@"🇧🇾"]);
        assert([LTRegionFlag(@"US") isEqual:@"🇺🇸"]);
        assert(!LTRegionFlag(nil) && !LTRegionFlag(@42) && !LTRegionFlag(@"ZZ"));
        assert(!LTRegionFlag(@"RUS") && !LTRegionFlag(@"1A") && !LTRegionFlag(@"ЬУ"));
        NSAttributedString *source = [[NSAttributedString alloc] initWithString:@"Автор" attributes:@{@"test": @1}];
        assert(LTFeedName(source, nil, nil) == source);
        assert(LTFeedName(source, NSNull.null, @"ZZ") == source);
        NSAttributedString *flagged = LTFeedName(source, nil, @"by");
        assert([flagged.string isEqual:@"Автор 🇧🇾"]);
        assert([[flagged attribute:@"test" atIndex:0 effectiveRange:NULL] isEqual:@1]);
        assert([LTFeedName(flagged, nil, @"BY").string isEqual:flagged.string]);
        assert([LTFeedName(source, @"name", @"by").string isEqual:@"@name 🇧🇾"]);
        assert([LTFeedName(source, @"@name", nil).string isEqual:@"@name"]);
        assert([source.string isEqual:@"Автор"]);
    }
}
