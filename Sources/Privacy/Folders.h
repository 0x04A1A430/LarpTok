#pragma once
#import "ChatAccess.h"

// The inbox can insert non-chat rows. Resolve the current section index immediately before selection.
static inline NSInteger LTFolderIndex(id controller, NSString *chat, Class rowClass) {
    SEL count = NSSelectorFromString(@"numberOfItems");
    SEL item = NSSelectorFromString(@"modelAtIndex:");
    Method size = LTMethod(object_getClass(controller), count, "q16@0:8");
    Method getter = LTMethod(object_getClass(controller), item, "@24@0:8q16");
    if (!chat.length || !size || !getter || !rowClass) return NSNotFound;
    NSInteger total = ((NSInteger (*)(id, SEL))method_getImplementation(size))(controller, count);
    if (total < 1 || total > 10000) return NSNotFound;
    for (NSInteger i = 0; i < total; i++) {
        id row = ((id (*)(id, SEL, NSInteger))method_getImplementation(getter))(controller, item, i);
        if (![row isKindOfClass:rowClass]) continue;
        if ([chat isEqual:LTChatID(LTObject(row, @"model"))]) return i;
    }
    return NSNotFound;
}

static inline NSString *LTFolderName(NSString *input, NSArray *names) {
    if (![input isKindOfClass:NSString.class]) return nil;
    NSString *name = [input stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!name.length || name.length > 40 || [name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].length) return nil;
    for (NSString *old in names) if ([name caseInsensitiveCompare:old] == NSOrderedSame) return nil;
    return name;
}

static inline NSDictionary<NSString *, NSNumber *> *LTFolderMembership(NSArray *names, NSDictionary *folders) {
    NSMutableDictionary *index = [NSMutableDictionary dictionary];
    for (NSUInteger i = 0; i < names.count; i++) {
        NSArray *items = folders[names[i]];
        if (![items isKindOfClass:NSArray.class]) continue;
        for (id identifier in items) {
            if ([identifier isKindOfClass:NSString.class] && [identifier length] && !index[identifier])
                index[identifier] = @(i);
        }
    }
    return index;
}

static inline void LTFolderMove(NSMutableDictionary *folders, NSString *chat, NSString *destination) {
    if (!chat.length || (destination && !folders[destination])) return;
    for (NSString *name in folders.allKeys) {
        NSMutableArray *items = [folders[name] mutableCopy];
        [items removeObject:chat];
        if ([name isEqual:destination]) [items addObject:chat];
        folders[name] = items;
    }
}
