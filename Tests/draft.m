#import "../Sources/Post/Draft.h"
#include <assert.h>

@interface DraftFixture : NSObject
@property(nonatomic, copy) NSData *duetSourceAwemeJSON;
@property(nonatomic, copy) NSString *stitchSourceItemID, *publishTaskId;
@property(nonatomic, copy) NSURL *uploadMediaURL, *watermarkVideoURL;
@end
@implementation DraftFixture @end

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
        assert(!LTDraftSnapshot(nil));
        NSURL *original = [NSURL fileURLWithPath:file];
        assert(LTDraftSingleClip(@{@"clips":@[original]}) == original);
        assert(!LTDraftSingleClip(@{@"clips":@[original, original]}));
        assert(!LTDraftSingleClip(@{@"clips":@[original], @"render":original}));
        assert(!LTDraftSingleClip(@{@"clips":@[[NSURL fileURLWithPath:@"/photo.heic"]]}));
        assert(LTDraftSingleClip(@{@"videoFile":original, @"clips":@[]}) == original);
        assert(!LTDraftSingleClip(@{@"videoFile":original, @"render":original}));
        assert(!LTDraftSingleClip(@{@"videoFile":original, @"clips":@[original, original]}));
        assert(!LTDraftSingleClip(@{@"videoFile":NSNull.null}));
        NSURL *voice = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"voice.M4A"]];
        assert(LTDraftAudio(voice) && !LTDraftVideo(voice) && !LTDraftImage(voice));
        assert(LTDraftFile(home, folder, voice.path));
        assert(!LTDraftFile(home, folder, [folder stringByAppendingPathComponent:@"../other/voice.M4A"]));
        assert(LTDraftImage([NSURL fileURLWithPath:@"/cover.JPG"]) && !LTDraftAudio(original));
        NSDictionary *timeline = @{@"clips":@[original, original], @"ranges":@[@[@1, @3], @[@2, @5]]};
        NSDictionary *full = LTDraftFullTimeline(timeline);
        assert([full[@"clips"] isEqual:timeline[@"clips"]]);
        assert([timeline[@"ranges"] count] == 2 && ![full[@"ranges"] count]);
        assert(LTDraftFullTimeline(full) == full);
        DraftFixture *draft = [DraftFixture new];
        assert(!LTDraftRemix(draft));
        draft.duetSourceAwemeJSON = [@"{}" dataUsingEncoding:NSUTF8StringEncoding];
        assert(LTDraftRemix(draft));
        draft.duetSourceAwemeJSON = nil;
        draft.stitchSourceItemID = @"123";
        assert(LTDraftRemix(draft));
        assert(!LTDraftRanges(nil, 1));
        NSData *data = [NSJSONSerialization dataWithJSONObject:@[@{@"startSeconds":@0.25, @"durationSeconds":@2}]
            options:0 error:NULL];
        assert(!LTDraftRanges(data, 2));
        NSArray *cuts = LTDraftRanges(data, 1);
        assert(cuts.count == 1 && [cuts[0][0] doubleValue] == 0.25 && [cuts[0][1] doubleValue] == 2);
        for (id part in @[@{@"startSeconds":@(-1), @"durationSeconds":@1},
                          @{@"startSeconds":@NO, @"durationSeconds":@1},
                          @{@"startSeconds":@1, @"durationSeconds":@YES},
                          @{@"startSeconds":@1, @"durationSeconds":@0},
                          @{@"startSeconds":@1, @"durationSeconds":@"3"}, NSNull.null]) {
            NSData *invalid = [NSJSONSerialization dataWithJSONObject:@[part] options:0 error:NULL];
            assert(!LTDraftRanges(invalid, 1));
        }
        assert(LTDraftVideo([NSURL fileURLWithPath:file]));
        assert(!LTDraftVideo([NSURL fileURLWithPath:@"/photo.heic"]));
        draft.publishTaskId = @"a";
        draft.uploadMediaURL = [NSURL fileURLWithPath:file];
        assert(!LTDraftProduct(draft, @"b", folder));
        assert(!LTDraftProduct(draft, @"a", folder));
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
