#import "../Runtime.h"
#import "Version.h"

static NSString *const version = @"0.1.0";
static NSString *const serverKey = @"larptok.api.origin";
static NSString *const checkedKey = @"larptok.api.lastCheck";
static NSString *const newestKey = @"larptok.api.latest";
static BOOL checking;

static NSURL *origin(NSString *value) {
    if (!value.length) return nil;
    NSURLComponents *c = [NSURLComponents componentsWithString:value];
    if (![c.scheme.lowercaseString isEqual:@"https"] || !c.host.length || c.user || c.password ||
        c.query || c.fragment || (c.path.length && ![c.path isEqual:@"/"])) return nil;
    c.path = @"";
    return c.URL;
}

NSURL *LTAPIOrigin(void) {
    return origin([NSUserDefaults.standardUserDefaults stringForKey:serverKey]);
}

NSString *LTModVersion(void) { return version; }

static void message(NSString *body) {
    UIViewController *top = LTTopController(nil);
    if (!top || [top isKindOfClass:UIAlertController.class]) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"LarpTok" message:body
        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:a animated:YES completion:nil];
}

static void check(BOOL manual) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSURL *base = origin([prefs stringForKey:serverKey]);
    if (!base || checking) return;
    double elapsed = NSDate.date.timeIntervalSince1970 - [prefs doubleForKey:checkedKey];
    if (!manual && elapsed >= 0 && elapsed < 86400) return;
    checking = YES;
    NSURL *url = [base URLByAppendingPathComponent:@"api/v1/larptok/release"];
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.HTTPCookieStorage = nil;
    config.URLCredentialStorage = nil;
    config.timeoutIntervalForResource = 10;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config];
    [[session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? [(NSHTTPURLResponse *)response statusCode] : 0;
        id json = !error && status == 200 && [response.URL isEqual:url] && data.length && data.length < 4096
            ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        NSString *latest = nil;
        if ([json isKindOfClass:NSDictionary.class] && [json[@"ok"] isEqual:@YES] &&
            [json[@"app"] isEqual:@"LarpTok"] && [json[@"latestVersion"] isKindOfClass:NSString.class]) {
            latest = json[@"latestVersion"];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            checking = NO;
            if (![origin([prefs stringForKey:serverKey]) isEqual:base]) return;
            int fields[3];
            if (!LTParseVersion(latest.UTF8String, fields) || strlen(latest.UTF8String) != latest.length) {
                [prefs setDouble:NSDate.date.timeIntervalSince1970 forKey:checkedKey];
                if (manual) message([NSString stringWithFormat:LTTitle(@"Сервис обновлений недоступен (%ld).",
                    @"Update service unavailable (%ld)."), (long)(error ? error.code : status)]);
                return;
            }
            BOOL newer = LTNewer(latest.UTF8String, version.UTF8String);
            BOOL changed = ![latest isEqual:[prefs stringForKey:newestKey]];
            [prefs setDouble:NSDate.date.timeIntervalSince1970 forKey:checkedKey];
            [prefs setObject:latest forKey:newestKey];
            if (manual || (newer && changed)) {
                NSString *result = newer ? LTTitle(@"Доступно обновление", @"Update available")
                                         : LTTitle(@"Обновлений нет", @"Up to date");
                message([NSString stringWithFormat:@"%@ · %@ → %@", result, version, latest]);
            }
        });
    }] resume];
    [session finishTasksAndInvalidate];
}

static void configure(void) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[@"LarpTok " stringByAppendingString:version]
        message:LTTitle(@"Введите HTTPS-адрес своего API без пути. Автопроверка при входе раз в сутки. Для отключения очистите поле.",
                        @"Enter the HTTPS origin of your API. Check on launch once a day. Clear to disable.")
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeURL;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.text = [prefs stringForKey:serverKey];
    }];
    UITextField *field = a.textFields.firstObject;
    [a addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:LTTitle(@"Сохранить и проверить", @"Save and check")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            NSString *value = [field.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            NSURL *url = origin(value);
            if (value.length && !url) {
                message(LTTitle(@"Нужен HTTPS-адрес без пути и данных входа.", @"Enter HTTPS origin without path or credentials."));
                return;
            }
            BOOL changed = ![(url ?: [NSNull null]) isEqual:(LTAPIOrigin() ?: [NSNull null])];
            if (url) [prefs setObject:url.absoluteString forKey:serverKey];
            else [prefs removeObjectForKey:serverKey];
            if (changed) [NSNotificationCenter.defaultCenter postNotificationName:@"LTAPIChanged" object:nil];
            [prefs setDouble:0 forKey:checkedKey];
            if (url) check(YES);
        }]];
    [LTTopController(nil) presentViewController:a animated:YES completion:nil];
}

void LTInstallUpdates(void) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:@"LTUpdates" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { configure(); }];
    [center addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { check(NO); }];
}
