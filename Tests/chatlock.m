#import "../Sources/Privacy/ChatAccess.h"
#include <assert.h>

@interface ChatFixture : NSObject
@property(nonatomic, copy) NSString *conversationID;
@property(nonatomic) _Bool visible;
@end
@implementation ChatFixture
- (id)conversation { return self; }
- (id)chatModel { return self; }
- (_Bool)needShowContent { return self.visible; }
- (id)message { assert(0); return nil; }
@end

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        ChatFixture *item = [ChatFixture new];
        item.visible = 1;
        assert(!LTMaskChatPreview(NSObject.class, prefs));
        assert(LTMaskChatPreview(ChatFixture.class, prefs));
        assert(!LTNeedsChatLock(nil, nil) && [item needShowContent]);
        NSDictionary *all = @{@"enabled": @YES, @"discreet": @YES};
        assert(LTNeedsChatLock(all, @"b") && LTNeedsChatLock(all, nil));
        [prefs setObject:all forKey:LTChatKey];
        assert(![item needShowContent]);
        NSDictionary *selected = @{@"enabled": @YES, @"selected": @YES, @"entries": @[@"a"], @"discreet": @YES};
        [prefs setObject:selected forKey:LTChatKey];
        assert(LTNeedsChatLock(selected, nil) && ![item needShowContent]);
        item.conversationID = @"a";
        assert([LTChatID(item) isEqual:@"a"] && ![item needShowContent]);
        item.conversationID = @"b";
        assert(!LTNeedsChatLock(selected, LTChatID(item)) && [item needShowContent]);
        item.visible = 0;
        assert(![item needShowContent]);
        [prefs setObject:@{@"enabled": @YES} forKey:LTChatKey];
        assert(![item needShowContent]);
        item.visible = 1;
        assert([item needShowContent]);
        assert(LTChatDelay(@{@"delay": @10}) == 0);
        assert(LTChatDelay(@{@"delay": @60}) == 60);
        assert(!LTChatGraceValid(nil, 42, 60));
        assert(!LTChatGraceValid(@10, 9, 60));
        assert(!LTChatGraceValid(@10, 10, 0));
        assert(LTChatGraceValid(@10, 69, 60));
        assert(!LTChatGraceValid(@10, 70, 60));
        assert(LTChatGraceValid(@10, 309, 300));
        assert(!LTChatGraceValid(@10, 310, 300));
    }
}
