#import "../Runtime.h"
#import "Formats.h"

#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>

extern void LTExportFiles(UIViewController *, NSArray<NSURL *> *, NSString *, LTMediaType);

static NSURL *publicURL(id candidate) {
    NSURL *url = [candidate isKindOfClass:NSURL.class] ? candidate :
        ([candidate isKindOfClass:NSString.class] ? [NSURL URLWithString:candidate] : nil);
    if (![url.scheme.lowercaseString isEqual:@"https"] || !url.host.length ||
        url.user || url.password) return nil;
    return url;
}

static NSURL *mediaURL(id source) {
    NSArray *urls = LTObject(source, @"URLList");
    if (![urls isKindOfClass:NSArray.class]) return nil;
    for (id item in urls) {
        NSURL *url = publicURL(item);
        if (url) return url;
    }
    return nil;
}

NSURL *LTStickerURL(id comment) {
    id sticker = LTObject(comment, @"stickerData");
    if (!sticker) return nil;
    for (NSString *variant in @[@"animatedUrl", @"staticUrl"]) {
        id set = LTObject(sticker, variant);
        for (NSString *quality in @[@"highResolutionURL", @"midResolutionURL", @"lowResolutionURL"]) {
            NSURL *url = mediaURL(LTObject(set, quality));
            if (url) return url;
        }
    }
    return nil;
}

static NSString *fileName(id post) {
    if (!LTEnabled(@"media.author")) return @"LarpTok";
    NSString *author = LTObject(LTObject(post, @"author"), @"mentionUniqueID");
    NSString *caption = LTObject(post, @"descriptionString");
    NSMutableArray *parts = [NSMutableArray array];
    NSCharacterSet *unsafe = [[NSCharacterSet alphanumericCharacterSet] invertedSet];
    for (id text in @[author ?: @"", caption ?: @""]) {
        if (![text isKindOfClass:NSString.class]) continue;
        for (NSString *part in [text componentsSeparatedByCharactersInSet:unsafe]) {
            if (part.length && parts.count < 8) [parts addObject:part];
        }
    }
    NSString *name = [parts componentsJoinedByString:@"-"];
    if (name.length > 56) name = [name substringWithRange:[name rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 56)]];
    return name.length ? name : @"LarpTok";
}

void LTAddMediaActions(UIAlertController *sheet, UIViewController *presenter, id post) {
    id video = LTObject(post, @"video");
    NSURL *stream = mediaURL(LTObject(video, @"playURL"));
    if (stream && !LTEnabled(@"media.hidePlayer")) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Открыть в плеере iOS", @"Open in iOS player")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                AVPlayerViewController *player = [AVPlayerViewController new];
                player.player = [AVPlayer playerWithURL:stream];
                [presenter presentViewController:player animated:YES completion:^{ [player.player play]; }];
                LTRecord(@"media.player", 1);
            }]];
    }
    NSString *base = fileName(post);
    // Some posts expose a direct video file only through the player.
    NSURL *download = mediaURL(LTObject(video, @"downloadURL")) ?: stream;
    if (download && !LTEnabled(@"media.hideSave")) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Сохранить видео", @"Save video")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                LTExportFiles(presenter, @[download], base, LTVideo);
            }]];
    }
    id music = LTObject(post, @"music");
    NSURL *sound = publicURL(LTObject(music, @"remoteURL"));
    if (sound && !LTFlag(music, @"isAudioURLWithCookie") && !LTEnabled(@"media.hideSound")) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Сохранить звук", @"Save sound")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                LTExportFiles(presenter, @[sound], [base stringByAppendingString:@"-audio"], LTAudio);
            }]];
    }
    NSArray *photos = LTObject(LTObject(post, @"photoAlbum"), @"photos");
    NSMutableOrderedSet *images = [NSMutableOrderedSet orderedSet];
    if ([photos isKindOfClass:NSArray.class] && !LTEnabled(@"media.hidePhotos")) {
        for (id photo in photos) {
            NSURL *image = mediaURL(LTObject(photo, @"userWatermarkedPhotoURL"));
            if (image) [images addObject:image];
        }
    }
    if (images.count) {
        NSString *title = [NSString stringWithFormat:LTTitle(@"Сохранить фото (%lu из %lu)", @"Save photos (%lu of %lu)"),
                           (unsigned long)images.count, (unsigned long)photos.count];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *action) { LTExportFiles(presenter, images.array, base, LTImage); }]];
    }
}
