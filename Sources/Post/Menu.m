#import "Menu.h"

NSString *LTMenuPreference(NSString *key) {
    return [@"larptok.media." stringByAppendingString:key];
}

static NSArray *order(NSString *group, NSArray *defaults) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:LTMenuPreference([@"order." stringByAppendingString:group])];
    if (![stored isKindOfClass:NSArray.class]) return defaults;
    NSMutableOrderedSet *result = [NSMutableOrderedSet orderedSet];
    for (id key in stored) if ([defaults containsObject:key]) [result addObject:key];
    [result addObjectsFromArray:defaults];
    return result.array;
}

void LTSetOrder(NSString *group, NSArray *items) {
    [NSUserDefaults.standardUserDefaults setObject:items forKey:LTMenuPreference([@"order." stringByAppendingString:group])];
}

NSArray *LTMenuGroups(void) {
    return order(@"groups", @[@"download", @"copy", @"bulk", @"other"]);
}

NSArray *LTMenuItems(NSString *group) {
    NSDictionary *items = @{
        @"download": @[@"hideSave", @"hideSound", @"hidePick"],
        @"copy": @[@"hideLink", @"hideMusic", @"hideCaption", @"hideTrack", @"hideBio"],
        @"bulk": @[@"hidePhotos"],
        @"other": @[@"hideInfo", @"hidePlayer", @"hideFilter", @"hideShareLink"]
    };
    return order(group, items[group] ?: @[]);
}

BOOL LTMenuVisible(NSString *key) {
    return ![NSUserDefaults.standardUserDefaults boolForKey:LTMenuPreference(key)];
}

NSArray *LTVisibleItems(NSString *group, NSDictionary *available) {
    NSMutableArray *result = [NSMutableArray array];
    for (NSString *key in LTMenuItems(group)) {
        if (available[key] && LTMenuVisible(key)) [result addObject:key];
    }
    return result;
}

NSString *LTQuickItem(NSDictionary *available) {
    NSString *key = [NSUserDefaults.standardUserDefaults stringForKey:LTMenuPreference(@"quick")];
    return key.length && available[key] && LTMenuVisible(key) ? key : nil;
}

NSString *LTMenuTitle(NSString *key) {
    BOOL en = [[NSUserDefaults.standardUserDefaults stringForKey:@"larptok.selected_language"] isEqual:@"en"];
    NSDictionary *titles = @{
        @"groups": @[@"Порядок разделов", @"Section order"],
        @"download": @[@"Загрузка", @"Download"], @"copy": @[@"Копирование", @"Copy"],
        @"bulk": @[@"Пакетная загрузка", @"Bulk download"], @"other": @[@"Другие действия", @"Other actions"],
        @"hideSave": @[@"Сохранить видео", @"Save video"], @"hideSound": @[@"Сохранить звук", @"Save sound"],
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
