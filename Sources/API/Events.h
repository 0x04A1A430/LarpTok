#pragma once
#import <Foundation/Foundation.h>

// Only fixed event names leave the device. Never serialize a URL, exception or user field.
static inline NSString *LTEventKind(NSString *key) {
    static NSDictionary *kinds;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary *groups = @{
            @"ok": @"menu.shown media.photos media.files media.shared media.embedCopied media.hdVerified media.previewShown player.pipStarted player.audioStarted chat.readAll.refreshed voice.exported voice.imported",
            @"error": @"media.failed media.photosError media.shareError media.hdRejected media.cleanupError media.http403 media.http404 media.http429 media.http5xx media.timeout media.offline media.invalidData player.pipFailed player.audioFailed player.audioRestoreError chat.readAll.unverified chat.readAll.error comments.expandUnavailable voice.exportError voice.importError voice.restoreError voice.cleanupError batches.cleanupError",
            @"cancel": @"media.cancelled media.shareCancelled media.filesCancelled chat.readAll.contextChanged",
            @"call": @"menu.account menu.accountTap player.pipPrepared player.pipRequested player.backgroundRequested player.audioOnlyRequested player.end player.speed player.display media.export media.downloaded profile.info profile.background profile.editBackground chat.readAll chat.saveMedia chat.lock chat.preview comments.translate comments.keepVideo comments.expandAll comments.hideAI comments.style comments.longInput glass.attached glass.deferred story.ring story.actions voice.render profile.followPage chat.replyReadRequested chat.readNowRequested feed.checked feed.hidden confirm.refreshFeed confirm.refreshInbox"
        };
        NSMutableDictionary *map = [NSMutableDictionary dictionary];
        for (NSString *kind in groups)
            for (NSString *name in [groups[kind] componentsSeparatedByString:@" "]) map[name] = kind;
        kinds = map.copy;
    });
    return kinds[key];
}

static inline NSString *LTLogVersion(NSString *value) {
    if (![value isKindOfClass:NSString.class] || !value.length || value.length > 20 ||
        [value rangeOfString:@"^[0-9]{1,6}([.][0-9]{1,6}){0,3}\\z" options:NSRegularExpressionSearch].location == NSNotFound)
        return @"0";
    return value;
}

static inline NSData *LTEventPayload(NSDictionary<NSString *, NSNumber *> *counts, NSString *session,
                                     NSString *ios, NSString *app, NSString *version) {
    if (session.length != 8 || [session rangeOfString:@"^[a-f0-9A-F]{8}$" options:NSRegularExpressionSearch].location == NSNotFound)
        return nil;
    NSMutableArray *events = [NSMutableArray array];
    for (NSString *key in [counts.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        NSString *kind = LTEventKind(key);
        NSInteger n = counts[key].integerValue;
        if (!kind || !n) continue;
        [events addObject:@[key, n < 0 ? @"missing" : kind, @(n < 0 ? 1 : MIN(n, 999999))]];
    }
    if (!events.count) return nil;
    NSDictionary *body = @{@"app": @"LarpTok", @"schema": @1, @"session": session,
        @"sentAt": @((long long)NSDate.date.timeIntervalSince1970),
        @"ios": LTLogVersion(ios), @"tiktok": LTLogVersion(app), @"version": LTLogVersion(version), @"events": events};
    NSData *data = [NSJSONSerialization dataWithJSONObject:body options:0 error:NULL];
    return data.length <= 3900 ? data : nil;
}
