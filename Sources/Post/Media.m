#import "../Runtime.h"
#import "../Player/PhotoPosition.h"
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
    // 'Choose photo' exports the slide currently on screen (the user swipes
    // the album, then taps download), re-resolved at tap time — never images[0].
    // Fallback when no live album resolves: the picker sheet (hidePickAll).
    NSUInteger visibleSlide = 0;
    {
        id album = LTVisibleAlbumController();
        if (album && LTObject(album, @"model") == post) {
            NSUInteger raw = LTVisibleSlideIndex(album, total);
            for (NSUInteger i = 0; i < positions.count; i++)
                if ([positions[i] unsignedIntegerValue] == raw + 1) { visibleSlide = i; break; }
        }
        (void)visibleSlide;
    }
    commands[@"hidePick"] = ^{
        NSUInteger pick = 0;
        id album = LTVisibleAlbumController();
        if (album && LTObject(album, @"model") == post) {
            NSUInteger raw = LTVisibleSlideIndex(album, total);
            for (NSUInteger i = 0; i < positions.count; i++)
                if ([positions[i] unsignedIntegerValue] == raw + 1) { pick = i; break; }
        }
        if (pick >= images.count) pick = 0;
        NSString *name = [NSString stringWithFormat:@"%@-%03lu", base,
            [positions[pick] unsignedIntegerValue]];
        LTRecord(@"media.pickCurrent", 1);
        LTExportFiles(presenter, @[images[pick]], name, LTImage);
    };
    addChoices(commands, titles, variants, presenter, @"hidePickAll", LTMenuTitle(@"hidePick"),
        positions, ^NSString *(NSNumber *position) {
            return [NSString stringWithFormat:LTTitle(@"Фото %@ из %lu", @"Photo %@ of %lu"), position, (unsigned long)total];
        }, ^(NSNumber *position, NSUInteger index) {
            NSString *name = [NSString stringWithFormat:@"%@-%03lu", base, position.unsignedIntegerValue];
            LTExportFiles(presenter, @[images[index]], name, LTImage);
        });
}

// Download button in the sticker preview sheet ("Share / Save" row). The
// native sheet only offers share and an in-app save; add a third pill that
// exports the sticker image to Photos through the normal export path.
static char stickerDownloadKey;

static NSURL *stickerDetailURL(id owner) {
    id sticker = LTObject(owner, @"currentSelectedSticker");
    if (!sticker) {
        NSArray *models = LTObject(owner, @"stickerDetailModelArray");
        id index = LTObject(owner, @"selectedIndexPath");
        if ([models isKindOfClass:NSArray.class]) {
            NSInteger row = -1;
            if ([index isKindOfClass:NSIndexPath.class]) row = (NSInteger)((NSIndexPath *)index).row;
            if (row < 0) {
                id path = LTObject(owner, @"currentIndexPath");
                if ([path isKindOfClass:NSIndexPath.class]) row = (NSInteger)((NSIndexPath *)path).row;
            }
            if (row >= 0 && row < (NSInteger)models.count) sticker = models[row];
        }
    }
    if (!sticker) sticker = LTObject(owner, @"stickerDetailModel");
    if (!sticker) return nil;
    for (NSString *key in @[@"iconURL", @"animatedUrl", @"staticUrl", @"avatarMedium", @"avatarThumb"]) {
        NSURL *url = LTMediaURL(LTObject(sticker, key));
        if (url) return url;
    }
    return LTStickerURL(sticker);
}

static void installStickerDownload(void) {
    Class cls = NSClassFromString(@"AWEStickerDetailViewController");
    Method method = LTMethod(cls, @selector(viewDidLayoutSubviews), "v16@0:8");
    LTRecord(@"media.stickerDetail", method ? 0 : -1);
    if (!method) return;
    LTAfter(@"AWEStickerDetailViewController", @"viewDidLayoutSubviews", ^(id owner) {
        id row = LTObject(owner, @"actionButtonBGView");
        UIButton *action = LTObject(owner, @"actionButton");
        if (![row isKindOfClass:UIView.class])
            row = [action isKindOfClass:UIView.class] ? ((UIView *)action).superview : nil;
        if (![row isKindOfClass:UIView.class]) return;
        UIView *container = row;
        CGFloat height = CGRectGetHeight(container.bounds);
        CGFloat width = CGRectGetWidth(container.bounds);
        if (height <= 0 || width <= 0) return;
        UIButton *download = objc_getAssociatedObject(container, &stickerDownloadKey);
        if (!download) {
            download = [UIButton buttonWithType:UIButtonTypeSystem];
            download.frame = CGRectMake(0, 0, (width - 24) / 3, height);
            download.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            download.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
            download.layer.cornerRadius = height / 2;
            download.clipsToBounds = YES;
            download.backgroundColor = [UIColor colorWithWhite:0.16 alpha:1];
            [download setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
            [download setTitle:LTTitle(@"Скачать", @"Download") forState:UIControlStateNormal];
            __weak id weakOwner = owner;
            UIAction *tap = [UIAction actionWithHandler:^(UIAction *action) {
                (void)action;
                id current = weakOwner;
                if (!current) return;
                NSURL *url = stickerDetailURL(current);
                if (!url) { LTRecord(@"media.stickerDownload", -1); return; }
                id sticker = LTObject(current, @"currentSelectedSticker") ?: LTObject(current, @"stickerDetailModel");
                NSString *name = nil;
                if ([sticker isKindOfClass:NSObject.class]) {
                    name = LTObject(sticker, @"stickerName");
                    if (![name isKindOfClass:NSString.class] || !name.length) name = LTObject(sticker, @"stickerID");
                }
                if (![name isKindOfClass:NSString.class] || !name.length) name = @"sticker";
                UIViewController *page = [current isKindOfClass:UIViewController.class] ? current : nil;
                UIViewController *top = LTTopController(page ? page.viewIfLoaded.window : nil) ?: page;
                if (!top) return;
                LTRecord(@"media.stickerDownload", 1);
                LTExportFiles(top, @[url], name, LTImage);
            }];
            [download addAction:tap forControlEvents:UIControlEventTouchUpInside];
            objc_setAssociatedObject(container, &stickerDownloadKey, download, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [container addSubview:download];
        }
        // Thirds layout: Share, Save, Download. Native buttons keep their
        // styling; only their widths shrink so all three pills fit the row.
        NSArray<UIView *> *pills = @[
            (UIView *)(LTObject(owner, @"shareBtn") ?: NSNull.null),
            (UIView *)(action ?: NSNull.null),
            download
        ];
        CGFloat inset = 8, gap = 8;
        CGFloat pillWidth = (width - inset * 2 - gap * 2) / 3;
        if (pillWidth < 60) return;
        for (NSUInteger i = 0; i < pills.count; i++) {
            UIView *pill = pills[i];
            if (![pill isKindOfClass:UIView.class] || pill == NSNull.null) continue;
            CGRect frame = pill.frame;
            frame.origin.x = inset + i * (pillWidth + gap);
            frame.origin.y = 0;
            frame.size.width = pillWidth;
            frame.size.height = height;
            if (!CGRectEqualToRect(frame, pill.frame)) pill.frame = frame;
        }
        download.frame = CGRectMake(inset + 2 * (pillWidth + gap), 0, pillWidth, height);
    });
}

void LTInstallStickerDownload(void) {
    installStickerDownload();
}
