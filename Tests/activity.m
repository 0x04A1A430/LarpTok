#import "../Sources/Chat/Activity.h"
#include <assert.h>

@interface ActivityFixture : NSObject
@property(nonatomic) _Bool isOnline, hasStatus;
@property(nonatomic, strong) NSDate *activeTime;
@end

@implementation ActivityFixture
- (NSString *)activeTimeString { return @"2h"; }
- (NSString *)activeTimeStringForChatWithLastestMessageTimestamp:(double)value {
    return value == 42 ? @"ago" : nil;
}
@end

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        assert(!LTInstallActivityLabelsForClass(Nil, prefs));
        assert(LTInstallActivityLabelsForClass(ActivityFixture.class, prefs));
        ActivityFixture *item = [ActivityFixture new];
        item.activeTime = [NSDate dateWithTimeIntervalSince1970:1700000000];
        item.hasStatus = 1;
        assert([[item activeTimeString] isEqual:@"2h"]);
        [prefs setBool:YES forKey:@"larptok.chat.fullLastSeen"];
        NSString *label = LTUploadLabel(item.activeTime, NO);
        assert([[item activeTimeString] isEqual:label]);
        assert([[item activeTimeStringForChatWithLastestMessageTimestamp:42] isEqual:label]);
        assert(![item activeTimeStringForChatWithLastestMessageTimestamp:0]);
        item.isOnline = 1;
        assert([[item activeTimeString] isEqual:@"2h"]);
        item.isOnline = 0;
        item.hasStatus = 0;
        assert([[item activeTimeString] isEqual:@"2h"]);
        item.hasStatus = 1;
        [prefs setBool:YES forKey:@"larptok.chat.status"];
        assert([[item activeTimeString] isEqual:@"2h"]);
        [prefs setBool:NO forKey:@"larptok.chat.status"];
        item.activeTime = NSDate.distantFuture;
        assert([[item activeTimeString] isEqual:@"2h"]);
        item.activeTime = nil;
        assert([[item activeTimeString] isEqual:@"2h"]);
    }
}
