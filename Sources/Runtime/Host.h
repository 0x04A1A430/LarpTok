#pragma once
#import <Foundation/Foundation.h>

static inline BOOL LTIsTikTokHost(NSString *path, NSDictionary *info) {
    // Re-signing changes the bundle ID. Never initialize app UI in an extension.
    return [path.pathExtension isEqual:@"app"] && !info[@"NSExtension"] &&
        [info[@"CFBundleExecutable"] isEqual:@"TikTok"];
}
