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
        ![@[@"mp4", @"mov"] containsObject:file.pathExtension.lowercaseString]) return nil;
    return file;
}

static inline NSURL *LTDraftURL(id draft) {
    NSString *task = LTObject(draft, @"taskID");
    NSString *path = LTObject(draft, @"videoFilePath");
    if (!LTDraftText(task) || ![task.lastPathComponent isEqual:task] || [task isEqual:@"."] ||
        [task isEqual:@".."] || !LTDraftText(path)) return nil;
    Class utils = NSClassFromString(@"AWEDraftUtils");
    SEL folder = NSSelectorFromString(@"draftFolderFromTaskId:");
    Method get = LTMethod(object_getClass(utils), folder, "@24@0:8@16");
    if (!get) return nil;
    NSString *directory = ((id (*)(id, SEL, id))method_getImplementation(get))(utils, folder, task);
    if (!path.isAbsolutePath) {
        SEL resolve = NSSelectorFromString(@"absolutePathFrom:taskID:");
        Method full = LTMethod(object_getClass(utils), resolve, "@32@0:8@16@24");
        if (!full) return nil;
        path = ((id (*)(id, SEL, id, id))method_getImplementation(full))(utils, resolve, path, task);
    }
    NSString *file = LTDraftFile(NSHomeDirectory(), directory, path);
    if (!file) return nil;
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:file error:nil];
    if (![attrs.fileType isEqual:NSFileTypeRegular] || !attrs.fileSize) return nil;
    return [NSURL fileURLWithPath:file];
}
