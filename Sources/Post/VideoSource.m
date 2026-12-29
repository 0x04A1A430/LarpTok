#import "VideoSource.h"
#import "../ModelAccess.h"

NSURL *LTPublicURL(id candidate) {
    NSURL *url = [candidate isKindOfClass:NSURL.class] ? candidate :
        ([candidate isKindOfClass:NSString.class] ? [NSURL URLWithString:candidate] : nil);
    if (![url.scheme.lowercaseString isEqual:@"https"] || !url.host.length ||
        url.user || url.password) return nil;
    return url;
}

static NSURL *firstPublicURL(NSArray *urls) {
    if (![urls isKindOfClass:NSArray.class]) return nil;
    for (id item in urls) {
        NSURL *url = LTPublicURL(item);
        if (url) return url;
    }
    return nil;
}

NSURL *LTMediaURL(id source) {
    return firstPublicURL(LTObject(source, @"URLList")) ?: firstPublicURL(LTObject(source, @"originURLList"));
}

static NSArray<NSURL *> *videoURLs(id address) {
    NSMutableOrderedSet *urls = [NSMutableOrderedSet orderedSet];
    for (NSString *key in @[@"URLList", @"originURLList"]) {
        NSArray *items = LTObject(address, key);
        if (![items isKindOfClass:NSArray.class]) continue;
        for (id item in items) {
            NSURL *url = LTPublicURL(item);
            if (url) [urls addObject:url];
        }
    }
    return urls.array;
}

static id originalAddress(id post, id photo) {
    if (!LTFlag(post, @"allowDownloadWithoutWatermark")) return nil;
    for (NSString *flag in @[@"disableDownload", @"preventDownload", @"shouldAddCreatorTTSWatermarkWhenDownloading"]) {
        if (!LTMethod(object_getClass(post), NSSelectorFromString(flag), "B16@0:8") || LTFlag(post, flag)) return nil;
    }
    return photo ? LTObject(photo, @"originPhotoURL") :
        LTObject(LTObject(post, @"video"), @"downloadNoWatermarkURL");
}

NSURL *LTOriginalMedia(id post, id photo) {
    id address = originalAddress(post, photo);
    return LTMediaURL(address) ?: firstPublicURL(LTObject(address, @"originURLList"));
}

NSArray<NSURL *> *LTOriginalVideoURLs(id post) {
    return videoURLs(originalAddress(post, nil));
}

NSArray<NSURL *> *LTStandardVideoURLs(id video) {
    NSMutableOrderedSet *urls = [NSMutableOrderedSet orderedSetWithArray:videoURLs(LTObject(video, @"downloadURL"))];
    [urls addObjectsFromArray:videoURLs(LTObject(video, @"playURL"))];
    if (urls.count) return urls.array;
    // Some posts supply only alternate encodings, including sub-720p clips.
    for (NSString *key in @[@"h264DownloadURL", @"h264URL", @"playURL3DFallback", @"playLowBitURL"])
        [urls addObjectsFromArray:videoURLs(LTObject(video, key))];
    id variants = LTObject(video, @"bitrateModels");
    if ([variants isKindOfClass:NSArray.class]) {
        for (id variant in variants)
            [urls addObjectsFromArray:videoURLs(LTObject(variant, @"playAddr"))];
    }
    return urls.array;
}

BOOL LTVideoCanRetry(NSInteger code, NSUInteger attempt, NSUInteger count) {
    if (attempt >= 3 || attempt + 1 >= count) return NO;
    switch (code) {
        case 404: case 408: case 410: case 500: case 502: case 503: case 504:
        case NSURLErrorTimedOut: case NSURLErrorCannotFindHost: case NSURLErrorCannotConnectToHost:
        case NSURLErrorDNSLookupFailed: case NSURLErrorNetworkConnectionLost:
        case NSURLErrorCannotDecodeContentData: case NSURLErrorBadServerResponse:
            return YES;
        default: return NO;
    }
}

static NSInteger dimension(id model, NSString *field) {
    SEL sel = NSSelectorFromString(field);
    Method method = LTMethod(object_getClass(model), sel, "d16@0:8");
    if (!method) return 0;
    double value = ((double (*)(id, SEL))method_getImplementation(method))(model, sel);
    return value > 0 && value <= 16384 ? (NSInteger)value : 0;
}

static NSInteger pixels(id number) {
    if (![number isKindOfClass:NSNumber.class]) return 0;
    NSInteger value = [number integerValue];
    return value > 0 && value <= 16384 ? value : 0;
}

static NSInteger quality(id address, id variant) {
    NSInteger width = dimension(address, @"imageWidth"), height = dimension(address, @"imageHeight");
    if (width && height) return MIN(width, height);
    NSString *gear = LTObject(variant, @"gearName");
    if (![gear isKindOfClass:NSString.class]) return 0;
    for (NSString *part in [gear.lowercaseString componentsSeparatedByCharactersInSet:
                           NSCharacterSet.alphanumericCharacterSet.invertedSet]) {
        if ([@[@"720p", @"1080p", @"1440p", @"2160p", @"4320p"] containsObject:part]) {
            NSInteger size = part.integerValue;
            if ((width && width < size) || (height && height < size)) return 0;
            return size;
        }
    }
    return 0;
}

static NSInteger primarySize(id video, id primary) {
    NSInteger width = dimension(primary, @"imageWidth"), height = dimension(primary, @"imageHeight");
    if (!width) width = pixels(LTObject(video, @"width"));
    if (!height) height = pixels(LTObject(video, @"height"));
    return MIN(width, height);
}

NSInteger LTOriginalVideoResolution(id post) {
    NSArray *urls = LTOriginalVideoURLs(post);
    if (!urls.count) return 0;
    id video = LTObject(post, @"video"), address = LTObject(video, @"downloadNoWatermarkURL");
    NSInteger size = quality(address, nil);
    if (size) return size;
    // Missing dimensions on the download model are common. Never attribute
    // a different rendition's dimensions to the original.
    id primary = LTObject(video, @"playURL");
    if ([urls firstObjectCommonWithArray:videoURLs(primary)]) size = primarySize(video, primary);
    id variants = LTObject(video, @"bitrateModels");
    if (!size && [variants isKindOfClass:NSArray.class]) {
        for (id variant in variants) {
            id candidate = LTObject(variant, @"playAddr");
            if (![urls firstObjectCommonWithArray:videoURLs(candidate)]) continue;
            size = quality(candidate, variant);
            if (size) break;
        }
    }
    NSInteger width = dimension(address, @"imageWidth"), height = dimension(address, @"imageHeight");
    return (width && width < size) || (height && height < size) ? 0 : size;
}

NSDictionary<NSNumber *, NSArray<NSURL *> *> *LTHDChoices(id video) {
    NSMutableArray *sources = [NSMutableArray array];
    id primary = LTObject(video, @"playURL");
    NSInteger size = primarySize(video, primary);
    if (size >= 720) [sources addObject:@[@(size), @0, videoURLs(primary)]];
    id variants = LTObject(video, @"bitrateModels");
    if ([variants isKindOfClass:NSArray.class]) {
        for (id variant in variants) {
            id address = LTObject(variant, @"playAddr");
            NSInteger candidate = quality(address, variant);
            if (candidate < 720) continue;
            id bitrate = LTObject(variant, @"bitrate");
            NSInteger bps = [bitrate isKindOfClass:NSNumber.class] ? [bitrate integerValue] : 0;
            [sources addObject:@[@(candidate), @(MAX(0, bps)), videoURLs(address)]];
        }
    }
    [sources sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        return [b[1] compare:a[1]];
    }];
    NSMutableDictionary<NSNumber *, NSMutableOrderedSet *> *groups = [NSMutableDictionary dictionary];
    for (NSArray *source in sources) {
        if (![source[2] count]) continue;
        if (!groups[source[0]]) groups[source[0]] = [NSMutableOrderedSet orderedSet];
        [groups[source[0]] addObjectsFromArray:source[2]];
    }
    NSMutableDictionary *choices = [NSMutableDictionary dictionary];
    for (NSNumber *key in groups) choices[key] = groups[key].array;
    return choices.copy;
}

NSURL *LTHDVideo(id video, NSInteger *resolution) {
    NSDictionary *choices = LTHDChoices(video);
    NSNumber *best = [choices.allKeys sortedArrayUsingSelector:@selector(compare:)].lastObject;
    if (resolution) *resolution = best.integerValue;
    return best ? [choices[best] firstObject] : nil;
}
