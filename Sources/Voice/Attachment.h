#pragma once
#import <Foundation/Foundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "Clip.h"

static inline BOOL LTVoiceAcceptsAudio(NSArray<NSString *> *identifiers) {
    for (NSString *identifier in identifiers) {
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
