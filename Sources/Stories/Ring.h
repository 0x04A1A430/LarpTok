#pragma once
#import "../ModelAccess.h"

static inline unsigned LTRingRGB(NSInteger choice) {
    static const unsigned palette[] = {0, 0xFF397E, 0x00CDBF, 0x995BFF, 0xFF871F, 0x25C86A};
    return choice > 0 && choice < (NSInteger)(sizeof(palette) / sizeof(*palette)) ? palette[choice] : 0;
}

static inline void LTRegisterRing(NSUserDefaults *prefs) {
    unsigned legacy = LTRingRGB([prefs integerForKey:@"larptok.story.ring"]);
    [prefs registerDefaults:@{@"larptok.story.customRing": @(legacy != 0),
                              @"larptok.story.ringRGB": @(legacy ?: 0xAD0001)}];
}

static inline BOOL LTRingNumber(id target, NSString *name, NSUInteger *result) {
    SEL sel = NSSelectorFromString(name);
    Method getter = LTMethod(object_getClass(target), sel, "Q16@0:8");
    if (!getter) return NO;
    *result = ((NSUInteger(*)(id,SEL))method_getImplementation(getter))(target, sel);
    return YES;
}

static inline BOOL LTUnseenStory(id owner) {
    id model = LTObject(owner, @"avatarViewModel");
    id user = LTObject(owner, @"user");
    if (!user || LTObject(model, @"user") != user) return NO;
    NSUInteger count = 0;
    return LTRingNumber(model, @"unviewedStoryCount", &count) && count > 0 && count != NSNotFound;
}

// Other avatar badges (including live broadcasts) use the same ring view.
static inline id LTStoryAdapter(id node, id avatar, Class storyClass) {
    NSUInteger tag;
    NSDictionary *adapters = LTObject(avatar, @"adapters");
    if (![adapters isKindOfClass:NSDictionary.class] || !LTRingNumber(node, @"businessTag", &tag)) return nil;
    for (id adapter in adapters.allValues) {
        NSUInteger candidate;
        if ([adapter isKindOfClass:storyClass] && LTRingNumber(adapter, @"businessTag", &candidate) &&
            candidate == tag) return adapter;
    }
    return nil;
}
