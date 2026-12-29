#import "../Sources/Chat/Receipts.h"
#include <assert.h>

@interface ReadFixture : NSObject
@property(nonatomic, copy) NSString *conversationID;
@property(nonatomic) _Bool sendFromMe, isSentSuccessfully, recalled;
@property(nonatomic) double createTimeInterval;
@end
@implementation ReadFixture
@end

int main(void) {
    @autoreleasepool {
        assert(!LTReadKey(@"0") && !LTReadKey(nil));
        assert(![LTReadKey(@"account1") isEqual:LTReadKey(@"account2")]);
        NSDictionary *settings = @{@"default": @1, @"rules": @{@"a": @0, @"b": @2}};
        assert(LTReadMode(nil, @"a") == LTReadDefault);
        assert(LTReadMode(settings, @"a") == LTReadDefault);
        assert(LTReadMode(settings, @"b") == LTReadOnReply);
        assert(LTReadMode(settings, @"c") == LTReadDefer);
        assert(LTReadMode(@{@"default": @9}, nil) == LTReadDefault);
        ReadFixture *message = [ReadFixture new];
        message.conversationID = @"b";
        message.createTimeInterval = 1700000000000;
        message.sendFromMe = 1;
        assert(LTRecentOutgoing(message, @"b", 1700000000));
        assert(!LTRecentOutgoing(message, @"b", NAN));
        assert(!LTRecentOutgoing(message, @"b", 1699999997));
        assert(!LTSuccessfulReply(message, @"b", 1700000000));
        message.isSentSuccessfully = 1;
        assert(LTSuccessfulReply(message, @"b", 1700000000));
        assert(!LTSuccessfulReply(message, @"a", 1700000000));
        assert(!LTSuccessfulReply(message, @"b", 1700000031));
        message.recalled = 1;
        assert(!LTRecentOutgoing(message, @"b", 1700000000));
        assert(!LTSuccessfulReply(message, @"b", 1700000000));
        message.recalled = 0;
        message.sendFromMe = 0;
        assert(!LTRecentOutgoing(message, @"b", 1700000000));
        assert(!LTSuccessfulReply(message, @"b", 1700000000));
    }
}
