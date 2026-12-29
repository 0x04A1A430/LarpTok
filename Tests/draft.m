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
        assert(!LTDraftURLs(nil).count);
        assert([LTDraftPath([NSURL fileURLWithPath:file]) isEqual:file]);
        assert([LTDraftPath(@"file:///clip%20name.mov") isEqual:@"/clip name.mov"]);
        assert(!LTDraftPath(@"file://remote/clip.mov"));
        assert(!LTDraftPath(@"https://example.invalid/clip.mov"));
        assert(!LTDraftPath(@"../clip.mov"));
        assert(!LTDraftPath(NSNull.null));
        assert(LTDraftFile(home, folder, [folder stringByAppendingPathComponent:@"photo.HEIC"]));
        assert(!LTDraftFile(home, folder, [folder stringByAppendingPathComponent:@"photo.HEIC.plist"]));
    }
}
