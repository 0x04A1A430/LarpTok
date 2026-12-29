#import "../Sources/Post/Draft.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSString *home = NSHomeDirectory();
        NSString *folder = [home stringByAppendingPathComponent:@"Drafts/a"];
        NSString *file = [folder stringByAppendingPathComponent:@"clip.MOV"];
        assert([LTDraftFile(home, folder, file) isEqual:file.stringByResolvingSymlinksInPath]);
        assert(!LTDraftFile(home, folder, [folder stringByAppendingString:@"b/clip.mp4"]));
        assert(!LTDraftFile(home, folder, [folder stringByAppendingPathComponent:@"../b/clip.mp4"]));
        assert(!LTDraftFile(home, folder, [folder stringByAppendingPathComponent:@"data.plist"]));
        assert(!LTDraftFile(home, folder, @"clip.mp4"));
        assert(!LTDraftFile(home, nil, file));
        assert(!LTDraftURL(nil));
    }
}
