#import "../Runtime.h"
#import "Formats.h"
#import "Menu.h"
#import "VideoSource.h"
#import "Filenames.h"

#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>

extern void LTExportFiles(UIViewController *, NSArray<NSURL *> *, NSString *, LTMediaType);
extern void LTExportVideo(UIViewController *, NSArray<NSURL *> *, NSString *, NSInteger);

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

// A feed button uses nested menu items. Non-button callers (including shortcuts)
// still need a picker they can present without an anchor.
static void addChoices(LTCommands *commands, NSMutableDictionary *titles, NSMutableDictionary *variants,
                       UIViewController *presenter, NSString *key, NSString *heading, NSArray<NSNumber *> *values,
                       NSString *(^label)(NSNumber *), void (^save)(NSNumber *, NSUInteger)) {
    if (variants) {
        NSMutableArray *keys = [NSMutableArray array];
        [values enumerateObjectsUsingBlock:^(NSNumber *value, NSUInteger index, BOOL *stop) {
            NSString *choice = [NSString stringWithFormat:@"%@.%@", key, value];
            [keys addObject:choice];
            titles[choice] = label(value);
            commands[choice] = ^{ save(value, index); };
        }];
        variants[key] = keys;
    }
    commands[key] = ^{
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:heading
            message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        [values enumerateObjectsUsingBlock:^(NSNumber *value, NSUInteger index, BOOL *stop) {
            [sheet addAction:[UIAlertAction actionWithTitle:label(value) style:UIAlertActionStyleDefault
                handler:^(UIAlertAction *action) { save(value, index); }]];
        }];
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
        sheet.popoverPresentationController.sourceView = presenter.view;
        sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(presenter.view.bounds),
            CGRectGetMidY(presenter.view.bounds), 1, 1);
        [presenter presentViewController:sheet animated:YES completion:nil];
    };
}

void LTAddMediaActions(LTCommands *commands, NSMutableDictionary *titles, UIViewController *presenter, id post,
                       NSMutableDictionary *variants) {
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
    NSArray *original = preferOriginal ? LTOriginalVideoURLs(post) : nil;
    NSArray *download = original.count ? original : LTStandardVideoURLs(video);
    if (original.count) titles[@"hideSave"] = LTTitle(@"Сохранить без водяного знака", @"Save without watermark");
    if (download.count) commands[@"hideSave"] = ^{ LTExportVideo(presenter, download, base, 0); };
    NSMutableDictionary *choices = LTHDChoices(video).mutableCopy;
    NSInteger originalSize = original.count ? LTOriginalVideoResolution(post) : 0;
    // Keep originals isolated so a failed mirror never silently changes watermark policy.
    if (originalSize >= 720) choices[@(originalSize)] = original;
    NSArray *sizes = [choices.allKeys sortedArrayUsingSelector:@selector(compare:)];
    if (sizes.count) {
        NSNumber *best = sizes.lastObject;
        BOOL originalHD = best.integerValue == originalSize;
        NSString *title = originalHD ? LTTitle(@"HD без водяного знака", @"HD without watermark") : LTMenuTitle(@"hideHD");
        titles[@"hideHD"] = sizes.count > 1 ?
            [NSString stringWithFormat:LTTitle(@"Выбрать качество · до %@p", @"Choose quality · up to %@p"), best] :
            [NSString stringWithFormat:@"%@ · %@p", title, best];
        void (^save)(NSNumber *, NSUInteger) = ^(NSNumber *size, NSUInteger index) {
            LTExportVideo(presenter, choices[size], [base stringByAppendingFormat:@"-%@p", size], size.integerValue);
        };
        if (sizes.count == 1) commands[@"hideHD"] = ^{ save(best, 0); };
        else addChoices(commands, titles, variants, presenter, @"hideHD", LTTitle(@"Качество видео", @"Video quality"),
            sizes.reverseObjectEnumerator.allObjects, ^NSString *(NSNumber *size) {
                NSString *label = [NSString stringWithFormat:@"%@p", size];
                if (size.integerValue == originalSize) label = [label stringByAppendingString:
                    LTTitle(@" · без водяного знака", @" · without watermark")];
                return label;
            }, save);
    }
    id music = LTObject(post, @"music");
    NSURL *sound = LTPublicURL(LTObject(music, @"remoteURL")) ?: LTMediaURL(LTObject(music, @"playURL"));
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
    NSUInteger total = photos.count;
    addChoices(commands, titles, variants, presenter, @"hidePick", LTMenuTitle(@"hidePick"), positions,
        ^NSString *(NSNumber *position) {
            return [NSString stringWithFormat:LTTitle(@"Фото %@ из %lu", @"Photo %@ of %lu"), position, (unsigned long)total];
        }, ^(NSNumber *position, NSUInteger index) {
            NSString *name = [NSString stringWithFormat:@"%@-%03lu", base, position.unsignedIntegerValue];
            LTExportFiles(presenter, @[images[index]], name, LTImage);
        });
}
