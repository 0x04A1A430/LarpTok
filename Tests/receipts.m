#import "../Sources/Chat/Receipts.h"
#include <assert.h>

@interface ReadFixture : NSObject
@property(nonatomic, copy) NSString *conversationID;
@property(nonatomic, copy) NSString *messageID, *queryClientMessageID;
@property(nonatomic, strong) ReadFixture *row, *child;
@property(nonatomic) _Bool sendFromMe, isSentSuccessfully, recalled;
@property(nonatomic) double createTimeInterval;
@end
@implementation ReadFixture
- (id)rowMessageRepresentingMessageID:(NSString *)identifier {
    return [identifier isEqual:@"local"] ? self.row : nil;
}
- (id)representedMessageWithID:(NSString *)identifier {
    return [identifier isEqual:@"local"] ? self.child : nil;
}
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
        ReadFixture *list = [ReadFixture new];
        list.row = [ReadFixture new];
        list.row.child = message;
        message.messageID = @"server";
        message.queryClientMessageID = @"local";
        assert(!LTReplyIdentifier(@"0") && !LTReplyIdentifier(@123));
        assert(LTReplyInList(list, @"temp", @"local", @"b") == message);
        assert(!LTReplyInList(list, @"temp", @"local", @"other"));
        assert(!LTReplyInList(list, @"other", @"missing", @"b"));
        message.queryClientMessageID = @"other";
        assert(!LTReplyInList(list, @"local", @"local", @"b"));
        list.row = message;
        message.queryClientMessageID = nil;
        message.messageID = @"local";
        assert(LTReplyInList(list, @"local", nil, @"b") == message);
        assert(!LTReplyInList(nil, @"local", nil, @"b"));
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
