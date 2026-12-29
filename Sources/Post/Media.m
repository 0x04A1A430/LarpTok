#import "../Runtime.h"
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>

static NSURL *mediaURL(id source) {
    NSArray *urls = LTObject(source, @"URLList");
    if (![urls isKindOfClass:NSArray.class]) return nil;
    for (id item in urls) {
        NSURL *url = [item isKindOfClass:NSString.class] ? [NSURL URLWithString:item] : nil;
        if ([url.scheme.lowercaseString isEqual:@"https"] && url.host.length &&
            !url.user && !url.password) return url;
    }
    return nil;
}

static void failure(UIViewController *presenter, NSString *message) {
    if (!presenter.viewIfLoaded.window || presenter.presentedViewController) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"LarpTok" message:message
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [presenter presentViewController:alert animated:YES completion:nil];
}

static NSString *fileName(id post) {
    if (!LTEnabled(@"media.author")) return @"LarpTok.mp4";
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
    return name.length ? [name stringByAppendingPathExtension:@"mp4"] : @"LarpTok.mp4";
}

static void saveVideo(UIViewController *presenter, NSURL *url, NSString *name) {
    UIAlertController *progress = [UIAlertController alertControllerWithTitle:LTTitle(@"Сохранение видео", @"Saving video")
        message:LTTitle(@"Загрузка…", @"Downloading…") preferredStyle:UIAlertControllerStyleAlert];
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForResource = 120;
    config.HTTPCookieStorage = nil;
    config.URLCredentialStorage = nil;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config];
    NSURLSessionDownloadTask *task = [session downloadTaskWithURL:url completionHandler:
        ^(NSURL *local, NSURLResponse *response, NSError *error) {
            if (error.code == NSURLErrorCancelled) return;
            NSFileManager *fm = NSFileManager.defaultManager;
            NSURL *dir = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
                          URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
            NSURL *file = [dir URLByAppendingPathComponent:name];
            NSError *issue = error;
            NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? [(NSHTTPURLResponse *)response statusCode] : 0;
            BOOL valid = local && status == 200 && [response.URL.scheme.lowercaseString isEqual:@"https"];
            if (valid) {
                NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:local error:&issue];
                NSData *header = [handle readDataUpToLength:12 error:&issue];
                [handle closeAndReturnError:NULL];
                valid = header.length == 12 && !memcmp((const char *)header.bytes + 4, "ftyp", 4);
            }
            BOOL ready = valid && [fm createDirectoryAtURL:dir withIntermediateDirectories:NO attributes:nil error:&issue]
                               && [fm moveItemAtURL:local toURL:file error:&issue];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!progress.presentingViewController) {
                    if (ready) [fm removeItemAtURL:dir error:NULL];
                    return;
                }
                [progress dismissViewControllerAnimated:YES completion:^{
                    if (!ready) {
                        failure(presenter, [NSString stringWithFormat:LTTitle(@"Не удалось сохранить MP4 (%ld).",
                            @"Could not save MP4 (%ld)."), (long)(issue ? issue.code : status)]);
                        return;
                    }
                    UIActivityViewController *share = [[UIActivityViewController alloc]
                        initWithActivityItems:@[file] applicationActivities:nil];
                    share.popoverPresentationController.sourceView = presenter.view;
                    share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(presenter.view.bounds),
                        CGRectGetMidY(presenter.view.bounds), 1, 1);
                    share.completionWithItemsHandler = ^(UIActivityType type, BOOL done, NSArray *items, NSError *shareError) {
                        [fm removeItemAtURL:dir error:NULL];
                        if (shareError) failure(presenter, shareError.localizedDescription);
                    };
                    [presenter presentViewController:share animated:YES completion:nil];
                    LTRecord(@"media.share", 1);
                }];
            });
        }];
    __weak NSURLSessionDownloadTask *weakTask = task;
    [progress addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel
        handler:^(UIAlertAction *action) { [weakTask cancel]; }]];
    [presenter presentViewController:progress animated:YES completion:^{
        [task resume];
        [session finishTasksAndInvalidate];
    }];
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
    // Never use the playback stream as a download fallback.
    if (LTEnabled(@"media.hideSave") || !LTFlag(LTObject(post, @"videoControl"), @"allowDownload") ||
        !LTMethod(object_getClass(post), NSSelectorFromString(@"preventDownload"), "B16@0:8") ||
        !LTMethod(object_getClass(post), NSSelectorFromString(@"disableDownload"), "B16@0:8") ||
        LTFlag(post, @"preventDownload") || LTFlag(post, @"disableDownload")) return;
    NSURL *download = mediaURL(LTObject(video, @"downloadURL"));
    if (!download) return;
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Сохранить видео", @"Save video")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            saveVideo(presenter, download, fileName(post));
        }]];
}
