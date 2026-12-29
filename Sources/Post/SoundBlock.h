#pragma once
#import <Foundation/Foundation.h>

static inline NSString *LTSoundID(id value) {
    NSString *text = [value isKindOfClass:NSNumber.class] ? [value stringValue] : value;
    if (![text isKindOfClass:NSString.class] || !text.length || text.length > 20) return nil;
    uint64_t number = 0;
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if (c < '0' || c > '9') return nil;
        unsigned digit = c - '0';
        if (number > (UINT64_MAX - digit) / 10) return nil;
        number = number * 10 + digit;
    }
    return number ? text : nil;
}

static inline NSArray<NSString *> *LTSoundEntries(NSString *raw) {
    return [raw componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] ?: @[];
}

static inline NSString *LTUpdateSounds(NSString *raw, NSString *track, BOOL blocked) {
    if (!LTSoundID(track)) return raw;
    NSMutableArray *entries = [LTSoundEntries(raw) mutableCopy];
    [entries removeObject:@""];
    if (blocked) {
        if (![entries containsObject:track]) [entries addObject:track];
    } else {
        [entries removeObject:track];
    }
    return [entries componentsJoinedByString:@"\n"];
}

static inline BOOL LTSoundBlocked(NSString *track) {
    NSString *raw = [NSUserDefaults.standardUserDefaults stringForKey:@"larptok.feed.sounds"];
    return LTSoundID(track) && [LTSoundEntries(raw) containsObject:track];
}

static inline void LTSetSoundBlocked(NSString *track, BOOL blocked) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSString *key = @"larptok.feed.sounds";
    NSString *raw = [prefs stringForKey:key];
    NSString *next = LTUpdateSounds(raw, track, blocked);
    if (next && ![next isEqual:raw]) {
        [prefs setObject:next forKey:key];
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTFeedRulesChanged" object:nil];
    }
}

void LTInstallSoundBlock(void);
