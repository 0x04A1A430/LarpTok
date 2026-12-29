#import "../Runtime.h"
#import "Formats.h"
#import "Menu.h"
#import "Filenames.h"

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
    NSString *author = LTObject(LTObject(post, @"author"), @"mentionUniqueID");
    NSString *caption = LTObject(post, @"descriptionString");
    return LTPostName(author, caption);
}

void LTAddMediaActions(LTCommands *commands, NSMutableDictionary *titles, UIViewController *presenter, id post) {
    id video = LTObject(post, @"video");
    NSURL *stream = mediaURL(LTObject(video, @"playURL"));
    if (stream) commands[@"hidePlayer"] = ^{
        AVPlayerViewController *player = [AVPlayerViewController new];
        player.player = [AVPlayer playerWithURL:stream];
        [presenter presentViewController:player animated:YES completion:^{ [player.player play]; }];
        LTRecord(@"media.player", 1);
    };
    NSString *base = fileName(post);
    NSURL *download = mediaURL(LTObject(video, @"downloadURL")) ?: stream;
    if (download) commands[@"hideSave"] = ^{ LTExportFiles(presenter, @[download], base, LTVideo); };
    id music = LTObject(post, @"music");
    NSURL *sound = publicURL(LTObject(music, @"remoteURL"));
    if (sound && !LTFlag(music, @"isAudioURLWithCookie")) commands[@"hideSound"] = ^{
        LTExportFiles(presenter, @[sound], [base stringByAppendingString:@"-audio"], LTAudio);
    };
    NSArray *photos = LTObject(LTObject(post, @"photoAlbum"), @"photos");
    if (![photos isKindOfClass:NSArray.class]) return;
    NSMutableArray<NSURL *> *images = [NSMutableArray array];
    NSMutableArray<NSNumber *> *positions = [NSMutableArray array];
    for (NSUInteger i = 0; i < photos.count; i++) {
        NSURL *image = mediaURL(LTObject(photos[i], @"userWatermarkedPhotoURL")) ?:
                       mediaURL(LTObject(photos[i], @"originPhotoURL"));
        if (!image) continue;
        [images addObject:image];
        [positions addObject:@(i + 1)];
    }
    if (!images.count) return;
    titles[@"hidePhotos"] = [NSString stringWithFormat:LTTitle(@"Сохранить фото (%lu из %lu)", @"Save photos (%lu of %lu)"),
                             (unsigned long)images.count, (unsigned long)photos.count];
    commands[@"hidePhotos"] = ^{ LTExportFiles(presenter, images, base, LTImage); };
    commands[@"hidePick"] = ^{
        UIAlertController *picker = [UIAlertController alertControllerWithTitle:LTMenuTitle(@"hidePick")
            message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        for (NSUInteger i = 0; i < images.count; i++) {
            NSString *title = [NSString stringWithFormat:LTTitle(@"Фото %@ из %lu", @"Photo %@ of %lu"),
                               positions[i], (unsigned long)photos.count];
            [picker addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault
                handler:^(UIAlertAction *action) {
                    NSString *name = [NSString stringWithFormat:@"%@-%03lu", base, [positions[i] unsignedIntegerValue]];
                    LTExportFiles(presenter, @[images[i]], name, LTImage);
                }]];
        }
        [picker addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel")
            style:UIAlertActionStyleCancel handler:nil]];
        picker.popoverPresentationController.sourceView = presenter.view;
        picker.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(presenter.view.bounds),
            CGRectGetMidY(presenter.view.bounds), 1, 1);
        [presenter presentViewController:picker animated:YES completion:nil];
    };
}
