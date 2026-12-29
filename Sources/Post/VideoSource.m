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
    return firstPublicURL(LTObject(source, @"URLList"));
}

static NSURL *videoAddress(id address) {
    return LTMediaURL(address) ?: firstPublicURL(LTObject(address, @"originURLList"));
}

NSURL *LTOriginalMedia(id post, id photo) {
    if (!LTFlag(post, @"allowDownloadWithoutWatermark")) return nil;
    for (NSString *flag in @[@"disableDownload", @"preventDownload", @"shouldAddCreatorTTSWatermarkWhenDownloading"]) {
        if (!LTMethod(object_getClass(post), NSSelectorFromString(flag), "B16@0:8") || LTFlag(post, flag)) return nil;
    }
    id address = photo ? LTObject(photo, @"originPhotoURL") :
        LTObject(LTObject(post, @"video"), @"downloadNoWatermarkURL");
    return videoAddress(address);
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
    NSURL *url = LTOriginalMedia(post, nil);
    if (!url) return 0;
    id video = LTObject(post, @"video"), address = LTObject(video, @"downloadNoWatermarkURL");
    NSInteger size = quality(address, nil);
    if (size) return size;
    // Missing dimensions on the download model are common. Never attribute
    // a different rendition's dimensions to the original.
    id primary = LTObject(video, @"playURL");
    if ([url isEqual:videoAddress(primary)]) size = primarySize(video, primary);
    id variants = LTObject(video, @"bitrateModels");
    if (!size && [variants isKindOfClass:NSArray.class]) {
        for (id variant in variants) {
            id candidate = LTObject(variant, @"playAddr");
            if (![url isEqual:videoAddress(candidate)]) continue;
            size = quality(candidate, variant);
            if (size) break;
        }
    }
    NSInteger width = dimension(address, @"imageWidth"), height = dimension(address, @"imageHeight");
    return (width && width < size) || (height && height < size) ? 0 : size;
}

NSURL *LTHDVideo(id video, NSInteger *resolution) {
    id primary = LTObject(video, @"playURL");
    NSURL *best = videoAddress(primary);
    NSInteger size = primarySize(video, primary);
    if (!best || size < 720) { best = nil; size = 0; }
    NSInteger rate = 0;
    id variants = LTObject(video, @"bitrateModels");
    if ([variants isKindOfClass:NSArray.class]) {
        for (id variant in variants) {
            id address = LTObject(variant, @"playAddr");
            NSInteger candidate = quality(address, variant);
            if (candidate < 720 || candidate < size) continue;
            id bitrate = LTObject(variant, @"bitrate");
            NSInteger bps = [bitrate isKindOfClass:NSNumber.class] ? [bitrate integerValue] : 0;
            if (candidate == size && bps <= rate) continue;
            NSURL *url = videoAddress(address);
            if (url) { best = url; rate = bps; size = candidate; }
        }
    }
    if (resolution) *resolution = size;
    return best;
}
