#import "../Sources/Appearance/FontRuns.h"
#include <assert.h>

@interface FontFactoryFixture : NSObject
@end
@implementation FontFactoryFixture
- (id)resolvedFont { return @"regular"; }
+ (id)tux_fontWithConfiguration:(id)config { return config; }
+ (id)tux_fontOfClass:(NSInteger)style weight:(NSInteger)weight { return @(style * 10 + weight); }
+ (id)tux_fontOfClass:(NSInteger)style weight:(NSInteger)weight scalingOption:(NSInteger)option {
    return @(style * 100 + weight * 10 + option);
}
+ (NSInteger)tux_oldFontOfClass:(NSInteger)style weight:(NSInteger)weight { return style + weight; }
@end

int main(void) {
    @autoreleasepool {
        assert(LTInstallFontFactories(FontFactoryFixture.class, FontFactoryFixture.class, ^id(id value) {
            return value ? [@"custom-" stringByAppendingString:[value description]] : nil;
        }));
        assert([[[FontFactoryFixture new] resolvedFont] isEqual:@"custom-regular"]);
        assert(![FontFactoryFixture tux_fontWithConfiguration:nil]);
        assert([[FontFactoryFixture tux_fontWithConfiguration:@"body"] isEqual:@"custom-body"]);
        assert([[FontFactoryFixture tux_fontOfClass:2 weight:3] isEqual:@"custom-23"]);
        assert([[FontFactoryFixture tux_fontOfClass:2 weight:3 scalingOption:4] isEqual:@"custom-234"]);
        assert([FontFactoryFixture tux_oldFontOfClass:2 weight:3] == 5);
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
        NSMutableAttributedString *split = [[NSMutableAttributedString alloc] initWithString:@"a1️⃣bxz"
            attributes:@{@"font": @"normal"}];
        [split addAttribute:@"link" value:@"keep" range:NSMakeRange(1, 1)];
        [split addAttribute:@"YYTextAttachment" value:@YES range:NSMakeRange(5, 1)];
        [split addAttribute:@"CTRunDelegate" value:@YES range:NSMakeRange(6, 1)];
        out = LTFontRuns(split, @"font", @"attachment", nil, ^id(id face) { (void)face; return @"custom"; });
        for (NSUInteger i = 0; i < split.length; i++) {
            NSString *expected = i == 0 || i == 4 ? @"custom" : @"normal";
            assert([[out attribute:@"font" atIndex:i effectiveRange:NULL] isEqual:expected]);
        }
        assert([[out attribute:@"link" atIndex:1 effectiveRange:NULL] isEqual:@"keep"]);
    }
}
