#import "../Sources/Appearance/FontRuns.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSString *text = @"А👩‍💻1️⃣\uE000\U000F0001\uFFFCБx";
        NSMutableAttributedString *input = [[NSMutableAttributedString alloc] initWithString:text
            attributes:@{@"font": @"normal", @"link": @"ok"}];
        [input addAttribute:@"font" value:@"bold" range:[text rangeOfString:@"Б"]];
        [input addAttribute:@"attachment" value:@YES range:[text rangeOfString:@"x"]];
        NSAttributedString *out = LTFontRuns(input, @"font", @"attachment", nil,
            ^id(id face) { return [@"new-" stringByAppendingString:face]; });
        assert([out.string isEqual:text]);
        for (NSUInteger i = 0; i < text.length; i++) {
            NSString *expected = !i ? @"new-normal" : i == text.length - 2 ? @"new-bold" : @"normal";
            assert([[out attribute:@"font" atIndex:i effectiveRange:NULL] isEqual:expected]);
            assert([[out attribute:@"link" atIndex:i effectiveRange:NULL] isEqual:@"ok"]);
        }
        assert([[input attribute:@"font" atIndex:0 effectiveRange:NULL] isEqual:@"normal"]);
        assert(LTFontRuns(input, @"font", @"attachment", nil, ^id(id face) { return face; }) == input);
        NSAttributedString *bare = [[NSAttributedString alloc] initWithString:@"Привет"];
        out = LTFontRuns(bare, @"font", @"attachment", @"default", ^id(id face) {
            return [face isEqual:@"default"] ? @"regular" : nil;
        });
        assert([[out attribute:@"font" atIndex:5 effectiveRange:NULL] isEqual:@"regular"]);
    }
}
