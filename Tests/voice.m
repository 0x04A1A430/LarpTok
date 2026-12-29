#import "../Sources/Voice/Attachment.h"
#include <assert.h>

@interface LTVoicePageFixture : NSObject
@property(nonatomic, strong) id model, conversation;
@property(nonatomic, copy) NSString *itemID, *conversationID;
@end
@implementation LTVoicePageFixture
@end

int main(void) {
    @autoreleasepool {
        LTVoicePageFixture *page = [LTVoicePageFixture new], *content = [LTVoicePageFixture new];
        assert(!LTVoiceTarget(page, YES) && !LTVoiceTarget(page, NO));
        page.model = page.conversation = content;
        content.itemID = @"0";
        assert(!LTVoiceTarget(page, YES));
        content.itemID = @"post";
        content.conversationID = @"chat";
        NSString *chat = LTVoiceTarget(page, NO), *post = LTVoiceTarget(page, YES);
        assert([chat isEqual:@"chat"] && [post isEqual:@"post"]);
        assert(LTChatSessionMatches(@"a", chat, @"a", LTVoiceTarget(page, NO)));
        assert(!LTChatSessionMatches(@"a", post, @"b", LTVoiceTarget(page, YES)));
        content.itemID = @"another post";
        content.conversationID = @"another chat";
        assert(!LTChatSessionMatches(@"a", chat, @"a", LTVoiceTarget(page, NO)));
        assert(!LTChatSessionMatches(@"a", post, @"a", LTVoiceTarget(page, YES)));
        assert(!LTVoiceAcceptsAudio(nil));
        assert(!LTVoiceAcceptsAudio(@[@""]));
        assert(!LTVoiceAcceptsAudio(@[UTTypeData.identifier]));
        assert(!LTVoiceAcceptsAudio(@[UTTypeMP3.identifier]));
        assert(!LTVoiceAcceptsAudio(@[UTTypeFileURL.identifier]));
        assert(LTVoiceAcceptsAudio(@[UTTypeAudio.identifier]));
        assert((LTVoiceAcceptsAudio(@[UTTypeText.identifier, UTTypeMPEG4Audio.identifier])));
        assert(!LTVoiceAttachment(NSData.data));
        NSData *bytes = [@"voice fixture" dataUsingEncoding:NSUTF8StringEncoding];
        NSItemProvider *item = LTVoiceAttachment(bytes);
        assert([item.suggestedName isEqual:@"Voice.m4a"]);
        assert([item hasItemConformingToTypeIdentifier:UTTypeMPEG4Audio.identifier]);
        assert(![item hasItemConformingToTypeIdentifier:UTTypeText.identifier]);
        assert(![item hasItemConformingToTypeIdentifier:UTTypeFileURL.identifier]);
    }
}
