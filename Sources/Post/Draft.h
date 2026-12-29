#pragma once
#import "../ModelAccess.h"

static inline BOOL LTDraftText(id value) {
    return [value isKindOfClass:NSString.class] && [value length] && ![value isEqual:@"0"];
}

static inline NSString *LTDraftFile(NSString *home, NSString *folder, NSString *path) {
    if (!LTDraftText(home) || !LTDraftText(folder) || !LTDraftText(path) ||
        !home.isAbsolutePath || !folder.isAbsolutePath || !path.isAbsolutePath) return nil;
    if ([path.pathComponents containsObject:@".."] || [folder.pathComponents containsObject:@".."]) return nil;
    NSString *root = home.stringByResolvingSymlinksInPath;
    NSString *directory = folder.stringByResolvingSymlinksInPath;
    NSString *file = path.stringByResolvingSymlinksInPath;
    if (![directory hasPrefix:[root stringByAppendingString:@"/"]] ||
        ![file hasPrefix:[directory stringByAppendingString:@"/"]] ||
        ![@[@"mp4", @"mov", @"m4v", @"jpg", @"jpeg", @"png", @"heic", @"heif"] containsObject:file.pathExtension.lowercaseString]) return nil;
    return file;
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

static inline BOOL LTDraftVideo(NSURL *url) {
    return url && [@[@"mp4", @"mov", @"m4v"] containsObject:url.pathExtension.lowercaseString];
}

static inline NSURL *LTDraftSingleClip(NSDictionary *snapshot) {
    NSArray<NSURL *> *clips = snapshot[@"clips"];
    NSURL *url = clips.count == 1 ? clips.firstObject : nil;
    return url.isFileURL && LTDraftVideo(url) && ![url isEqual:snapshot[@"render"]] ? url : nil;
}

static inline NSURL *LTDraftLocalFile(id candidate, NSString *task, NSString *directory) {
    NSString *path = LTDraftPath(candidate);
    if (!path) return nil;
    if (!path.isAbsolutePath) {
        Class utils = NSClassFromString(@"AWEDraftUtils");
        SEL resolve = NSSelectorFromString(@"absolutePathFrom:taskID:");
        Method full = LTMethod(object_getClass(utils), resolve, "@32@0:8@16@24");
        if (!full) return nil;
        path = ((id (*)(id, SEL, id, id))method_getImplementation(full))(utils, resolve, path, task);
    }
    NSString *file = LTDraftFile(NSHomeDirectory(), directory, path);
    if (!file) return nil;
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:file error:NULL];
    return [attrs.fileType isEqual:NSFileTypeRegular] && attrs.fileSize ? [NSURL fileURLWithPath:file] : nil;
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
        if (![start isKindOfClass:NSNumber.class] || ![duration isKindOfClass:NSNumber.class] ||
            !isfinite(start.doubleValue) || !isfinite(duration.doubleValue) ||
            start.doubleValue < 0 || duration.doubleValue <= 0 ||
            start.doubleValue + duration.doubleValue > 86400) return nil;
        [result addObject:@[start, duration]];
    }
    return result.copy;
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
    for (NSString *key in @[@"videoFilePath", @"layoutVideoURL", @"livePhotoImageSourceUrl", @"livePhotoVideoSourceUrl"]) {
        NSURL *url = LTDraftLocalFile(LTObject(draft, key), task, directory);
        if (url) [sources addObject:url];
    }
    NSMutableArray *clips = [NSMutableArray array];
    SEL assets = NSSelectorFromString(@"videoAssestUrlsWithTaskID:");
    Method list = LTMethod(object_getClass(utils), assets, "@24@0:8@16");
    if (list) {
        id media = ((id (*)(id, SEL, id))method_getImplementation(list))(utils, assets, task);
        if ([media isKindOfClass:NSArray.class]) {
            for (id clip in media) {
                NSURL *url = LTDraftLocalFile(clip, task, directory);
                if (url) [sources addObject:url];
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
    if (!render && !sources.count) return nil;
    NSMutableDictionary *versions = [NSMutableDictionary dictionary];
    for (NSURL *url in render ? [sources.array arrayByAddingObject:render] : sources.array) {
        NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:url.path error:NULL];
        if (!attrs.fileModificationDate || !attrs.fileSize) return nil;
        versions[url.path] = @[attrs.fileModificationDate, @(attrs.fileSize), @(attrs.fileSystemFileNumber)];
    }
    NSArray *ranges = LTDraftRanges(LTObject(draft, @"recordVideoClipRangeJson"), clips.count);
    NSMutableDictionary *state = [@{@"sources":sources.array, @"clips":clips.copy, @"task":task.copy,
                                    @"versions":versions, @"ranges":ranges ?: @[]} mutableCopy];
    if (render) state[@"render"] = render;
    return state.copy;
}
