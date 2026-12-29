#import "../Sources/Voice/Attachment.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        assert(!LTVoiceAcceptsAudio(nil));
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
