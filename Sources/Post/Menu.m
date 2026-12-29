#import "Menu.h"

NSString *LTMenuPreference(BOOL panel, NSString *key) {
    return [(panel ? @"larptok.panel." : @"larptok.media.") stringByAppendingString:key];
}

static NSArray *order(BOOL panel, NSString *group, NSArray *defaults) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:LTMenuPreference(panel, [@"order." stringByAppendingString:group])];
    if (![stored isKindOfClass:NSArray.class]) return defaults;
    NSMutableOrderedSet *result = [NSMutableOrderedSet orderedSet];
    for (id key in stored) if ([defaults containsObject:key]) [result addObject:key];
    [result addObjectsFromArray:defaults];
    return result.array;
}

void LTSetOrder(BOOL panel, NSString *group, NSArray *items) {
    [NSUserDefaults.standardUserDefaults setObject:items forKey:LTMenuPreference(panel, [@"order." stringByAppendingString:group])];
}

NSArray *LTMenuGroups(BOOL panel) {
    return order(panel, @"groups", panel ? @[@"download", @"copy", @"other"] : @[@"download", @"copy", @"bulk", @"other"]);
}

NSArray *LTMenuItems(BOOL panel, NSString *group) {
    NSDictionary *items = @{
        @"download": @[@"hideSave", @"hideHD", @"hideSound", @"hidePick"],
        @"copy": @[@"hideLink", @"hideMusic", @"hideCaption", @"hideTrack", @"hideBio"],
        @"bulk": @[@"hidePhotos"],
        @"other": @[@"hideInfo", @"hidePlayer", @"hideReason", @"hideFilter", @"hideShareLink"]
    };
    if (panel) {
        items = @{
            @"download": @[@"hideSave", @"hideHD", @"hideSound", @"hidePhotos"],
            @"copy": @[@"hideLink", @"hideMusic", @"hideCaption"],
            @"other": @[@"hideInfo", @"hidePlayer"]
        };
    }
    return order(panel, group, items[group] ?: @[]);
}

BOOL LTMenuVisible(BOOL panel, NSString *key) {
    return ![NSUserDefaults.standardUserDefaults boolForKey:LTMenuPreference(panel, key)];
}

NSArray *LTVisibleItems(BOOL panel, NSString *group, NSDictionary *available) {
    NSMutableArray *result = [NSMutableArray array];
    for (NSString *key in LTMenuItems(panel, group)) {
        if (available[key] && LTMenuVisible(panel, key)) [result addObject:key];
    }
    return result;
}

BOOL LTMenuSubmenu(BOOL panel, NSString *group) {
    return [NSUserDefaults.standardUserDefaults boolForKey:LTMenuPreference(panel, [@"sub." stringByAppendingString:group])];
}

NSString *LTQuickPreference(void) {
    NSString *key = [NSUserDefaults.standardUserDefaults stringForKey:LTMenuPreference(NO, @"quick")];
    return key.length && LTMenuVisible(NO, key) ? key : nil;
}

NSString *LTQuickItem(NSDictionary *available) {
    NSString *key = LTQuickPreference();
    return key && available[key] ? key : nil;
}

NSString *LTMenuTitle(NSString *key) {
    BOOL en = [[NSUserDefaults.standardUserDefaults stringForKey:@"larptok.selected_language"] isEqual:@"en"];
    NSDictionary *titles = @{
        @"groups": @[@"Порядок разделов", @"Section order"],
        @"download": @[@"Загрузка", @"Download"], @"copy": @[@"Копирование", @"Copy"],
        @"bulk": @[@"Пакетная загрузка", @"Bulk download"], @"other": @[@"Другие действия", @"Other actions"],
        @"hideSave": @[@"Сохранить видео", @"Save video"], @"hideSound": @[@"Сохранить звук", @"Save sound"],
        @"hideHD": @[@"Сохранить видео в HD", @"Save HD video"],
        @"hideReason": @[@"Почему рекомендовано", @"Why recommended"],
        @"hidePick": @[@"Выбрать фото", @"Choose photo"], @"hidePhotos": @[@"Сохранить все фото", @"Save all photos"],
        @"hideLink": @[@"Скопировать ссылку на пост", @"Copy post link"],
        @"hideMusic": @[@"Скопировать ссылку на звук", @"Copy sound link"],
        @"hideCaption": @[@"Скопировать описание", @"Copy caption"], @"hideTrack": @[@"Скопировать ID звука", @"Copy sound ID"],
        @"hideBio": @[@"Скопировать био", @"Copy bio"], @"hideInfo": @[@"Информация о посте", @"Post information"],
        @"hidePlayer": @[@"Открыть в плеере iOS", @"Open in iOS player"],
        @"hideFilter": @[@"Фильтр звука", @"Sound filter"], @"hideShareLink": @[@"Поделиться ссылкой", @"Share link"],
        @"": @[@"Открыть меню", @"Open menu"]
    };
    return titles[key][en ? 1 : 0] ?: key;
}
