#import "../Runtime.h"
#import "Formats.h"
#import "Menu.h"
#import "VideoSource.h"
#import "Filenames.h"

#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>

extern void LTExportFiles(UIViewController *, NSArray<NSURL *> *, NSString *, LTMediaType);

NSURL *LTStickerURL(id comment) {
    id sticker = LTObject(comment, @"stickerData");
    if (!sticker) return nil;
    for (NSString *variant in @[@"animatedUrl", @"staticUrl"]) {
        id set = LTObject(sticker, variant);
        for (NSString *quality in @[@"highResolutionURL", @"midResolutionURL", @"lowResolutionURL"]) {
            NSURL *url = LTMediaURL(LTObject(set, quality));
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
    NSURL *stream = LTMediaURL(LTObject(video, @"playURL"));
    if (stream) commands[@"hidePlayer"] = ^{
        AVPlayerViewController *player = [AVPlayerViewController new];
        player.player = [AVPlayer playerWithURL:stream];
        [presenter presentViewController:player animated:YES completion:^{ [player.player play]; }];
        LTRecord(@"media.player", 1);
    };
    NSString *base = fileName(post);
    BOOL preferOriginal = LTEnabled(@"media.original");
    NSURL *original = preferOriginal ? LTOriginalMedia(post, nil) : nil;
    NSURL *download = original ?: LTMediaURL(LTObject(video, @"downloadURL")) ?: stream;
    if (original) titles[@"hideSave"] = LTTitle(@"Сохранить без водяного знака", @"Save without watermark");
    if (download) commands[@"hideSave"] = ^{ LTExportFiles(presenter, @[download], base, LTVideo); };
    NSInteger resolution = 0;
    NSURL *hd = LTHDVideo(video, &resolution);
    NSInteger originalSize = original ? LTOriginalVideoResolution(post) : 0;
    BOOL originalHD = originalSize >= 720 && originalSize >= resolution;
    if (originalHD) {
        hd = original;
        resolution = originalSize;
    }
    if (hd) {
        NSString *title = originalHD ? LTTitle(@"HD без водяного знака", @"HD without watermark") : LTMenuTitle(@"hideHD");
        titles[@"hideHD"] = [NSString stringWithFormat:@"%@ · %ldp", title, (long)resolution];
        commands[@"hideHD"] = ^{
            LTExportFiles(presenter, @[hd], [base stringByAppendingString:@"-HD"], LTHD);
        };
    }
    id music = LTObject(post, @"music");
    NSURL *sound = LTPublicURL(LTObject(music, @"remoteURL"));
    if (sound && !LTFlag(music, @"isAudioURLWithCookie")) commands[@"hideSound"] = ^{
        LTExportFiles(presenter, @[sound], [base stringByAppendingString:@"-audio"], LTAudio);
    };
    NSArray *photos = LTObject(LTObject(post, @"photoAlbum"), @"photos");
    if (![photos isKindOfClass:NSArray.class]) return;
    NSMutableArray<NSURL *> *images = [NSMutableArray array];
    NSMutableArray<NSNumber *> *positions = [NSMutableArray array];
    for (NSUInteger i = 0; i < photos.count; i++) {
        NSURL *image = (preferOriginal ? LTOriginalMedia(post, photos[i]) : nil) ?:
                       LTMediaURL(LTObject(photos[i], @"userWatermarkedPhotoURL")) ?:
                       LTMediaURL(LTObject(photos[i], @"ownerWatermarkedPhotoURL")) ?:
                       LTOriginalMedia(post, photos[i]);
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
