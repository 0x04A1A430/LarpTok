#pragma once
#import <Foundation/Foundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "Clip.h"
#import "../Privacy/ChatAccess.h"

static inline NSString *LTVoiceTarget(id page, BOOL comments) {
    if (!comments) return LTChatID(page);
    id post = LTObject(LTObject(page, @"model"), @"itemID");
    return [post isKindOfClass:NSString.class] && [post length] && ![post isEqual:@"0"] ? [post copy] : nil;
}

static inline BOOL LTVoiceAcceptsAudio(NSArray<NSString *> *identifiers) {
    for (NSString *identifier in identifiers) {
        if (![identifier isKindOfClass:NSString.class] || !identifier.length) continue;
        UTType *type = [UTType typeWithIdentifier:identifier];
        if ([type conformsToType:UTTypeAudio] && [UTTypeMPEG4Audio conformsToType:type]) return YES;
    }
    return NO;
}

static inline NSItemProvider *LTVoiceAttachment(NSData *data) {
    if (!LTVoiceClipboardSize(data.length)) return nil;
    NSItemProvider *provider = [NSItemProvider new];
    provider.suggestedName = @"Voice.m4a";
    // The exported temp file is removed on dismissal. The provider owns its
    // bytes until the receiving control has finished loading the attachment.
    [provider registerDataRepresentationForTypeIdentifier:UTTypeMPEG4Audio.identifier
        visibility:NSItemProviderRepresentationVisibilityOwnProcess
        loadHandler:^NSProgress *(void (^complete)(NSData *, NSError *)) {
            complete(data, nil);
            return nil;
        }];
    return provider;
}
