#import "../Runtime.h"
#import <CoreText/CoreText.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSString *const fontKey = @"larptok.font.file";

static NSURL *directory(void) {
    NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
        inDomains:NSUserDomainMask].firstObject;
    return [support URLByAppendingPathComponent:@"LarpTok" isDirectory:YES];
}

static NSString *fontName(NSURL *url) {
    NSArray *descriptors = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url));
    if (!descriptors.count) return nil;
    return CFBridgingRelease(CTFontDescriptorCopyAttribute((__bridge CTFontDescriptorRef)descriptors.firstObject,
                                                           kCTFontNameAttribute));
}

static void notice(NSString *text) {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"LarpTok" message:text
        preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [LTTopController(nil) presentViewController:sheet animated:YES completion:nil];
}

@interface LTFontPicker : NSObject <UIDocumentPickerDelegate>
@end

@implementation LTFontPicker
- (void)open {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Шрифт", @"Font")
        message:LTTitle(@"TTF, OTF или TTC. Для применения перезапустите приложение.",
                        @"TTF, OTF or TTC. Restart the app to apply.")
        preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Выбрать файл", @"Choose file")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
                initForOpeningContentTypes:@[UTTypeFont] asCopy:YES];
            picker.delegate = self;
            [LTTopController(nil) presentViewController:picker animated:YES completion:nil];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Системный", @"Default") style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *action) { [NSUserDefaults.standardUserDefaults removeObjectForKey:fontKey]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [LTTopController(nil) presentViewController:sheet animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *file = urls.firstObject;
    NSString *ext = file.pathExtension.lowercaseString;
    NSNumber *size = nil;
    [file getResourceValue:&size forKey:NSURLFileSizeKey error:NULL];
    if (!file.isFileURL || ![@[@"ttf", @"otf", @"ttc"] containsObject:ext] ||
        !size || size.unsignedLongLongValue > 32*1024*1024 || !fontName(file).length) {
        notice(LTTitle(@"Не удалось прочитать шрифт. Максимум 32 МБ.", @"Invalid font. Limit 32 MB."));
        return;
    }
    NSFileManager *fm = NSFileManager.defaultManager;
    NSError *issue = nil;
    NSString *name = [@"selected" stringByAppendingPathExtension:ext];
    NSData *data = [NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:&issue];
    if (!data || ![fm createDirectoryAtURL:directory() withIntermediateDirectories:YES attributes:nil error:&issue] ||
        ![data writeToURL:[directory() URLByAppendingPathComponent:name] options:NSDataWritingAtomic error:&issue]) {
        notice(issue.localizedDescription);
        return;
    }
    [NSUserDefaults.standardUserDefaults setObject:name forKey:fontKey];
    notice(LTTitle(@"Шрифт сохранён. Перезапустите приложение.", @"Font saved. Restart the app."));
}
@end

void LTInstallFont(void) {
    LTFontPicker *picker = [LTFontPicker new];
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTFont" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { [picker open]; }];
    NSString *file = [NSUserDefaults.standardUserDefaults stringForKey:fontKey];
    if (!file.length || ![file isEqual:file.lastPathComponent]) return;
    NSURL *url = [directory() URLByAppendingPathComponent:file];
    NSString *name = fontName(url);
    Class cls = NSClassFromString(@"TUXLabel");
    SEL sel = @selector(setFont:);
    Method method = LTMethod(cls, sel, "v24@0:8@16");
    if (!name.length || !method || !CTFontManagerRegisterFontsForURL((__bridge CFURLRef)url, kCTFontManagerScopeProcess, NULL)) {
        LTRecord(@"font", -1);
        return;
    }
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(id owner, UIFont *font) {
        UIFont *custom = font ? [UIFont fontWithName:name size:font.pointSize] : nil;
        ((void(*)(id, SEL, id))prior)(owner, sel, custom ?: font);
    }), method_getTypeEncoding(method));
}
