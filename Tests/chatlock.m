#import "../Sources/Privacy/ChatAccess.h"
#include <assert.h>

@interface ChatFixture : NSObject
@property(nonatomic, copy) NSString *conversationID;
@property(nonatomic, copy) NSSet *polymericCids, *reshowCids;
@property(nonatomic) _Bool visible;
@end
@implementation ChatFixture
- (id)conversation { return self; }
- (id)chatModel { return self; }
- (NSString *)displayText { return @"preview"; }
- (NSString *)displayTextWithEmojiIDToken { return @"emoji"; }
- (NSString *)innerAppPushDisplayText { return @"banner"; }
- (NSString *)innerAppPushDisplayTextWithEmojiIDToken { return @"bannerEmoji"; }
- (NSString *)innerPushDistinguishPreviewText { return @"custom"; }
- (_Bool)shouldShowCustomPushPreviewText { return self.visible; }
- (_Bool)needShowContent { return self.visible; }
- (id)message { assert(0); return nil; }
@end

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        ChatFixture *item = [ChatFixture new];
        item.visible = 1;
        assert(!LTChatSessionKey(nil, @"b") && !LTChatSessionKey(@"uid", nil));
        assert(!LTChatSessionMatches(nil, @"a", nil, @"a"));
        assert(!LTChatSessionMatches(@"uid", @"a", @"other", @"a"));
        assert(!LTChatSessionMatches(@"uid", @"a", @"uid", @"b"));
        assert(LTChatSessionMatches(@"uid", @"a", @"uid", @"a"));
        assert(![LTChatSessionKey(@"uid", @"b") isEqual:LTChatSessionKey(@"other", @"b")]);
        assert(![LTChatSessionKey(@"uid", @"b") isEqual:LTChatSessionKey(@"uid", @"a")]);
        assert(!LTMaskChatText(NSObject.class, prefs));
        assert(LTMaskChatText(ChatFixture.class, prefs));
        assert([item.displayText isEqual:@"preview"]);
        assert(!LTMaskChatPreview(NSObject.class, prefs));
        assert(LTMaskChatPreview(ChatFixture.class, prefs));
        assert(!LTNeedsChatLock(nil, nil) && [item needShowContent]);
        NSDictionary *all = @{@"enabled": @YES, @"discreet": @YES};
        assert(LTNeedsChatLock(all, @"b") && LTNeedsChatLock(all, nil));
        [prefs setObject:all forKey:LTChatKey];
        assert(![item needShowContent]);
        NSDictionary *selected = @{@"enabled": @YES, @"selected": @YES, @"entries": @[@"a"], @"discreet": @YES};
        [prefs setObject:selected forKey:LTChatKey];
        assert(!LTMaskLocalChat(all, @{}, @"activity"));
        assert(!LTMaskLocalChat(nil, @{@"conversation_id": @"a"}, @"a"));
        assert(!LTMaskLocalChat(@{@"enabled": @YES}, @{@"conversationID": @"a"}, @"a"));
        assert(LTMaskLocalChat(selected, @{}, @"a"));
        assert(LTMaskLocalChat(all, @{@"conversationId": @12}, @""));
        assert(LTMaskLocalChat(selected, @{@"data": @{@"conversation_id": @"a"}}, @"b"));
        assert(LTMaskLocalChat(selected, @{@"extra": @{@"conversationID": @"a"}}, nil));
        assert(!LTMaskLocalChat(selected, @{@"extra": @"other", @"conversationID": @"b"}, nil));
        assert(LTMaskLocalChat(selected, @{@"conversationID": NSNull.null}, nil));
        assert(LTNeedsChatLock(selected, nil) && ![item needShowContent]);
        item.conversationID = @"a";
        assert([LTChatID(item) isEqual:@"a"] && ![item needShowContent]);
        assert([item.displayText isEqual:@"Новое сообщение"]);
        assert(!item.shouldShowCustomPushPreviewText && !item.innerPushDistinguishPreviewText);
        [prefs setObject:@{@"enabled": @YES, @"discreet": @NO} forKey:LTChatKey];
        assert(item.shouldShowCustomPushPreviewText && [item.innerPushDistinguishPreviewText isEqual:@"custom"]);
        [prefs setObject:selected forKey:LTChatKey];
        assert(!item.shouldShowCustomPushPreviewText && !item.innerPushDistinguishPreviewText);
        [prefs setObject:@"en" forKey:@"larptok.selected_language"];
        assert([item.innerAppPushDisplayText isEqual:@"New message"]);
        assert([item.innerAppPushDisplayTextWithEmojiIDToken isEqual:@"New message"]);
        assert([item.displayTextWithEmojiIDToken isEqual:@"New message"]);
        item.conversationID = @"b";
        assert(!LTNeedsChatLock(selected, LTChatID(item)) && [item needShowContent]);
        assert([item.displayText isEqual:@"preview"] && [item.innerAppPushDisplayText isEqual:@"banner"]);
        assert(item.shouldShowCustomPushPreviewText && [item.innerPushDistinguishPreviewText isEqual:@"custom"]);
        item.polymericCids = [NSSet setWithObjects:@"b", @"a", nil];
        assert(![item needShowContent]);
        item.polymericCids = nil;
        item.reshowCids = [NSSet setWithObject:@"a"];
        assert(![item needShowContent]);
        item.reshowCids = [NSSet setWithObject:@"b"];
        assert([item needShowContent]);
        item.visible = 0;
        assert(!item.shouldShowCustomPushPreviewText);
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
        [prefs removeObjectForKey:@"larptok.selected_language"];
        [prefs removeObjectForKey:LTChatKey];
    }
}
