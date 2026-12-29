#import "../Sources/Post/PostContext.h"
#import "../Sources/Post/VideoSource.h"
#include <assert.h>

@interface TestModel : NSObject
@property(nonatomic) _Bool allowDownloadWithoutWatermark, shouldAddCreatorTTSWatermarkWhenDownloading;
@property(nonatomic) _Bool disableDownload, preventDownload;
@property(nonatomic, strong) TestModel *video, *downloadNoWatermarkURL, *originPhotoURL, *h264URL;
@property(nonatomic, strong) NSArray *URLList, *bitrateModels, *originURLList;
@property(nonatomic, strong) NSNumber *width, *height, *bitrate;
@property(nonatomic) double imageWidth, imageHeight;
@property(nonatomic, copy) NSString *gearName, *recTitle, *recBody, *desc;
@property(nonatomic, strong) TestModel *playURL, *playAddr, *aweme, *recReason, *recReasonTag;
@property(nonatomic, weak) TestModel *sharePanel;
@property(nonatomic, strong) id currentDisplayingAweme, currentAweme, currentPlayingAweme, awemeModel;
@property(nonatomic, strong) NSOrderedSet *extensionSet;
@end

@implementation TestModel
- (id)context { return self; }
@end

static TestModel *variant(NSString *url, NSInteger size, NSInteger bitrate) {
    TestModel *item = [TestModel new];
    item.bitrate = @(bitrate);
    item.playAddr = [TestModel new];
    item.playAddr.imageWidth = size;
    item.playAddr.imageHeight = size * 2;
    item.playAddr.URLList = @[NSNull.null, url];
    return item;
}

int main(void) {
    @autoreleasepool {
        TestModel *video = [TestModel new];
        TestModel *post = [TestModel new];
        TestModel *page = [TestModel new];
        assert(!LTDisplayedPost(page, TestModel.class));
        page.awemeModel = post;
        assert(LTDisplayedPost(page, TestModel.class) == post);
        page.currentPlayingAweme = video;
        page.currentAweme = post;
        assert(LTDisplayedPost(page, TestModel.class) == post);
        page.currentDisplayingAweme = video;
        assert(LTDisplayedPost(page, TestModel.class) == video);
        page.currentDisplayingAweme = NSNull.null;
        assert(LTDisplayedPost(page, TestModel.class) == post);
        page.currentAweme = nil;
        assert(LTDisplayedPost(page, TestModel.class) == video);
        post.video = video;
        video.downloadNoWatermarkURL = variant(@"https://example.invalid/original", 720, 1).playAddr;
        assert(!LTOriginalMedia(post, nil));
        assert(!LTOriginalVideoURLs(post).count);
        post.allowDownloadWithoutWatermark = 1;
        assert([LTOriginalMedia(post, nil).lastPathComponent isEqual:@"original"]);
        assert(LTOriginalVideoResolution(post) == 720);
        post.preventDownload = 1;
        assert(!LTOriginalMedia(post, nil) && !LTOriginalVideoResolution(post));
        post.preventDownload = 0;
        post.disableDownload = 1;
        assert(!LTOriginalMedia(post, nil));
        post.disableDownload = 0;
        video.downloadNoWatermarkURL.URLList = @[];
        video.downloadNoWatermarkURL.originURLList = @[@"file:///clip", @"https://example.invalid/backup"];
        assert([LTOriginalMedia(post, nil).lastPathComponent isEqual:@"backup"]);
        TestModel *photo = [TestModel new];
        assert(!LTOriginalMedia(post, photo));
        photo.originPhotoURL = variant(@"https://example.invalid/picture", 0, 0).playAddr;
        assert([LTOriginalMedia(post, photo).lastPathComponent isEqual:@"picture"]);
        post.shouldAddCreatorTTSWatermarkWhenDownloading = 1;
        assert(!LTOriginalMedia(post, nil));
        NSInteger resolution = -1;
        assert(!LTHDVideo(video, &resolution) && resolution == 0);
        TestModel *sd = variant(@"https://example.invalid/sd", 540, 8000);
        sd.gearName = @"1080p";
        video.bitrateModels = @[sd, NSNull.null, variant(@"file:///private", 2160, 1000)];
        assert(!LTHDVideo(video, &resolution));
        assert([LTStandardVideoURLs(video).firstObject.lastPathComponent isEqual:@"sd"]);
        video.h264URL = [TestModel new];
        video.h264URL.originURLList = @[@"file:///clip", @"https://example.invalid/alt"];
        assert([LTMediaURL(video.h264URL).lastPathComponent isEqual:@"alt"]);
        assert([LTStandardVideoURLs(video).firstObject.lastPathComponent isEqual:@"alt"]);
        video.h264URL = nil;
        TestModel *high = variant(@"https://example.invalid/high", 1080, 2000);
        TestModel *fast = variant(@"https://example.invalid/fast", 1080, 3000);
        TestModel *medium = variant(@"https://example.invalid/medium", 720, 6000);
        video.bitrateModels = @[sd, high, fast, medium];
        assert([LTHDVideo(video, &resolution).lastPathComponent isEqual:@"fast"] && resolution == 1080);
        fast.playAddr.originURLList = @[@"https://example.invalid/fast", @"https://example.invalid/fast2",
                                      @"http://example.invalid/insecure"];
        NSDictionary *choices = LTHDChoices(video);
        assert(choices.count == 2);
        NSArray *fullHD = choices[@1080];
        assert(fullHD.count == 3 && [[fullHD[0] lastPathComponent] isEqual:@"fast"]);
        assert([[fullHD[1] lastPathComponent] isEqual:@"fast2"]);
        assert([[fullHD[2] lastPathComponent] isEqual:@"high"]);
        assert([[choices[@720][0] lastPathComponent] isEqual:@"medium"]);
        assert(LTVideoCanRetry(404, 0, 3));
        assert(LTVideoCanRetry(503, 1, 3));
        assert(LTVideoCanRetry(NSURLErrorTimedOut, 2, 4));
        assert(LTVideoCanRetry(NSURLErrorCannotDecodeContentData, 0, 2));
        assert(!LTVideoCanRetry(404, 3, 10));
        assert(!LTVideoCanRetry(404, 1, 2));
        assert(!LTVideoCanRetry(401, 0, 2));
        assert(!LTVideoCanRetry(403, 0, 2));
        assert(!LTVideoCanRetry(429, 0, 2));
        assert(!LTVideoCanRetry(NSURLErrorCancelled, 0, 2));
        assert(!LTVideoCanRetry(NSURLErrorNotConnectedToInternet, 0, 2));
        TestModel *gear = variant(@"https://example.invalid/gear", 0, 500);
        gear.gearName = @"normal_720p_h264";
        video.bitrateModels = @[gear];
        assert(LTHDVideo(video, &resolution) && resolution == 720);
        video.width = @1920;
        video.height = @1080;
        video.playURL = variant(@"https://example.invalid/main", 0, 0).playAddr;
        assert([LTHDVideo(video, &resolution).lastPathComponent isEqual:@"main"] && resolution == 1080);
        video.playURL.imageHeight = 480;
        assert([LTHDVideo(video, &resolution).lastPathComponent isEqual:@"gear"] && resolution == 720);
        gear.playAddr.imageWidth = 540;
        assert(!LTHDVideo(video, &resolution) && resolution == 0);
        gear.playAddr.imageWidth = 720;
        gear.playAddr.URLList = @[@"file:///clip"];
        gear.playAddr.originURLList = @[@"https://example.invalid/backup"];
        assert([LTHDVideo(video, NULL).lastPathComponent isEqual:@"backup"]);
        video.downloadNoWatermarkURL.imageWidth = 0;
        video.downloadNoWatermarkURL.imageHeight = 0;
        assert(!LTOriginalVideoResolution(post));
        post.shouldAddCreatorTTSWatermarkWhenDownloading = 0;
        assert(LTOriginalVideoResolution(post) == 720);
        video.downloadNoWatermarkURL.imageWidth = 480;
        assert(!LTOriginalVideoResolution(post));
        video.downloadNoWatermarkURL.imageWidth = 0;
        gear.playAddr.originURLList = @[@"https://example.invalid/different"];
        assert(!LTOriginalVideoResolution(post));
        video.playURL.URLList = @[];
        video.playURL.imageHeight = 1080;
        video.playURL.originURLList = @[@"https://example.invalid/backup"];
        assert([LTHDVideo(video, &resolution).lastPathComponent isEqual:@"backup"] && resolution == 1080);
        assert(LTOriginalVideoResolution(post) == 1080);
        video.downloadNoWatermarkURL.URLList = @[@"https://example.invalid/other"];
        video.playURL.URLList = @[@"https://example.invalid/primary"];
        assert(LTOriginalVideoURLs(post).count == 2 && LTOriginalVideoResolution(post) == 1080);
        assert(LTStandardVideoURLs(video).count == 2);
        post.preventDownload = YES;
        assert(!LTOriginalVideoURLs(post).count && !LTOriginalVideoResolution(post));
        assert(!LTPublicURL(@"http://example.invalid") && !LTPublicURL(@"https://user@example.invalid"));
        TestModel *panel = [TestModel new], *ext = [TestModel new], *other = [TestModel new];
        ext.aweme = video;
        panel.extensionSet = [NSOrderedSet orderedSetWithObject:ext];
        assert(!LTPanelPost(panel, TestModel.class));
        ext.sharePanel = panel;
        assert(LTPanelPost(panel, TestModel.class) == video);
        assert(!LTPanelPost(panel, NSString.class));
        other.sharePanel = panel;
        other.aweme = [TestModel new];
        panel.extensionSet = [NSOrderedSet orderedSetWithObjects:ext, other, nil];
        assert(!LTPanelPost(panel, TestModel.class));
        assert(!LTRecommendation(video));
        video.recReasonTag = [TestModel new];
        video.recReasonTag.desc = @" Tag ";
        assert([LTRecommendation(video) isEqual:@"Tag"]);
        video.recReason = [TestModel new];
        video.recReason.recTitle = @"Topic";
        video.recReason.recBody = @" Topic ";
        assert([LTRecommendation(video) isEqual:@"Topic"]);
        video.recReason.recBody = @"Details";
        assert([LTRecommendation(video) isEqual:@"Topic\nDetails"]);
    }
}
