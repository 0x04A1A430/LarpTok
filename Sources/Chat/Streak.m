#import "../Runtime.h"
#import "StreakAuto.h"
#import "../Feed/Author.h"

extern UIViewController *LTVisibleChatPage(NSString *identifier);
extern void LTShowStreakHub(void);
extern NSMutableDictionary *LTStreakEntries(NSString *account);
extern void LTStreakClearSavedEntries(void);

static NSTimer *pending;
static __weak UILabel *activeBanner;
static __weak id currentStreak;
static __weak UIViewController *currentPage;
static __weak id currentModel;
static __weak id streakSection;
static NSMutableDictionary<NSString *, NSDictionary *> *conversationRetries;
static CFAbsoluteTime lastInboxScan;
static void refreshReminders(void);

static BOOL tracking(void) {
    return LTEnabled(@"chat.streakReminder") || LTEnabled(@"chat.streakAuto");
}

static NSString *ltStreakString(id value) {
    if ([value isKindOfClass:NSString.class] && [value length] && [value length] <= 256) return [value copy];
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value stringValue];
    return nil;
}

static NSString *ltConversationPeer(id conversation, NSString *account, NSString *chat) {
    if (!conversation || !account.length || !chat.length) return nil;
    NSString *peer = ltStreakString(LTObject(conversation, @"peerUserID"));
    if (!peer.length) peer = ltStreakString(LTObject(LTObject(conversation, @"peerUser"), @"userID"));
    NSString *current = ltStreakString(LTObject(conversation, @"currentUserID"));
    NSString *conversationID = ltStreakString(LTObject(conversation, @"conversationID"));
    if (!conversationID.length) conversationID = ltStreakString(LTObject(conversation, @"conversationId"));
    if (!peer.length || [peer isEqual:account] || ![account isEqual:current] ||
        (conversationID.length && ![chat isEqual:conversationID]) ||
        LTFlag(conversation, @"isSpamConversation") || LTFlag(conversation, @"isClientMockGenerated") ||
        LTFlag(conversation, @"isPreviewMode") || LTFlag(conversation, @"isPermanentBanned")) return nil;
    Class cls = NSClassFromString(@"AWEIMChatModel");
    SEL session = NSSelectorFromString(@"oneToOneSessionIDOfPeerID:currentUserID:");
    Method getter = LTMethod(object_getClass(cls), session, "@32@0:8q16q24");
    if (!getter || peer.longLongValue <= 0 || account.longLongValue <= 0) return nil;
    id expected = ((id (*)(id, SEL, long long, long long))method_getImplementation(getter))(
        cls, session, peer.longLongValue, account.longLongValue);
    return [chat isEqual:expected] ? peer.copy : nil;
}

static NSString *directPeer(UIViewController *page, NSString *account, NSString *chat) {
    if (![chat isEqual:LTChatID(page)] || LTFlag(page, @"didLeaveConversation")) return nil;
    return ltConversationPeer(LTObject(page, @"conversation"), account, chat);
}

static NSString *ltStreakChatID(id object) {
    NSString *chat = LTChatID(object);
    if (chat.length) return chat;
    id conversation = LTObject(object, @"conversation");
    chat = ltStreakString(LTObject(object, @"conversationID")) ?:
           ltStreakString(LTObject(conversation, @"conversationID"));
    return chat;
}

static id ltStreakPeerUser(id object) {
    return LTObject(LTObject(object, @"conversation"), @"peerUser") ?: LTObject(object, @"peerUser");
}

static NSString *ltStreakPeer(id object) {
    id conversation = LTObject(object, @"conversation");
    NSArray *keys = @[@"peerUserID", @"toUserID", @"targetUserID", @"otherUserID"];
    for (id source in @[conversation ?: NSNull.null, object ?: NSNull.null]) {
        if (![source isKindOfClass:NSObject.class]) continue;
        for (NSString *key in keys) {
            NSString *value = ltStreakString(LTObject(source, key));
            if (value.length) return value;
        }
    }
    id user = ltStreakPeerUser(object);
    return ltStreakString(LTObject(user, @"userID")) ?: ltStreakString(LTObject(user, @"uid"));
}

static BOOL ltStreakSignatureAccepts(id target, SEL selector, char result, const char *args) {
    if (!target || !selector || ![target respondsToSelector:selector]) return NO;
    NSMethodSignature *signature = [target methodSignatureForSelector:selector];
    size_t count = args ? strlen(args) : 0;
    if (!signature || signature.numberOfArguments != count + 2) return NO;
    const char *returnType = signature.methodReturnType;
    while (returnType && *returnType && strchr("rnNoORV", *returnType)) returnType++;
    if (result && (!returnType || returnType[0] != result)) return NO;
    for (size_t i = 0; i < count; i++) {
        const char *argument = [signature getArgumentTypeAtIndex:i + 2];
        while (argument && *argument && strchr("rnNoORV", *argument)) argument++;
        char type = argument ? argument[0] : 0;
        if (args[i] == 'q') {
            if (!type || !strchr("qQlLiIsScCB", type)) return NO;
        } else if (type != args[i]) {
            return NO;
        }
    }
    return YES;
}

static id ltStreakCall(id target, NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    if (!ltStreakSignatureAccepts(target, selector, '@', "")) return nil;
    IMP implementation = class_getMethodImplementation(object_getClass(target), selector);
    if (!implementation) return nil;
    @try {
        return ((id (*)(id, SEL))implementation)(target, selector);
    } @catch (__unused NSException *error) {
        return nil;
    }
}

static id ltStreakCallObject(id target, NSString *selectorName, id argument) {
    SEL selector = NSSelectorFromString(selectorName);
    if (!ltStreakSignatureAccepts(target, selector, '@', "@")) return nil;
    IMP implementation = class_getMethodImplementation(object_getClass(target), selector);
    if (!implementation) return nil;
    @try {
        return ((id (*)(id, SEL, id))implementation)(target, selector, argument);
    } @catch (__unused NSException *error) {
        return nil;
    }
}

static id ltStreakCallObjects(id target, NSString *selectorName, id first, id second) {
    SEL selector = NSSelectorFromString(selectorName);
    if (!ltStreakSignatureAccepts(target, selector, '@', "@@")) return nil;
    IMP implementation = class_getMethodImplementation(object_getClass(target), selector);
    if (!implementation) return nil;
    @try {
        return ((id (*)(id, SEL, id, id))implementation)(target, selector, first, second);
    } @catch (__unused NSException *error) {
        return nil;
    }
}

static id ltStreakCallLongLong(id target, NSString *selectorName, id argument, long long value) {
    SEL selector = NSSelectorFromString(selectorName);
    if (!ltStreakSignatureAccepts(target, selector, '@', "@q")) return nil;
    IMP implementation = class_getMethodImplementation(object_getClass(target), selector);
    if (!implementation) return nil;
    @try {
        return ((id (*)(id, SEL, id, long long))implementation)(target, selector, argument, value);
    } @catch (__unused NSException *error) {
        return nil;
    }
}

static id ltStreakShared(NSArray<NSString *> *classes, NSArray<NSString *> *selectors) {
    for (NSString *name in classes) {
        Class cls = NSClassFromString(name);
        if (!cls) continue;
        for (NSString *selectorName in selectors) {
            id value = ltStreakCall((id)cls, selectorName);
            if (value) return value;
        }
    }
    return nil;
}

static id ltResolveConversation(NSString *chat) {
    if (!chat.length) return nil;
    id cache = ltStreakShared(@[@"AWEIMCoreConversationUtil"],
                              @[@"conversationCache", @"sharedInstance", @"shared"]);
    for (id target in @[cache ?: NSNull.null, NSClassFromString(@"AWEIMCoreConversationUtil") ?: NSNull.null]) {
        if (target == NSNull.null) continue;
        id conversation = ltStreakCallObject(target, @"getConversationWithConversationId:", chat);
        if (conversation) return conversation;
    }
    Class util = NSClassFromString(@"AWEIMCoreConversationUtil");
    if (util) {
        id conversation = ltStreakCallObjects((id)util, @"getConversationWithID:options:", chat, nil);
        if (conversation) return conversation;
    }
    id manager = ltStreakShared(@[@"AWEIMConversationManager"], @[@"sharedInstance", @"sharedManager", @"shared"]);
    for (id target in @[manager ?: NSNull.null, NSClassFromString(@"AWEIMConversationManager") ?: NSNull.null]) {
        if (target == NSNull.null) continue;
        for (NSString *selectorName in @[@"conversationWithID:", @"conversationForID:",
                                         @"getConversationWithID:", @"conversationWithIdentifier:"]) {
            id conversation = ltStreakCallObject(target, selectorName, chat);
            if (conversation) return conversation;
        }
    }
    Class utility = NSClassFromString(@"IESIMConversationUtility");
    if (utility) {
        id conversation = ltStreakCallObject((id)utility, @"conversationForIdentifier:", chat);
        if (conversation) return conversation;
    }
    return nil;
}

static NSString *ltStreakTitle(id object, id peerUser, NSString *oldTitle) {
    NSArray *keys = @[@"authorHandle", @"uniqueId", @"unique_id", @"shortId", @"nickname", @"displayName", @"name", @"title"];
    for (id source in @[peerUser ?: NSNull.null, object ?: NSNull.null]) {
        if (![source isKindOfClass:NSObject.class]) continue;
        for (NSString *key in keys) {
            NSString *value = ltStreakString(LTObject(source, key));
            if (!value.length) continue;
            if ([key isEqual:@"authorHandle"] || [key isEqual:@"uniqueId"] || [key isEqual:@"unique_id"] || [key isEqual:@"shortId"])
                return [@"@" stringByAppendingString:value];
            return value;
        }
    }
    id conversation = LTObject(object, @"conversation");
    for (NSString *key in keys) {
        NSString *value = ltStreakString(LTObject(conversation, key));
        if (value.length) return value;
    }
    return oldTitle.length ? oldTitle : LTTitle(@"Чат без названия", @"Untitled chat");
}

static id ltFindStreakModel(id object, NSUInteger depth, NSMutableSet *seen) {
    if (!object || depth > 3) return nil;
    if ([object isKindOfClass:NSArray.class]) {
        NSUInteger limit = MIN((NSUInteger)40, [(NSArray *)object count]);
        for (NSUInteger i = 0; i < limit; i++) {
            id found = ltFindStreakModel([(NSArray *)object objectAtIndex:i], depth + 1, seen);
            if (found) return found;
        }
        return nil;
    }
    if (![object isKindOfClass:NSObject.class] || [object isKindOfClass:NSString.class] ||
        [object isKindOfClass:NSNumber.class] || [object isKindOfClass:NSDate.class] ||
        [object isKindOfClass:NSDictionary.class]) return nil;
    NSValue *key = [NSValue valueWithPointer:(__bridge void *)object];
    if ([seen containsObject:key]) return nil;
    [seen addObject:key];
    if (LTStreakTime(object, @"endAtTime") > 0 && LTStreakTime(object, @"remindAtTime") > 0) return object;
    for (NSString *name in @[@"streakModel", @"streakInfo", @"streak", @"conversationStreak", @"streakData", @"localStreak"]) {
        id value = LTObject(object, name);
        if (!value || value == object) continue;
        id found = ltFindStreakModel(value, depth + 1, seen);
        if (found) return found;
    }
    Class cls = object_getClass(object);
    int levels = 0;
    while (cls && cls != NSObject.class && levels++ < 3) {
        unsigned int count = 0;
        Method *methods = class_copyMethodList(cls, &count);
        for (unsigned int i = 0; i < count; i++) {
            Method method = methods[i];
            if (method_getNumberOfArguments(method) != 2) continue;
            const char *encoding = method_getTypeEncoding(method);
            if (!encoding || encoding[0] != '@') continue;
            SEL sel = method_getName(method);
            NSString *selector = [NSString stringWithUTF8String:sel_getName(sel)] ?: @"";
            if ([selector hasPrefix:@"set"] ||
                [selector rangeOfString:@"streak" options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
            if ([selector rangeOfString:@"URL" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [selector containsString:@"Icon"] || [selector containsString:@"Animation"] ||
                [selector containsString:@"Config"] || [selector containsString:@"Experiment"] ||
                [selector containsString:@"Guide"]) continue;
            id value = nil;
            @try {
                value = ((id (*)(id, SEL))method_getImplementation(method))(object, sel);
            } @catch (__unused NSException *error) { value = nil; }
            if (!value || value == object) continue;
            id found = ltFindStreakModel(value, depth + 1, seen);
            if (found) { free(methods); return found; }
        }
        free(methods);
        cls = class_getSuperclass(cls);
    }
    return nil;
}

static NSInteger ltPositiveNumber(id object) {
    if ([object isKindOfClass:NSNumber.class]) {
        double value = [(NSNumber *)object doubleValue];
        return value >= 1 && value <= 100000 ? (NSInteger)value : 0;
    }
    if ([object isKindOfClass:NSString.class]) {
        NSString *text = [(NSString *)object stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!text.length || text.length > 6) return 0;
        NSCharacterSet *nonDigits = [NSCharacterSet decimalDigitCharacterSet].invertedSet;
        if ([text rangeOfCharacterFromSet:nonDigits].location != NSNotFound) return 0;
        NSInteger value = text.integerValue;
        return value >= 1 && value <= 100000 ? value : 0;
    }
    return 0;
}

// Inbox cells expose the streak count through fields whose names vary between
// TikTok builds (streak, fire, flame, spark). Walk only matching accessors and
// ivars with a hard bound so a single model can never stall the inbox scan.
static NSInteger ltInboxStreakCount(id object, NSUInteger depth, NSMutableSet *seen) {
    if (!object || depth > 2 || ![object isKindOfClass:NSObject.class] ||
        [object isKindOfClass:NSString.class] || [object isKindOfClass:NSNumber.class] ||
        [object isKindOfClass:NSDate.class] || [object isKindOfClass:NSDictionary.class]) return 0;
    NSValue *key = [NSValue valueWithPointer:(__bridge void *)object];
    if ([seen containsObject:key]) return 0;
    [seen addObject:key];
    NSArray<NSString *> *words = @[@"streak", @"flame", @"fire", @"spark"];
    for (NSString *word in words) {
        for (NSString *name in @[[word stringByAppendingString:@"Count"],
                                 [word stringByAppendingString:@"Days"],
                                 [word stringByAppendingString:@"Day"],
                                 [word stringByAppendingString:@"Num"],
                                 [word stringByAppendingString:@"Value"],
                                 [word stringByAppendingString:@"Level"],
                                 [word stringByAppendingString:@"_count"],
                                 [word stringByAppendingString:@"_days"],
                                 [word stringByAppendingString:@"_day"], word]) {
            id value = LTObject(object, name);
            NSInteger number = ltPositiveNumber(value);
            if (number) return number;
            if (value && value != object) {
                number = ltInboxStreakCount(value, depth + 1, seen);
                if (number) return number;
            }
        }
    }
    // The count can live inside the conversation or a nested info/model wrapper.
    // Follow only those known containers so recursion cannot fan out through the graph.
    for (NSString *name in @[@"conversation", @"chat", @"model", @"info", @"ext", @"localStreak"]) {
        id value = LTObject(object, name);
        if (!value || value == object) continue;
        NSInteger number = ltInboxStreakCount(value, depth + 1, seen);
        if (number) return number;
    }
    Class cls = object_getClass(object);
    int levels = 0;
    while (cls && cls != NSObject.class && levels++ < 3) {
        unsigned int count = 0;
        Method *methods = class_copyMethodList(cls, &count);
        for (unsigned int i = 0; i < count; i++) {
            Method method = methods[i];
            if (method_getNumberOfArguments(method) != 2) continue;
            SEL sel = method_getName(method);
            NSString *selector = [NSString stringWithUTF8String:sel_getName(sel)] ?: @"";
            NSString *lower = selector.lowercaseString;
            if ([selector hasPrefix:@"set"]) continue;
            BOOL match = NO;
            for (NSString *word in words)
                if ([lower rangeOfString:word].location != NSNotFound) { match = YES; break; }
            if (!match) continue;
            const char *encoding = method_getTypeEncoding(method);
            if (!encoding) continue;
            char result = encoding[0];
            IMP imp = method_getImplementation(method);
            if (!imp) continue;
            if (result == 'q' || result == 'Q' || result == 'i' || result == 'I' || result == 'l' || result == 'L') {
                long long value = 0;
                @try {
                    if (result == 'q' || result == 'l') value = ((long long(*)(id, SEL))imp)(object, sel);
                    else if (result == 'i') value = ((int(*)(id, SEL))imp)(object, sel);
                    else if (result == 'I') value = ((unsigned int(*)(id, SEL))imp)(object, sel);
                    else value = ((unsigned long(*)(id, SEL))imp)(object, sel);
                } @catch (__unused NSException *error) { value = 0; }
                if (value >= 1 && value <= 100000) { free(methods); return (NSInteger)value; }
            } else if (result == 'd' || result == 'f') {
                double value = 0;
                @try {
                    value = result == 'd' ? ((double(*)(id, SEL))imp)(object, sel) :
                        ((float(*)(id, SEL))imp)(object, sel);
                } @catch (__unused NSException *error) { value = 0; }
                if (value >= 1 && value <= 100000) { free(methods); return (NSInteger)value; }
            } else if (result == '@') {
                id value = nil;
                @try {
                    value = ((id(*)(id, SEL))method_getImplementation(method))(object, sel);
                } @catch (__unused NSException *error) { value = nil; }
                NSInteger number = ltPositiveNumber(value);
                if (!number && value && value != object)
                    number = ltInboxStreakCount(value, depth + 1, seen);
                if (number) { free(methods); return number; }
            }
        }
        free(methods);
        unsigned int ivars = 0;
        Ivar *list = class_copyIvarList(cls, &ivars);
        for (unsigned int i = 0; i < list && i < ivars; i++) {
            const char *name = ivar_getName(list[i]);
            const char *type = ivar_getTypeEncoding(list[i]);
            if (!name || !type) continue;
            NSString *lower = [[NSString stringWithUTF8String:name] ?: @"" lowercaseString];
            BOOL match = NO;
            for (NSString *word in words)
                if ([lower rangeOfString:word].location != NSNotFound) { match = YES; break; }
            if (!match) continue;
            NSInteger number = 0;
            if (type[0] == '@') {
                id value = object_getIvar(object, list[i]);
                number = ltPositiveNumber(value);
                if (!number && value && value != object)
                    number = ltInboxStreakCount(value, depth + 1, seen);
            } else if (strchr("qQiIlL", type[0])) {
                ptrdiff_t offset = ivar_getOffset(list[i]);
                const uint8_t *bytes = (__bridge const void *)object;
                if (type[0] == 'i') number = ltPositiveNumber(@(*(const int *)(bytes + offset)));
                else if (type[0] == 'I') number = ltPositiveNumber(@(*(const unsigned int *)(bytes + offset)));
                else if (type[0] == 'q') number = ltPositiveNumber(@(*(const long long *)(bytes + offset)));
                else number = ltPositiveNumber(@(*(const unsigned long long *)(bytes + offset)));
            }
            if (number) { free(list); return number; }
        }
        free(list);
        cls = class_getSuperclass(cls);
    }
    return 0;
}

static BOOL ltStreakEntryAdvanced(NSUserDefaults *prefs, NSString *account, NSDictionary *entries,
                                  NSString *chat, NSTimeInterval end) {
    if (!(end > 0) || !chat.length) return NO;
    NSDictionary *old = entries[chat];
    if ([old isKindOfClass:NSDictionary.class] &&
        [old[@"start"] doubleValue] == end && [old[@"end"] doubleValue] > end) return YES;
    return LTStreakSendClaimed(prefs, account, chat, end);
}

static NSDictionary *ltStreakRow(NSString *title, NSString *chat, NSTimeInterval end, NSString *peer, NSTimeInterval start) {
    return @{@"title": [(title ?: @"") copy], @"chat": [(chat ?: @"") copy], @"end": @(end),
             @"peer": [(peer ?: @"") copy], @"start": @(start)};
}

static NSString *ltContactTitle(id contact, UIViewController *page, NSString *fallback) {
    NSString *handle = LTAuthorHandle(contact);
    if (handle.length) return [@"@" stringByAppendingString:handle];
    for (id candidate in @[LTObject(contact, @"displayName"), LTObject(contact, @"nickname"),
                           page.navigationItem.title, page.title, fallback]) {
        if ([candidate isKindOfClass:NSString.class] && [candidate length]) return candidate;
    }
    return fallback;
}

static BOOL ltHarvestLite(id chat, NSString *identifier, NSString *title, NSString *peer,
                          NSMutableDictionary *entries, NSString *account, NSTimeInterval now) {
    if (!chat || !identifier.length || !account.length || !entries) return NO;
    NSDictionary *locks = [NSUserDefaults.standardUserDefaults dictionaryForKey:LTChatKey];
    if (LTNeedsChatLock(locks, identifier)) return NO;
    NSDictionary *old = entries[identifier];
    NSTimeInterval end = [old[@"end"] doubleValue];
    NSTimeInterval start = [old[@"start"] doubleValue];
    if (!(end > now) || !(start > 0) || start >= end || end - start > 86400) {
        end = now + 86400;
        start = now;
    }
    if (!title.length) title = old[@"title"] ?: LTTitle(@"Чат без названия", @"Untitled chat");
    if (!peer) peer = old[@"peer"] ?: @"";
    NSDictionary *row = ltStreakRow(title, identifier, end, peer, start);
    if ([old isEqual:row]) return NO;
    entries[identifier] = row;
    return YES;
}

static BOOL ltHarvestModel(id model, NSString *chat, NSString *title, NSString *peer,
                           NSMutableDictionary *entries, NSString *account, NSTimeInterval now) {
    if (!model || !chat.length || !account.length || !entries) return NO;
    if (LTFlag(model, @"isFakeModel") || LTFlag(model, @"isEmptyModel")) return NO;
    NSTimeInterval end = LTStreakTime(model, @"endAtTime");
    NSTimeInterval start = LTStreakTime(model, @"remindAtTime");
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    if (ltStreakEntryAdvanced(prefs, account, entries, chat, end)) return NO;
    if (!(end > now) || end > now + 86400 || !LTFlag(model, @"validityPeriod")) return NO;
    if (!(start > 0) || start >= end) start = end - 86400;
    if (end - start > 86400) start = end - 86400;
    NSDictionary *locks = [prefs dictionaryForKey:LTChatKey];
    if (LTNeedsChatLock(locks, chat)) return NO;
    NSDictionary *old = entries[chat];
    if (!title.length) title = old[@"title"];
    if (!title.length) title = LTTitle(@"Чат без названия", @"Untitled chat");
    if (!peer) peer = old[@"peer"] ?: @"";
    NSDictionary *row = ltStreakRow(title, chat, end, peer, start);
    if ([old isEqual:row]) return NO;
    entries[chat] = row;
    return YES;
}

static BOOL ltHarvestChat(id chat, NSMutableDictionary *entries, NSString *account, NSTimeInterval now) {
    if (!chat) return NO;
    NSString *identifier = ltStreakChatID(chat);
    if (!identifier.length) return NO;
    id peerUser = ltStreakPeerUser(chat);
    NSString *peer = ltStreakPeer(chat);
    NSString *title = ltStreakTitle(chat, peerUser, entries[identifier][@"title"]);
    id model = ltFindStreakModel(chat, 0, [NSMutableSet set]);
    if (model && ltHarvestModel(model, identifier, title, peer, entries, account, now)) return YES;
    // Inbox rows carry only the streak counter (no endAtTime/validityPeriod),
    // so keep a synthetic 24 h window until a real chat model is available.
    NSInteger count = ltInboxStreakCount(chat, 0, [NSMutableSet set]);
    if (count > 0) return ltHarvestLite(chat, identifier, title, peer, entries, account, now);
    return NO;
}

static void harvestInbox(void) {
    if (!NSThread.isMainThread || !tracking()) return;
    NSString *account = LTStreakAccount();
    id section = streakSection;
    if (!account.length || !section) return;
    NSMutableDictionary *entries = LTStreakEntries(account);
    id models = LTObject(section, @"chatModels");
    if (![models isKindOfClass:NSArray.class]) return;
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    BOOL dirty = NO;
    NSUInteger scanned = 0;
    for (id chat in (NSArray *)models) {
        if (scanned++ >= 300) break;
        if (ltHarvestChat(chat, entries, account, now)) dirty = YES;
    }
    if (dirty) LTSaveStreakEntries(NSUserDefaults.standardUserDefaults, account, entries);
}

void LTStreakScanInbox(void) {
    lastInboxScan = CFAbsoluteTimeGetCurrent();
    harvestInbox();
}

static void scanInboxThrottled(void) {
    CFAbsoluteTime stamp = CFAbsoluteTimeGetCurrent();
    if (stamp - lastInboxScan < 1) return;
    lastInboxScan = stamp;
    harvestInbox();
}

static void ltHarvestPage(UIViewController *page) {
    if (!NSThread.isMainThread || !tracking() || !page) return;
    NSString *account = LTStreakAccount();
    if (!account.length) return;
    id conversation = LTObject(page, @"conversation");
    NSString *chat = LTChatID(page) ?: ltStreakString(LTObject(conversation, @"conversationID"));
    if (!chat.length) return;
    NSMutableDictionary *entries = LTStreakEntries(account);
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSString *peer = directPeer(page, account, chat) ?: ltStreakPeer(conversation);
    NSString *title = ltStreakTitle(conversation, ltStreakPeerUser(conversation), entries[chat][@"title"]);
    id model = ltFindStreakModel(page, 0, [NSMutableSet set]);
    BOOL dirty = model ? ltHarvestModel(model, chat, title, peer, entries, account, now) : NO;
    if (!dirty && ltInboxStreakCount(page, 0, [NSMutableSet set]) > 0)
        dirty = ltHarvestLite(page, chat, title, peer, entries, account, now);
    currentPage = page;
    currentModel = model;
    if (dirty) LTSaveStreakEntries(NSUserDefaults.standardUserDefaults, account, entries);
}

static BOOL ltStreakModelUsable(id model, NSString *chat, NSTimeInterval now) {
    if (!model || !chat.length || ![chat isEqual:ltStreakString(LTObject(model, @"conversationID"))]) return NO;
    Class cls = object_getClass(model);
    if (!LTMethod(cls, NSSelectorFromString(@"isEmptyModel"), "B16@0:8") ||
        !LTMethod(cls, NSSelectorFromString(@"isFakeModel"), "B16@0:8")) return NO;
    if (LTFlag(model, @"isFakeModel") || LTFlag(model, @"isEmptyModel")) return NO;
    return LTStreakTime(model, @"endAtTime") > now;
}

static NSArray *ltStreakModelsForChat(NSString *chat) {
    NSMutableArray *models = [NSMutableArray array];
    if (!chat.length) return models;
    id current = currentModel;
    if (current) [models addObject:current];
    id owner = currentStreak;
    id ownerModel = owner ? LTObject(owner, @"streakModel") : nil;
    if (ownerModel) [models addObject:ownerModel];
    Class service = NSClassFromString(@"AWEStreakService");
    if (service) {
        for (NSString *selectorName in @[@"getStreakModelWithConversationID:scene:",
                                         @"getServerStreakModelWithConversationID:scene:"]) {
            for (long long scene = 0; scene <= 2; scene++) {
                id model = ltStreakCallLongLong((id)service, selectorName, chat, scene);
                if (model) [models addObject:model];
            }
        }
    }
    id conversation = ltResolveConversation(chat);
    for (NSString *name in @[@"streakModel", @"streakInfo", @"streak"]) {
        id model = ltStreakCall(conversation, name);
        if (model && ![model isKindOfClass:NSString.class] && ![model isKindOfClass:NSNumber.class] &&
            ![model isKindOfClass:NSDictionary.class] && ![model isKindOfClass:NSArray.class])
            [models addObject:model];
    }
    return models;
}

static NSString *ltConversationRetryKey(NSString *account, NSString *chat, NSTimeInterval end) {
    return [NSString stringWithFormat:@"%@|%@|%.0f", account, chat, end];
}

static void ltRequestConversationLoad(NSString *account, NSString *chat, NSTimeInterval end, NSTimeInterval now) {
    if (!account.length || !chat.length || !(end > now)) return;
    if (!conversationRetries) conversationRetries = [NSMutableDictionary dictionary];
    NSString *key = ltConversationRetryKey(account, chat, end);
    NSDictionary *state = conversationRetries[key];
    if ([state isKindOfClass:NSDictionary.class] &&
        ([state[@"next"] doubleValue] > now || [state[@"attempts"] integerValue] >= 3)) return;
    NSInteger attempts = [state isKindOfClass:NSDictionary.class] ? [state[@"attempts"] integerValue] + 1 : 1;
    conversationRetries[key] = @{@"attempts": @(attempts), @"next": @(now + 2.5), @"end": @(end)};
    SEL selector = NSSelectorFromString(@"asyncGetConversationForIdentifier:completion:");
    for (NSString *className in @[@"IESIMConversationUtility", @"AWEIMCoreConversationUtil"]) {
        Class cls = NSClassFromString(className);
        if (!cls || !ltStreakSignatureAccepts((id)cls, selector, 'v', "@@")) continue;
        IMP implementation = class_getMethodImplementation(object_getClass((id)cls), selector);
        if (!implementation) continue;
        @try {
            ((void (*)(id, SEL, id, void (^)(id)))implementation)((id)cls, selector, chat,
                ^(__unused id conversation) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if ([account isEqual:LTStreakAccount()]) refreshReminders();
                    });
                });
        } @catch (__unused NSException *error) {}
        break;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if ([account isEqual:LTStreakAccount()]) refreshReminders();
    });
}

static void ltAdvanceStreakEntry(NSString *account, NSMutableDictionary *entries, NSString *chat,
                                 NSTimeInterval oldEnd, NSString *title, NSString *peer, NSTimeInterval now) {
    if (!account.length || !chat.length || !entries || !(oldEnd > now)) return;
    NSDictionary *old = [entries[chat] isKindOfClass:NSDictionary.class] ? entries[chat] : nil;
    NSString *savedTitle = [old[@"title"] isKindOfClass:NSString.class] ? old[@"title"] : nil;
    NSString *savedPeer = [old[@"peer"] isKindOfClass:NSString.class] ? old[@"peer"] : nil;
    NSString *resolvedTitle = title.length ? title :
        (savedTitle.length ? savedTitle : LTTitle(@"Чат без названия", @"Untitled chat"));
    NSString *resolvedPeer = peer.length ? peer : (savedPeer ?: @"");
    entries[chat] = @{@"title": resolvedTitle.copy, @"chat": chat.copy,
                      @"end": @(oldEnd + 86400), @"peer": resolvedPeer.copy, @"start": @(oldEnd)};
    LTSaveStreakEntries(NSUserDefaults.standardUserDefaults, account, entries);
}

static BOOL ltBackgroundSend(NSString *account, NSString *chat, NSString *peer, NSString *text,
                             NSTimeInterval end, NSTimeInterval now,
                             NSMutableDictionary *entries, NSMutableSet *handled) {
    if (!account.length || !chat.length || !peer.length || !text.length || !entries || !(end > now)) return NO;
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    if (![account isEqual:LTStreakAccount()] ||
        LTNeedsChatLock([prefs dictionaryForKey:LTChatKey], chat) ||
        ![text isEqual:LTStreakRule(prefs, account, chat, peer)[@"text"]] ||
        LTStreakSendClaimed(prefs, account, chat, end)) return NO;
    id conversation = ltResolveConversation(chat);
    NSString *conversationPeer = ltConversationPeer(conversation, account, chat);
    if (!conversation || !conversationPeer.length || ![conversationPeer isEqual:peer]) {
        ltRequestConversationLoad(account, chat, end, now);
        return NO;
    }
    [conversationRetries removeObjectForKey:ltConversationRetryKey(account, chat, end)];
    Class creator = NSClassFromString(@"AWEIMShareMessageCreater");
    SEL make = NSSelectorFromString(@"generateTextSendModelWithText:");
    Method factory = creator ? LTMethod(object_getClass(creator), make, "@24@0:8@16") : NULL;
    if (!factory) { LTRecord(@"chat.streakAuto", -1); return NO; }
    id payload = ((id (*)(id, SEL, id))method_getImplementation(factory))(creator, make, text);
    Protocol *modelProtocol = NSProtocolFromString(@"AWEIMSendMessageModelProtocol");
    if (!payload || !modelProtocol || ![payload conformsToProtocol:modelProtocol] ||
        LTFlag(payload, @"skipRealSend")) {
        LTRecord(@"chat.streakAuto", -1);
        return NO;
    }
    id controller = ltStreakShared(@[@"AWEIMSendMessageController"],
                                   @[@"sharedInstance", @"sharedController", @"shared"]);
    if (!controller) { LTRecord(@"chat.streakAuto", -1); return NO; }
    SEL primary = NSSelectorFromString(@"sendMessage:conversation:");
    SEL alternate = NSSelectorFromString(@"p_sendMessage:toConversation:sentMessageDict:");
    BOOL hasPrimary = ltStreakSignatureAccepts(controller, primary, '@', "@@");
    BOOL hasAlternate = ltStreakSignatureAccepts(controller, alternate, 'v', "@@@");
    if (!hasPrimary && !hasAlternate) { LTRecord(@"chat.streakAuto", -1); return NO; }
    IMP primaryIMP = hasPrimary ? class_getMethodImplementation(object_getClass(controller), primary) : NULL;
    IMP alternateIMP = hasAlternate ? class_getMethodImplementation(object_getClass(controller), alternate) : NULL;
    if ((hasPrimary && !primaryIMP) || (hasAlternate && !alternateIMP)) {
        LTRecord(@"chat.streakAuto", -1);
        return NO;
    }
    if (![account isEqual:LTStreakAccount()] ||
        LTNeedsChatLock([prefs dictionaryForKey:LTChatKey], chat) ||
        ![text isEqual:LTStreakRule(prefs, account, chat, peer)[@"text"]] ||
        LTStreakSendClaimed(prefs, account, chat, end) ||
        !LTClaimStreakSend(prefs, account, chat, peer, text, now, end)) return NO;
    if (handled) [handled addObject:chat];
    NSString *conversationTitle = ltStreakTitle(conversation, LTObject(conversation, @"peerUser"), entries[chat][@"title"]);
    NSDictionary *priorEntry = [entries[chat] isKindOfClass:NSDictionary.class] ? [entries[chat] copy] : nil;
    ltAdvanceStreakEntry(account, entries, chat, end, conversationTitle, peer, now);
    LTRecord(@"chat.streakAutoRequested", 1);
    BOOL sent = NO;
    @try {
        if (hasPrimary) {
            id result = ((id (*)(id, SEL, id, id))primaryIMP)(controller, primary, payload, conversation);
            sent = result != nil;
            if (!sent && hasAlternate) {
                ((void (*)(id, SEL, id, id, id))alternateIMP)(controller, alternate, payload, conversation, nil);
                LTRecord(@"chat.streakAutoAlt", 1);
                sent = YES;
            }
        } else if (hasAlternate) {
            ((void (*)(id, SEL, id, id, id))alternateIMP)(controller, alternate, payload, conversation, nil);
            LTRecord(@"chat.streakAutoAlt", 1);
            sent = YES;
        }
    } @catch (__unused NSException *error) {
        sent = NO;
    }
    if (!sent) {
        LTReleaseStreakSendClaim(prefs, account, chat, end);
        if (priorEntry) entries[chat] = priorEntry;
        else [entries removeObjectForKey:chat];
        LTSaveStreakEntries(prefs, account, entries);
        [handled removeObject:chat];
        LTRecord(@"chat.streakAuto", -1);
        return NO;
    }
    return YES;
}

static void renewConfiguredChats(NSString *account, NSMutableDictionary *entries, NSTimeInterval now,
                                 NSSet *handled) {
    if (!LTEnabled(@"chat.streakAuto") || !account.length || !entries) return;
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSDictionary *rules = [prefs dictionaryForKey:LTStreakRulesKey(account)];
    if (![rules isKindOfClass:NSDictionary.class] || !rules.count) return;
    NSDictionary *locks = [prefs dictionaryForKey:LTChatKey];
    for (NSString *chat in rules.allKeys) {
        if (![chat isKindOfClass:NSString.class] || !chat.length || chat.length > 256) continue;
        if ([handled containsObject:chat] || LTNeedsChatLock(locks, chat)) continue;
        NSDictionary *rule = rules[chat];
        if (![rule isKindOfClass:NSDictionary.class]) continue;
        NSString *peer = [rule[@"peer"] isKindOfClass:NSString.class] ? rule[@"peer"] : nil;
        NSDictionary *validRule = LTStreakRule(prefs, account, chat, peer);
        NSString *text = [validRule[@"text"] isKindOfClass:NSString.class] ? validRule[@"text"] : nil;
        if (!peer.length || !text.length) continue;
        NSArray *models = ltStreakModelsForChat(chat);
        BOOL usable = NO, eligible = NO;
        NSTimeInterval end = 0;
        for (id model in models) {
            if (!ltStreakModelUsable(model, chat, now)) continue;
            usable = YES;
            NSTimeInterval candidateEnd = LTStreakTime(model, @"endAtTime");
            if (LTStreakNeedsMessage(model, chat, now, candidateEnd) &&
                !LTStreakSendClaimed(prefs, account, chat, candidateEnd)) {
                eligible = YES;
                end = candidateEnd;
                break;
            }
        }
        if (!eligible && usable) continue;
        if (!eligible) {
            NSDictionary *row = [entries[chat] isKindOfClass:NSDictionary.class] ? entries[chat] : nil;
            if (!row || ![row[@"peer"] isKindOfClass:NSString.class] || ![peer isEqual:row[@"peer"]]) continue;
            NSTimeInterval entryEnd = [row[@"end"] doubleValue];
            if (!(entryEnd > now) || entryEnd - 86400 > now ||
                LTStreakSendClaimed(prefs, account, chat, entryEnd)) continue;
            end = entryEnd;
        }
        ltBackgroundSend(account, chat, peer, text, end, now, entries, nil);
    }
}

static void renewVisibleChat(NSString *account, NSMutableDictionary *entries, NSTimeInterval now,
                             NSMutableSet *handled) {
    if (!LTEnabled(@"chat.streakAuto")) return;
    UIViewController *page = currentPage;
    id owner = currentStreak;
    id model = LTObject(owner, @"streakModel") ?: currentModel;
    if (!page || !model || !page.viewIfLoaded.window.isKeyWindow ||
        page.isBeingDismissed || page.isMovingFromParentViewController) return;
    NSString *chat = ltStreakString(LTObject(model, @"conversationID")) ?: LTChatID(page);
    if (!chat.length) return;
    NSString *pageChat = LTChatID(page);
    if (pageChat.length && ![pageChat isEqual:chat]) return;
    if (LTVisibleChatPage(chat) != page) return;
    NSString *peer = directPeer(page, account, chat);
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSString *text = LTStreakRule(prefs, account, chat, peer)[@"text"];
    NSTimeInterval end = LTStreakTime(model, @"endAtTime");
    if (!text || !LTStreakNeedsMessage(model, chat, now, end)) return;
    id data = LTObject(page, @"messageDataController");
    id sender = LTObject(page, @"messageSender");
    if (!data || !sender || LTObject(sender, @"messageDataController") != data ||
        ![sender isKindOfClass:NSClassFromString(@"AWEIMChatRoomMessageSender")]) return;
    if (owner) {
        id ownerModel = LTObject(owner, @"streakModel");
        id ownerData = LTObject(owner, @"messageDataController");
        if ((ownerModel && ownerModel != model) || (ownerData && ownerData != data)) return;
    }
    Class creator = NSClassFromString(@"AWEIMShareMessageCreater");
    SEL make = NSSelectorFromString(@"generateTextSendModelWithText:");
    SEL send = NSSelectorFromString(@"trySendMessage:");
    Method factory = LTMethod(object_getClass(creator), make, "@24@0:8@16");
    Method submit = LTMethod(object_getClass(sender), send, "v24@0:8@16");
    if (!factory || !submit) { LTRecord(@"chat.streakAuto", -1); return; }
    id payload = ((id (*)(id, SEL, id))method_getImplementation(factory))(creator, make, text);
    Protocol *type = NSProtocolFromString(@"AWEIMSendMessageModelProtocol");
    if (!payload || !type || ![payload conformsToProtocol:type] || LTFlag(payload, @"skipRealSend")) {
        LTRecord(@"chat.streakAuto", -1);
        return;
    }
    UIViewController *top = LTTopController(page.viewIfLoaded.window);
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
        page != LTVisibleChatPage(chat) || ![page.viewIfLoaded isDescendantOfView:top.viewIfLoaded] ||
        ![account isEqual:LTStreakAccount()] || ![peer isEqual:directPeer(page, account, chat)] ||
        sender != LTObject(page, @"messageSender") || model != (LTObject(owner, @"streakModel") ?: currentModel) ||
        LTStreakSendClaimed(prefs, account, chat, end) ||
        !LTClaimStreakSend(prefs, account, chat, peer, text, now, end)) return;
    if (handled) [handled addObject:chat];
    id conversation = LTObject(page, @"conversation");
    NSString *title = ltStreakTitle(conversation, ltStreakPeerUser(conversation), entries[chat][@"title"]);
    NSDictionary *priorEntry = [entries[chat] isKindOfClass:NSDictionary.class] ? [entries[chat] copy] : nil;
    ltAdvanceStreakEntry(account, entries, chat, end, title, peer, now);
    LTRecord(@"chat.streakAutoRequested", 1);
    @try {
        ((void (*)(id, SEL, id))method_getImplementation(submit))(sender, send, payload);
    } @catch (__unused NSException *error) {
        LTReleaseStreakSendClaim(prefs, account, chat, end);
        if (priorEntry) entries[chat] = priorEntry;
        else [entries removeObjectForKey:chat];
        LTSaveStreakEntries(prefs, account, entries);
        [handled removeObject:chat];
        LTRecord(@"chat.streakAuto", -1);
    }
}

static void suspendReminders(void) {
    [pending invalidate];
    pending = nil;
    [activeBanner removeFromSuperview];
}

static void resetReminders(void) {
    suspendReminders();
    NSString *account = LTStreakAccount();
    if (account.length) {
        NSMutableDictionary *entries = LTStreakEntries(account);
        [entries removeAllObjects];
        LTSaveStreakEntries(NSUserDefaults.standardUserDefaults, account, entries);
    } else {
        [LTStreakEntries(nil) removeAllObjects];
    }
    LTStreakClearSavedEntries();
    currentStreak = nil;
    currentPage = nil;
    currentModel = nil;
    streakSection = nil;
    [NSNotificationCenter.defaultCenter postNotificationName:@"LTStreakSessionReset" object:nil];
}

// One pending timer for the entire account. Never retain a chat controller
// or model until its reminder time, and never wake the app in the background.
static void refreshReminders(void) {
    [pending invalidate];
    pending = nil;
    if (!tracking() || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    NSString *account = LTStreakAccount();
    if (!account.length) return;
    NSMutableDictionary *entries = LTStreakEntries(account);
    if (!entries) return;
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSDictionary *locks = [prefs dictionaryForKey:LTChatKey];
    LTPruneStreaks(entries, locks, now);
    if (currentPage) ltHarvestPage(currentPage);
    NSMutableSet *handled = [NSMutableSet set];
    if (LTEnabled(@"chat.streakAuto")) {
        renewVisibleChat(account, entries, now, handled);
        renewConfiguredChats(account, entries, now, handled);
    }
    LTSaveStreakEntries(prefs, account, entries);
    NSTimeInterval next = 0;
    for (NSDictionary *row in entries.allValues) {
        NSTimeInterval autoStart = [row[@"end"] doubleValue] - 86400;
        if (autoStart > now && (!next || autoStart < next)) next = autoStart;
        NSTimeInterval deadline = [row[@"end"] doubleValue];
        if (deadline > now && (!next || deadline < next)) next = deadline;
    }
    if (next) {
        pending = [NSTimer scheduledTimerWithTimeInterval:next - now repeats:NO block:^(NSTimer *timer) {
            if (timer == pending) refreshReminders();
        }];
        pending.tolerance = 0.5;
    }
    UIViewController *top = LTTopController(nil);
    UIWindow *window = top.viewIfLoaded.window;
    if (!window.isKeyWindow || window.windowLevel != UIWindowLevelNormal ||
        window.windowScene.activationState != UISceneActivationStateForegroundActive ||
        top.isBeingDismissed || [top isKindOfClass:UIAlertController.class]) return;
    if (!LTEnabled(@"chat.streakReminder")) return;
    NSArray *claimed = LTClaimStreakRows(prefs, account, entries.allValues, now);
    if (!claimed.count) return;
    NSDictionary *row = claimed.firstObject;
    UIViewController *page = claimed.count == 1 ? LTVisibleChatPage(row[@"chat"]) : nil;
    NSString *message;
    if (page) {
        NSString *time = [NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:[row[@"end"] doubleValue]]
            dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
        message = [NSString stringWithFormat:LTTitle(@"Серия истекает %@. Напишите в чат.", @"Streak ends %@. Send a message."), time];
    } else {
        page = top;
        message = LTTitle(@"Проверьте истекающие серии в LarpTok.", @"Check expiring streaks in LarpTok.");
    }
    [activeBanner removeFromSuperview];
    UILabel *banner = [UILabel new];
    banner.text = message;
    activeBanner = banner;
    banner.textColor = UIColor.whiteColor;
    banner.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.85];
    banner.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    banner.textAlignment = NSTextAlignmentCenter;
    banner.numberOfLines = 0;
    banner.layer.cornerRadius = 14;
    banner.clipsToBounds = YES;
    banner.translatesAutoresizingMaskIntoConstraints = NO;
    [page.view addSubview:banner];
    UILayoutGuide *safe = page.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [banner.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [banner.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [banner.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [banner.heightAnchor constraintGreaterThanOrEqualToConstant:48]
    ]];
    LTRecord(@"chat.streakReminder", 1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [banner removeFromSuperview];
    });
}

static void checkReminder(id component, id updatedModel, BOOL explicitUpdate) {
    if (!NSThread.isMainThread || !tracking()) return;
    NSString *account = LTStreakAccount();
    if (!account) return;
    __weak id weak = component;
    dispatch_async(dispatch_get_main_queue(), ^{
        id owner = weak;
        if (!owner || !tracking() || ![account isEqual:LTStreakAccount()]) return;
        id model = explicitUpdate ? updatedModel : LTObject(owner, @"streakModel");
        NSString *chat = LTObject(model, @"conversationID") ?: LTChatID(owner);
        if (![chat isKindOfClass:NSString.class] || !chat.length || chat.length > 256 ||
            (explicitUpdate && ![chat isEqual:LTChatID(owner)])) return;
        UIViewController *page = LTVisibleChatPage(chat);
        if (page) {
            currentStreak = owner;
            currentPage = page;
            currentModel = explicitUpdate ? updatedModel : LTObject(owner, @"streakModel");
        }
        NSMutableDictionary *entries = LTStreakEntries(account);
        if (!page && !entries[chat]) return;
        BOOL valid = explicitUpdate ? LTFlag(model, @"validityPeriod") : LTFlag(owner, @"hasValidStreak");
        NSTimeInterval now = NSDate.date.timeIntervalSince1970;
        NSTimeInterval scheduled = 0;
        NSTimeInterval end = valid ? LTStreakDeadline(model, now, &scheduled) : 0;
        if (scheduled) end = LTStreakTime(model, @"endAtTime");
        BOOL locked = LTNeedsChatLock([NSUserDefaults.standardUserDefaults dictionaryForKey:LTChatKey], chat);
        if (!locked && end > 0 && ltStreakEntryAdvanced(NSUserDefaults.standardUserDefaults, account, entries, chat, end)) {
            if (page && !explicitUpdate) refreshReminders();
            return;
        }
        if (!end || locked) {
            if (!locked && page && ltInboxStreakCount(page, 0, [NSMutableSet set]) > 0) {
                // Keep the inbox-only row instead of deleting it when the chat
                // opens without an eligible endAtTime model.
                NSString *peer = directPeer(page, account, chat) ?: entries[chat][@"peer"];
                id contact = peer.length ? LTObject(LTObject(page, @"conversation"), @"peerUser") : nil;
                NSString *title = ltContactTitle(contact, page, entries[chat][@"title"]);
                if (ltHarvestLite(page, chat, title, peer, entries, account, now))
                    LTSaveStreakEntries(NSUserDefaults.standardUserDefaults, account, entries);
                refreshReminders();
                return;
            }
            if (entries[chat]) {
                [entries removeObjectForKey:chat];
                LTSaveStreakEntries(NSUserDefaults.standardUserDefaults, account, entries);
            }
        } else {
            NSString *peer = page ? directPeer(page, account, chat) : entries[chat][@"peer"];
            id contact = peer.length ? LTObject(LTObject(page, @"conversation"), @"peerUser") : nil;
            NSString *title = ltContactTitle(contact, page, entries[chat][@"title"]);
            if (!title.length)
                title = LTTitle(@"Чат без названия", @"Untitled chat");
            NSTimeInterval rowStart = LTStreakTime(model, @"remindAtTime");
            if (!(rowStart > 0) || rowStart >= end) rowStart = end - 86400;
            NSDictionary *row = ltStreakRow(title, chat, end, peer, rowStart);
            if ([entries[chat] isEqual:row]) {
                if (page && !explicitUpdate) refreshReminders();
                return;
            }
            entries[chat] = row;
            LTSaveStreakEntries(NSUserDefaults.standardUserDefaults, account, entries);
        }
        refreshReminders();
    });
}

static NSString *metric(id model, NSString *getter, NSString *label) {
    SEL sel = NSSelectorFromString(getter);
    Method method = LTMethod(object_getClass(model), sel, "q16@0:8");
    if (!method) return nil;
    NSInteger number = ((NSInteger(*)(id,SEL))method_getImplementation(method))(model, sel);
    if (number < 0) return nil;
    return [NSString stringWithFormat:@"%@ · %ld", label, (long)number];
}

void LTInstallStreak(void) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:@"LTOptionChanged" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            if (![note.object isEqual:@"chat.streakReminder"] && ![note.object isEqual:@"chat.streakAuto"]) return;
            if (!tracking()) { resetReminders(); return; }
            if (!LTEnabled(@"chat.streakReminder")) [activeBanner removeFromSuperview];
            refreshReminders();
        }];
    for (NSString *event in @[@"didFinishLogin", @"didFinishLogout"]) {
        LTAfter(@"TTKInboxWidgetViewController", event, ^(id owner) {
            if (NSThread.isMainThread) resetReminders();
            else dispatch_async(dispatch_get_main_queue(), ^{ resetReminders(); });
        });
    }
    [center addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { suspendReminders(); }];
    for (NSString *event in @[UIApplicationDidBecomeActiveNotification, UIApplicationSignificantTimeChangeNotification,
                              UIWindowDidBecomeKeyNotification, @"LTChatLocksChanged", @"LTStreakHubClosed"]) {
        [center addObserverForName:event object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([event isEqual:@"LTChatLocksChanged"]) [activeBanner removeFromSuperview];
            dispatch_async(dispatch_get_main_queue(), ^{ refreshReminders(); });
        }];
    }
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTStreakHub" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { LTShowStreakHub(); }];
    Class cls = NSClassFromString(@"AWEIMChatRoomStreakComponent");
    Class config = NSClassFromString(@"AWEIMConfigManager");
    LTRecord(@"chat.showStreak", LTEnableStreakUI(config, NSUserDefaults.standardUserDefaults) ? 0 : -1);
    for (NSString *event in @[@"chatRoomDidSettle", @"streakDidUpdate"])
        LTAfter(@"AWEIMChatRoomStreakComponent", event, ^(id owner) { checkReminder(owner, nil, NO); });
    for (NSString *name in @[@"AWEIMChatRoomGroupChatTitleComponent", @"AWEIMChatRoomSingleChatTitleComponent"]) {
        Class title = NSClassFromString(name);
        SEL update = NSSelectorFromString(@"streakUpdateWithModel:");
        Method callback = LTMethod(title, update, "v24@0:8@16");
        if (!callback) continue;
        void (*original)(id, SEL, id) = (void *)method_getImplementation(callback);
        class_replaceMethod(title, update, imp_implementationWithBlock(^(id owner, id model) {
            original(owner, update, model);
            checkReminder(owner, model, YES);
        }), method_getTypeEncoding(callback));
    }
    SEL sel = NSSelectorFromString(@"didTapStreakView");
    Method method = LTMethod(cls, sel, "v16@0:8");
    LTRecord(@"chat.streak", method ? 0 : -1);
    if (!method) return;
    IMP prior = method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^(id owner) {
        id model = LTEnabled(@"chat.streak") && LTFlag(owner, @"hasValidStreak")
            ? LTObject(owner, @"streakModel") : nil;
        UIViewController *top = model ? LTTopController(nil) : nil;
        NSString *days = metric(model, @"days", LTTitle(@"Дней подряд", @"Days in a row"));
        if (!top || !days || [top isKindOfClass:UIAlertController.class]) {
            ((void(*)(id,SEL))prior)(owner, sel);
            return;
        }
        NSMutableArray *details = [NSMutableArray arrayWithObject:days];
        NSString *level = metric(model, @"streakLevel", LTTitle(@"Уровень", @"Level"));
        NSString *restores = metric(model, @"remainRestoreCount", LTTitle(@"Осталось восстановлений", @"Restores left"));
        if (level) [details addObject:level];
        if (restores) [details addObject:restores];
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Серия", @"Streak")
            message:[details componentsJoinedByString:@"\n"] preferredStyle:UIAlertControllerStyleAlert];
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Открыть в TikTok", @"Open in TikTok")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                if (LTObject(owner, @"streakModel") == model) ((void(*)(id,SEL))prior)(owner, sel);
            }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [top presentViewController:sheet animated:YES completion:nil];
        LTRecord(@"chat.streak", 1);
    });
    class_replaceMethod(cls, sel, hook, method_getTypeEncoding(method));
    LTAfter(@"AWEIMInboxDMSectionViewModel", @"viewControllerDidAppear", ^(id owner) {
        streakSection = owner;
        LTStreakScanInbox();
    });
    for (NSString *event in @[@"viewDidLayoutSubviews", @"viewDidAppear"])
        LTAfter(@"TTKInboxWidgetViewController", event, ^(id owner) { scanInboxThrottled(); });
    for (NSString *name in @[@"AWEIMChatRoomViewController", @"AWEIMChatRoomV2ViewController",
                             @"AWEIMChatRoomBaseViewController"]) {
        LTAfter(name, @"viewDidLayoutSubviews", ^(id owner) {
            if ([owner isKindOfClass:UIViewController.class]) ltHarvestPage((UIViewController *)owner);
        });
    }
}
