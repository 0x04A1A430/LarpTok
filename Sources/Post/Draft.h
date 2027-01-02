#pragma once
#import "../ModelAccess.h"

static inline BOOL LTDraftText(id value) {
    return [value isKindOfClass:NSString.class] && [value length] && ![value isEqual:@"0"];
}

static inline BOOL LTDraftVideo(NSURL *url) {
    return url && [@[@"mp4", @"mov", @"m4v"] containsObject:url.pathExtension.lowercaseString];
}

static inline BOOL LTDraftAudio(NSURL *url) {
    return url && [@[@"m4a", @"wav", @"aac", @"caf", @"mp3"] containsObject:url.pathExtension.lowercaseString];
}

static inline BOOL LTDraftImage(NSURL *url) {
    return url && [@[@"jpg", @"jpeg", @"png", @"heic", @"heif"] containsObject:url.pathExtension.lowercaseString];
}

static inline NSString *LTDraftFile(NSString *home, NSString *folder, NSString *path) {
    if (!LTDraftText(home) || !LTDraftText(folder) || !LTDraftText(path) ||
        !home.isAbsolutePath || !folder.isAbsolutePath || !path.isAbsolutePath) return nil;
    if ([path.pathComponents containsObject:@".."] || [folder.pathComponents containsObject:@".."]) return nil;
    NSString *root = home.stringByResolvingSymlinksInPath;
    NSString *directory = folder.stringByResolvingSymlinksInPath;
    NSString *file = path.stringByResolvingSymlinksInPath;
    if (![directory hasPrefix:[root stringByAppendingString:@"/"]] ||
        ![file hasPrefix:[directory stringByAppendingString:@"/"]]) return nil;
    NSURL *url = [NSURL fileURLWithPath:file isDirectory:NO];
    return LTDraftVideo(url) || LTDraftImage(url) || LTDraftAudio(url) ? file : nil;
}

static inline NSString *LTDraftPath(id candidate) {
    if ([candidate isKindOfClass:NSString.class] && [candidate hasPrefix:@"file:"])
        candidate = [NSURL URLWithString:candidate];
    if ([candidate isKindOfClass:NSURL.class]) {
        NSURL *url = candidate;
        if (!url.isFileURL || url.host.length || url.user || url.password || url.query || url.fragment) return nil;
        candidate = url.path;
    }
    if (!LTDraftText(candidate) || [candidate containsString:@":"] || [[candidate pathComponents] containsObject:@".."]) return nil;
    return candidate;
}

#include <math.h>

static inline BOOL LTDraftRemix(id draft) {
    if (LTFlag(draft, @"isStoryRemix")) return YES;
    for (NSString *key in @[@"duetSourceVideoFilename", @"reactSourceVideoFilename", @"stitchSourceVideoFileName",
                             @"duetSourceAwemeJSON", @"reactSourceAwemeJSON", @"stitchSourceAwemeJSON",
                             @"reactSourceAwemeID", @"stitchSourceItemID"]) {
        id source = LTObject(draft, key);
        if (LTDraftText(source) || ([source isKindOfClass:NSData.class] && [source length])) return YES;
    }
    return NO;
}

static inline NSURL *LTDraftSingleClip(NSDictionary *snapshot) {
    NSArray<NSURL *> *clips = snapshot[@"clips"];
    NSURL *url = clips.count == 1 ? clips.firstObject : (!clips.count ? snapshot[@"videoFile"] : nil);
    return [url isKindOfClass:NSURL.class] && url.isFileURL && LTDraftVideo(url) &&
        ![url isEqual:snapshot[@"render"]] ? url : nil;
}

static inline NSDictionary *LTDraftFullTimeline(NSDictionary *snapshot) {
    if (![snapshot[@"ranges"] count]) return snapshot;
    NSMutableDictionary *full = snapshot.mutableCopy;
    full[@"ranges"] = @[];
    return full.copy;
}

static inline NSURL *LTDraftLocalFile(id candidate, NSString *task, NSString *directory) {
    NSString *path = LTDraftPath(candidate);
    if (!path) return nil;
    if (!path.isAbsolutePath) {
        Class utils = NSClassFromString(@"AWEDraftUtils");
        SEL resolve = NSSelectorFromString(@"absolutePathFrom:taskID:");
        Method full = LTMethod(object_getClass(utils), resolve, "@32@0:8@16@24");
        if (!full) return nil;
        path = LTDraftPath(((id (*)(id, SEL, id, id))method_getImplementation(full))(utils, resolve, path, task));
    }
    NSString *file = LTDraftFile(NSHomeDirectory(), directory, path);
    if (!file) return nil;
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:file error:NULL];
    return [attrs.fileType isEqual:NSFileTypeRegular] && [(NSNumber *)attrs[NSFileSize] unsignedLongLongValue] > 0
        ? [NSURL fileURLWithPath:file] : nil;
}

static inline NSURL *LTDraftProduct(id product, NSString *task, NSString *directory) {
    if (!LTDraftText(task) || ![task isEqual:LTObject(product, @"publishTaskId")]) return nil;
    NSURL *output = LTDraftLocalFile(LTObject(product, @"uploadMediaURL"), task, directory);
    if (!LTDraftVideo(output)) return nil;
    NSURL *marked = LTDraftLocalFile(LTObject(product, @"watermarkVideoURL"), task, directory);
    return [output isEqual:marked] ? nil : output;
}

// An unknown edit format must not be interpreted as a full-length trim.
static inline NSArray *LTDraftRanges(id data, NSUInteger count) {
    if (![data isKindOfClass:NSData.class] || ![data length] || [data length] > 1024 * 1024) return nil;
    id ranges = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![ranges isKindOfClass:NSArray.class] || [ranges count] != count) return nil;
    NSMutableArray *result = [NSMutableArray array];
    for (id part in ranges) {
        if (![part isKindOfClass:NSDictionary.class]) return nil;
        NSNumber *start = part[@"startSeconds"], *duration = part[@"durationSeconds"];
        // JSON booleans are NSNumber instances too (encoded as char or BOOL).
        if (![start isKindOfClass:NSNumber.class] || ![duration isKindOfClass:NSNumber.class] ||
            strchr("Bc", start.objCType[0]) || strchr("Bc", duration.objCType[0]) ||
            !isfinite(start.doubleValue) || !isfinite(duration.doubleValue) ||
            start.doubleValue < 0 || duration.doubleValue <= 0 ||
            start.doubleValue + duration.doubleValue > 86400) return nil;
        [result addObject:@[start, duration]];
    }
    return result.copy;
}

static inline double LTDraftSeconds(id model, NSString *name, double fallback) {
    SEL sel = NSSelectorFromString(name);
    Method getter = LTMethod(object_getClass(model), sel, "d16@0:8");
    return getter ? ((double (*)(id, SEL))method_getImplementation(getter))(model, sel) : fallback;
}

static inline float LTDraftGain(id draft, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    Method getter = LTMethod(object_getClass(draft), sel, "f16@0:8");
    if (!getter) return 1;
    float gain = ((float (*)(id, SEL))method_getImplementation(getter))(draft, sel);
    return isfinite(gain) ? fminf(1, fmaxf(0, gain)) : 0;
}

// Copy scalar values before leaving the main thread. A dub's source trim and
// its position on the edited timeline are independent.
static inline NSDictionary *LTDraftSound(NSURL *url, id range, float gain, double speed) {
    if (!LTDraftAudio(url) || !isfinite(gain) || gain <= 0 || !isfinite(speed) || speed < 0.1 || speed > 10 ||
        LTFlag(range, @"isDisable")) return nil;
    double start = LTDraftSeconds(range, @"startSeconds", NAN);
    double duration = LTDraftSeconds(range, @"durationSeconds", NAN);
    double at = LTDraftSeconds(range, @"attachSeconds", NAN);
    if (!isfinite(start) || !isfinite(duration) || !isfinite(at) || start < 0 || at < 0 ||
        duration <= 0 || start + duration > 86400 || at >= 86400) return nil;
    return @{@"file":url, @"start":@(start), @"duration":@(duration),
             @"at":@(at), @"gain":@(gain), @"speed":@(speed)};
}

static inline NSDictionary *LTDraftMusic(NSURL *url, id range, float gain, double speed) {
    NSDictionary *source = LTDraftSound(url, range, gain, speed);
    if (!source) return nil;
    SEL repeat = NSSelectorFromString(@"repeatCount");
    Method getter = LTMethod(object_getClass(range), repeat, "q16@0:8");
    if (!getter) return source;
    NSInteger repeats = ((NSInteger (*)(id, SEL))method_getImplementation(getter))(range, repeat);
    if (repeats <= 0) return source;
    NSMutableDictionary *music = source.mutableCopy;
    music[@"repeats"] = @(repeats);
    double span = LTDraftSeconds(range, @"trackDuration", 0);
    if (isfinite(span) && span > 0 && span <= 86400) music[@"span"] = @(span);
    return music.copy;
}

// Only explicitly marked music may repeat. The final pass can be partial.
// Bound the number of composition segments even for corrupt, tiny source ranges.
typedef struct {
    NSUInteger passes;
    double duration;
} LTDraftMusicPlan;

static inline LTDraftMusicPlan LTDraftPlan(NSDictionary *sound, double trimmed, double remaining, BOOL loop) {
    double speed = [sound[@"speed"] doubleValue];
    if (!isfinite(trimmed) || trimmed <= 0 || !isfinite(remaining) || remaining <= 0 ||
        !isfinite(speed) || speed < 0.1 || speed > 10) return (LTDraftMusicPlan){0};
    double pass = trimmed / speed;
    NSInteger extra = loop ? [sound[@"repeats"] integerValue] : 0;
    double span = [sound[@"span"] doubleValue];
    if (extra > 0 && span > 0) remaining = fmin(remaining, span);
    double duration = fmin(remaining, pass * (1.0 + MAX(0, extra)));
    double count = ceil((duration - 0.5 / 60000.0) / pass);
    if (!isfinite(count) || count < 1 || count > 1024) return (LTDraftMusicPlan){0};
    return (LTDraftMusicPlan){(NSUInteger)count, duration};
}

static inline NSDictionary *LTDraftSnapshot(id draft) {
    NSString *task = LTObject(draft, @"taskID");
    if (!LTDraftText(task) || [task containsString:@"/"] || [task isEqual:@"."] || [task isEqual:@".."] ||
        LTDraftRemix(draft)) return nil;
    Class utils = NSClassFromString(@"AWEDraftUtils");
    SEL folder = NSSelectorFromString(@"draftFolderFromTaskId:");
    Method get = LTMethod(object_getClass(utils), folder, "@24@0:8@16");
    if (!get) return nil;
    NSString *directory = ((id (*)(id, SEL, id))method_getImplementation(get))(utils, folder, task);
    if (!LTDraftText(directory)) return nil;
    NSMutableOrderedSet *sources = [NSMutableOrderedSet orderedSet];
    NSURL *videoFile = LTDraftLocalFile(LTObject(draft, @"videoFilePath"), task, directory);
    if (LTDraftVideo(videoFile)) [sources addObject:videoFile];
    for (NSString *key in @[@"layoutVideoURL", @"livePhotoImageSourceUrl", @"livePhotoVideoSourceUrl"]) {
        NSURL *url = LTDraftLocalFile(LTObject(draft, key), task, directory);
        if (LTDraftVideo(url) || LTDraftImage(url)) [sources addObject:url];
    }
    NSMutableOrderedSet *extras = [NSMutableOrderedSet orderedSet];
    for (NSString *key in @[@"customCoverImagePath", @"coverImageFromUploadPath", @"originVideoFrameImagePath"]) {
        NSURL *url = LTDraftLocalFile(LTObject(draft, key), task, directory);
        if (LTDraftImage(url)) [extras addObject:url];
    }
    NSMutableArray *sounds = [NSMutableArray array];
    NSURL *musicFile = nil;
    if (!LTFlag(draft, @"ignoreBgmAssetWhenRecoverFromDraft")) {
        NSURL *music = LTDraftLocalFile(LTObject(draft, @"bgmAssetURL"), task, directory);
        double speed = LTDraftSeconds(draft, @"bgmSpeed", 1);
        NSDictionary *track = LTDraftMusic(music, LTObject(draft, @"bgmClipRange"),
            LTDraftGain(draft, @"musicVolume"), speed == 0 ? 1 : speed);
        if (track) {
            [sounds addObject:track];
            musicFile = music;
        }
    }
    id voices = LTObject(draft, @"dubAssetURLs");
    id timing = LTObject(draft, @"dubClipRanges");
    if ([voices isKindOfClass:NSArray.class]) {
        BOOL aligned = [timing isKindOfClass:NSArray.class] && [timing count] == [voices count];
        NSUInteger index = 0;
        float gain = LTDraftGain(draft, @"dubVolume");
        for (id part in voices) {
            NSURL *url = LTDraftLocalFile(part, task, directory);
            if (LTDraftAudio(url)) [extras addObject:url];
            NSDictionary *track = aligned ? LTDraftSound(url, timing[index], gain, 1) : nil;
            if (track) [sounds addObject:track];
            index++;
        }
    }
    NSMutableArray *clips = [NSMutableArray array];
    SEL assets = NSSelectorFromString(@"videoAssestUrlsWithTaskID:");
    Method list = LTMethod(object_getClass(utils), assets, "@24@0:8@16");
    if (list) {
        id media = ((id (*)(id, SEL, id))method_getImplementation(list))(utils, assets, task);
        if ([media isKindOfClass:NSArray.class]) {
            for (id clip in media) {
                NSURL *url = LTDraftLocalFile(clip, task, directory);
                if (LTDraftVideo(url) || LTDraftImage(url)) [sources addObject:url];
                // Preserve repeated timeline clips, but export each source file once.
                if (LTDraftVideo(url)) [clips addObject:url];
            }
            if (clips.count != [media count]) [clips removeAllObjects];
        }
    }
    Class product = NSClassFromString(@"AWEVideoPublishDraftTempProductModel");
    SEL restore = NSSelectorFromString(@"restoreWithTaskId:");
    Method read = LTMethod(object_getClass(product), restore, "@24@0:8@16");
    NSURL *render = nil;
    if (read) {
        id saved = ((id (*)(id, SEL, id))method_getImplementation(read))(product, restore, task);
        render = LTDraftProduct(saved, task, directory);
    }
    if (!render && !sources.count && !extras.count) return nil;
    NSMutableDictionary *versions = [NSMutableDictionary dictionary];
    NSArray *files = [sources.array arrayByAddingObjectsFromArray:extras.array];
    if (musicFile) files = [files arrayByAddingObject:musicFile];
    for (NSURL *url in render ? [files arrayByAddingObject:render] : files) {
        NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:url.path error:NULL];
        if (!attrs.fileModificationDate || ![(NSNumber *)attrs[NSFileSize] unsignedLongLongValue]) return nil;
        versions[url.path] = @[attrs.fileModificationDate, @(attrs.fileSize), @(attrs.fileSystemFileNumber)];
    }
    id edit = LTObject(draft, @"recordVideoClipRangeJson");
    NSArray *ranges = LTDraftRanges(edit, clips.count);
    NSMutableDictionary *state = [@{@"sources":sources.array, @"extras":extras.array, @"clips":clips.copy, @"task":task.copy,
                                    @"versions":versions, @"ranges":ranges ?: @[]} mutableCopy];
    if (sounds.count && clips.count && (ranges.count || !edit || ([edit isKindOfClass:NSData.class] && ![edit length]))) {
        BOOL muted = LTFlag(draft, @"hasAbandonOriginalSound") || LTFlag(draft, @"hasMutedOriginalSoundForMusicExclusive");
        state[@"mix"] = @{@"sounds":sounds.copy, @"original":@(muted ? 0 : LTDraftGain(draft, @"voiceVolume"))};
    }
    if (LTDraftVideo(videoFile)) state[@"videoFile"] = videoFile;
    if (render) state[@"render"] = render;
    return state.copy;
}
