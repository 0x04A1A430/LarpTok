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

static inline NSArray<NSURL *> *LTDraftURLs(id draft) {
    NSString *task = LTObject(draft, @"taskID");
    if (!LTDraftText(task) || [task containsString:@"/"] || [task isEqual:@"."] || [task isEqual:@".."]) return @[];
    Class utils = NSClassFromString(@"AWEDraftUtils");
    SEL folder = NSSelectorFromString(@"draftFolderFromTaskId:");
    Method get = LTMethod(object_getClass(utils), folder, "@24@0:8@16");
    if (!get) return @[];
    NSString *directory = ((id (*)(id, SEL, id))method_getImplementation(get))(utils, folder, task);
    if (!LTDraftText(directory)) return @[];
    NSMutableOrderedSet *candidates = [NSMutableOrderedSet orderedSet];
    for (NSString *key in @[@"videoFilePath", @"layoutVideoURL", @"livePhotoImageSourceUrl", @"livePhotoVideoSourceUrl"]) {
        NSString *path = LTDraftPath(LTObject(draft, key));
        if (path) [candidates addObject:path];
    }
    // Do not export cached clips belonging to a remixed post.
    BOOL remix = LTFlag(draft, @"isStoryRemix");
    for (NSString *key in @[@"duetSourceVideoFilename", @"reactSourceVideoFilename", @"stitchSourceVideoFileName",
                             @"duetSourceAwemeJSON", @"reactSourceAwemeJSON", @"stitchSourceAwemeJSON"]) {
        if (LTDraftText(LTObject(draft, key))) remix = YES;
    }
    SEL assets = NSSelectorFromString(@"videoAssestUrlsWithTaskID:");
    Method list = LTMethod(object_getClass(utils), assets, "@24@0:8@16");
    if (list && !remix) {
        id clips = ((id (*)(id, SEL, id))method_getImplementation(list))(utils, assets, task);
        if ([clips isKindOfClass:NSArray.class]) for (id clip in clips) {
            NSString *path = LTDraftPath(clip);
            if (path) [candidates addObject:path];
        }
    }
    SEL resolve = NSSelectorFromString(@"absolutePathFrom:taskID:");
    Method full = LTMethod(object_getClass(utils), resolve, "@32@0:8@16@24");
    NSMutableOrderedSet *urls = [NSMutableOrderedSet orderedSet];
    for (NSString *candidate in candidates) {
        NSString *path = candidate;
        if (!path.isAbsolutePath && full)
            path = ((id (*)(id, SEL, id, id))method_getImplementation(full))(utils, resolve, path, task);
        NSString *file = LTDraftFile(NSHomeDirectory(), directory, path);
        if (!file) continue;
        NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:file error:NULL];
        if ([attrs.fileType isEqual:NSFileTypeRegular] && attrs.fileSize)
            [urls addObject:[NSURL fileURLWithPath:file]];
    }
    return urls.array;
}
