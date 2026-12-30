#import "../Sources/Feed/UploadDate.h"
#import "../Sources/Feed/Author.h"
#include <assert.h>
#include <math.h>

@interface LTTestAuthor : NSObject
@property(nonatomic, strong) id authorLabel, nameLabel, uniqueIDForShow, mentionUniqueID, tiktokDisplayID;
@end
@implementation LTTestAuthor
@end

static void checkAuthor(void) {
    double edge = LTAuthorRightEdge(316, 12, 20, 187, 10, 21); // Photo chip
    assert(edge == 182 && LTAuthorRightEdge(edge, 12, 20, 40, 35, 18) == edge);
    LTAuthorLayout row = LTAuthorFit(edge - 12, 121, 34);
    assert(row.nameWidth == 122 && row.showTime);
    row = LTAuthorFit(edge - 12, 162, 34);
    assert(row.nameWidth == 163 && !row.showTime);
    row = LTAuthorFit(edge - 12, 220, 34);
    assert(row.nameWidth == 170 && !row.showTime);
    assert(!LTAuthorFit(0, 100, 14).nameWidth && !LTAuthorFit(NAN, 1, 1).nameWidth);
    assert(!LTAuthorFit(180, 90, 0).showTime);
    assert(LTPhotoNeedsLine(38, 300, 128, 34));
    assert(LTPhotoNeedsLine(160, 300, 128, 34));
    assert(!LTPhotoNeedsLine(164, 300, 128, 34));
    assert(!LTPhotoNeedsLine(120, 120, 220, 34));
    assert(!LTPhotoNeedsLine(150, 300, 128, 0));
    LTTestAuthor *button = [LTTestAuthor new], *container = [LTTestAuthor new];
    button.authorLabel = container;
    assert(LTAuthorTextLabel(button) == container);
    container.nameLabel = [NSObject new];
    assert(LTAuthorTextLabel(button) == container.nameLabel);
    LTTestAuthor *user = [LTTestAuthor new];
    assert(!LTAuthorHandle(user));
    user.tiktokDisplayID = @"@third";
    user.mentionUniqueID = @"second";
    user.uniqueIDForShow = @"  @first.name  ";
    assert([LTAuthorHandle(user) isEqual:@"first.name"]);
    user.uniqueIDForShow = @"Full Name";
    assert([LTAuthorHandle(user) isEqual:@"second"]);
    user.mentionUniqueID = NSNull.null;
    assert([LTAuthorHandle(user) isEqual:@"third"]);
    user.tiktokDisplayID = @"@";
    assert(!LTAuthorHandle(user));
}

int main(void) {
    @autoreleasepool {
        checkAuthor();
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
        NSTimeZone *utc = [NSTimeZone timeZoneForSecondsFromGMT:0];
        NSTimeZone *west = [NSTimeZone timeZoneForSecondsFromGMT:-3600];
        NSTimeInterval next = 0;
        assert(!LTFeedTimestamp(nil, seconds, utc, &next) && !next);
        assert([LTFeedTimestamp(seconds, seconds, utc, &next) isEqual:@"<1m"] && next == 60);
        assert([LTFeedTimestamp(seconds, [seconds dateByAddingTimeInterval:3599], utc, &next) isEqual:@"59m"] && next == 1);
        assert([LTFeedTimestamp(seconds, [seconds dateByAddingTimeInterval:3600], utc, &next) isEqual:@"1h"] && next == 3600);
        assert([LTFeedTimestamp(seconds, [seconds dateByAddingTimeInterval:25200], utc, &next) isEqual:@"7h"] && next == 3600);
        assert([LTFeedTimestamp(seconds, [seconds dateByAddingTimeInterval:86399], utc, &next) isEqual:@"23h"] && next == 1);
        assert([LTFeedTimestamp(seconds, [seconds dateByAddingTimeInterval:86400], utc, &next) isEqual:@"1d"] && next == 86400);
        assert([LTFeedTimestamp(seconds, [seconds dateByAddingTimeInterval:604799], utc, &next) isEqual:@"6d"] && next == 1);
        assert([LTFeedTimestamp(seconds, [seconds dateByAddingTimeInterval:604800], utc, &next) isEqual:@"7d"] && next == 1);
        NSDate *later = [seconds dateByAddingTimeInterval:604801];
        assert([LTFeedTimestamp(seconds, later, utc, &next) isEqual:@"01.01"] && !next);
        assert([LTFeedTimestamp(seconds, later, west, NULL) isEqual:@"31.12.2023"]);
        assert(!LTFeedTimestamp(later, seconds, utc, NULL));
    }
}
