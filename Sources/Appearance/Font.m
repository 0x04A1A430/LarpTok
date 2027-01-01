#import "../Runtime.h"
#import "FontRuns.h"
#import <CoreText/CoreText.h>
#include <stdlib.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSString *const fontKey = @"larptok.font.file";
static NSString *const choiceKey = @"larptok.font.choice";
static NSString *const enabledKey = @"larptok.font.enabled";

static NSArray<NSArray<NSString *> *> *fonts(void) {
    return @[
        @[@"system", LTTitle(@"Системный", @"System")],
        @[@"AvenirNext-Regular", @"Avenir Next"], @[@"HelveticaNeue", @"Helvetica Neue"],
        @[@"Futura-Medium", @"Futura"], @[@"GillSans", @"Gill Sans"],
        @[@"Optima-Regular", @"Optima"], @[@"Georgia", @"Georgia"],
        @[@"Baskerville", @"Baskerville"], @[@"Palatino-Roman", @"Palatino"]
    ];
}

static NSURL *directory(void) {
    NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
        inDomains:NSUserDomainMask].firstObject;
    return [support URLByAppendingPathComponent:@"LarpTok" isDirectory:YES];
}

static NSURL *importedFile(void) {
    NSString *file = [NSUserDefaults.standardUserDefaults stringForKey:fontKey];
    if (!file || ![@[@"selected.ttf", @"selected.otf", @"selected.ttc"] containsObject:file]) return nil;
    return [directory() URLByAppendingPathComponent:file];
}

static id fontDescriptor(NSURL *url) {
    if (!url) return nil;
    NSArray *descriptors = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url));
    return descriptors.firstObject;
}

static NSString *fontName(id descriptor) {
    if (!descriptor) return nil;
    return CFBridgingRelease(CTFontDescriptorCopyAttribute((__bridge CTFontDescriptorRef)descriptor, kCTFontNameAttribute));
}

static void notice(NSString *text) {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"LarpTok" message:text
        preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [LTTopController(nil) presentViewController:sheet animated:YES completion:nil];
}

@interface LTFontPicker : UITableViewController <UIDocumentPickerDelegate>
@property(nonatomic, copy) NSArray<NSArray<NSString *> *> *choices;
@property(nonatomic, strong) UIFont *preview;
@end

@implementation LTFontPicker
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = LTTitle(@"Свои шрифты", @"Custom fonts");
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePanel)];
    [self reloadFonts];
}

- (void)closePanel { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)reloadFonts {
    self.choices = fonts();
    self.preview = nil;
    id descriptor = fontDescriptor(importedFile());
    NSString *name = fontName(descriptor);
    if (name.length) {
        self.preview = CFBridgingRelease(CTFontCreateWithFontDescriptor((__bridge CTFontDescriptorRef)descriptor, 17, NULL));
        self.choices = [self.choices arrayByAddingObject:@[@"imported", name]];
    }
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 1 ? self.choices.count : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return LTTitle(@"Изменения применятся после перезапуска TikTok.",
                                     @"Restart TikTok to apply changes.");
    if (section == 2) return LTTitle(@"TTF, OTF или TTC до 32 МБ. Новый файл заменит предыдущий.",
                                     @"TTF, OTF or TTC up to 32 MB. A new file replaces the previous import.");
    return nil;
}

- (void)toggle:(UISwitch *)sender {
    [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:enabledKey];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    if (path.section == 0) {
        cell.textLabel.text = self.title;
        UISwitch *toggle = [UISwitch new];
        toggle.onTintColor = self.navigationController.view.tintColor;
        toggle.on = [NSUserDefaults.standardUserDefaults boolForKey:enabledKey];
        [toggle addTarget:self action:@selector(toggle:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (path.section == 1) {
        NSArray *item = self.choices[path.row];
        NSString *choice = item[0];
        cell.textLabel.text = item[1];
        UIFont *font;
        if ([choice isEqual:@"system"]) font = [UIFont systemFontOfSize:17];
        else if ([choice isEqual:@"imported"]) font = self.preview;
        else font = [UIFont fontWithName:choice size:17];
        if (font) {
            cell.textLabel.font = [UIFontMetrics.defaultMetrics scaledFontForFont:font];
            cell.textLabel.adjustsFontForContentSizeCategory = YES;
        } else {
            cell.textLabel.textColor = UIColor.secondaryLabelColor;
            cell.userInteractionEnabled = NO;
        }
        if ([choice isEqual:[NSUserDefaults.standardUserDefaults stringForKey:choiceKey]]) {
            cell.accessoryType = UITableViewCellAccessoryCheckmark;
            cell.accessibilityTraits |= UIAccessibilityTraitSelected;
        }
    } else {
        cell.textLabel.text = LTTitle(@"Импортировать шрифт", @"Import font");
        cell.textLabel.textColor = self.view.tintColor;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (path.section == 1) {
        NSString *choice = self.choices[path.row][0];
        [NSUserDefaults.standardUserDefaults setObject:choice forKey:choiceKey];
        if (![choice isEqual:@"system"]) [NSUserDefaults.standardUserDefaults setBool:YES forKey:enabledKey];
        [tableView reloadData];
    } else if (path.section == 2) {
        UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
            initForOpeningContentTypes:@[UTTypeFont] asCopy:YES];
        picker.delegate = self;
        [self presentViewController:picker animated:YES completion:nil];
    }
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *file = urls.firstObject;
    NSString *ext = file.pathExtension.lowercaseString;
    NSNumber *size = nil;
    [file getResourceValue:&size forKey:NSURLFileSizeKey error:NULL];
    if (!file.isFileURL || ![@[@"ttf", @"otf", @"ttc"] containsObject:ext] ||
        !size || size.unsignedLongLongValue > 32*1024*1024 || !fontName(fontDescriptor(file)).length) {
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
    [NSUserDefaults.standardUserDefaults setObject:@"imported" forKey:choiceKey];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:enabledKey];
    [self reloadFonts];
}
@end

static UIFont *replacementBody(NSString *name, UIFont *font) {
    if (![font isKindOfClass:UIFont.class]) return nil;
    if ([font.fontName isEqual:name]) return nil;
    NSString *face = font.fontName.lowercaseString;
    if ([face containsString:@"emoji"] || [face containsString:@"icon"] ||
        [face containsString:@"symbol"] || [face containsString:@"dingbat"]) return nil;
    UIFont *custom = [UIFont fontWithName:name size:font.pointSize];
    if (!custom) return nil;
    UIFontDescriptorSymbolicTraits traits = font.fontDescriptor.symbolicTraits &
        (UIFontDescriptorTraitBold | UIFontDescriptorTraitItalic);
    if (!traits) return custom;
    UIFontDescriptor *styled = [custom.fontDescriptor fontDescriptorWithSymbolicTraits:traits];
    UIFont *variant = styled ? [UIFont fontWithDescriptor:styled size:font.pointSize] : nil;
    // A custom family often has only a regular face. Keep the custom font
    // for bold/italic text instead of silently falling back to system type.
    return variant && (variant.fontDescriptor.symbolicTraits & traits) == traits ? variant : custom;
}

static UIFont *replacement(NSString *name, UIFont *font) {
    // UIFont system factories are hooked below and replacement itself asks
    // UIFont for a descriptor font. Re-enter through those hooks is fatal.
    static _Thread_local BOOL replacing;
    if (replacing) return nil;
    replacing = YES;
    UIFont *result = replacementBody(name, font);
    replacing = NO;
    return result;
}

static NSMutableSet<NSString *> *labelClasses;

static BOOL installLabel(Class cls, NSString *name) {
    // YYLabel and TikTok's composite views are not UILabel subclasses. Some
    // expose only a font (user names), others only rich text (folding captions).
    if (![cls isSubclassOfClass:UIView.class]) return NO;
    if (!labelClasses) labelClasses = [NSMutableSet set];
    NSString *key = [NSString stringWithFormat:@"%p", cls];
    if ([labelClasses containsObject:key]) return NO;
    SEL plain = @selector(setFont:), rich = @selector(setAttributedText:);
    Method fontMethod = LTMethod(cls, plain, "v24@0:8@16");
    Method textMethod = LTMethod(cls, rich, "v24@0:8@16");
    if (fontMethod) {
        void (*setFont)(id, SEL, id) = (void *)method_getImplementation(fontMethod);
        class_replaceMethod(cls, plain, imp_implementationWithBlock(^(UIView *label, UIFont *font) {
            setFont(label, plain, replacement(name, font) ?: font);
        }), method_getTypeEncoding(fontMethod));
    }
    if (textMethod) {
        void (*setRich)(id, SEL, id) = (void *)method_getImplementation(textMethod);
        class_replaceMethod(cls, rich, imp_implementationWithBlock(^(UIView *label, id text) {
            if ([text isKindOfClass:NSAttributedString.class]) {
                text = LTFontRuns(text, NSFontAttributeName, NSAttachmentAttributeName,
                    LTObject(label, @"font"), ^id(id font) { return replacement(name, font); });
            }
            setRich(label, rich, text);
        }), method_getTypeEncoding(textMethod));
    }
    if (fontMethod || textMethod) {
        [labelClasses addObject:key];
        return YES;
    }
    return NO;
}

void LTInstallFont(void) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSURL *url = importedFile();
    // Older versions only saved the imported file.
    [prefs registerDefaults:@{enabledKey: @(url != nil), choiceKey: url ? @"imported" : @"system"}];
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTFont" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            LTFontPicker *picker = [[LTFontPicker alloc] initWithStyle:UITableViewStyleInsetGrouped];
            [LTTopController(nil) presentViewController:LTMenuNavigation(picker, NO)
                                              animated:YES completion:nil];
        }];
    NSString *name = [prefs stringForKey:choiceKey];
    if (![prefs boolForKey:enabledKey] || [name isEqual:@"system"]) return;
    if ([name isEqual:@"imported"]) {
        name = fontName(fontDescriptor(url));
        if (name.length && !CTFontManagerRegisterFontsForURL((__bridge CFURLRef)url, kCTFontManagerScopeProcess, NULL))
            name = nil;
    } else {
        BOOL known = NO;
        for (NSArray *item in fonts()) if ([name isEqual:item[0]]) known = YES;
        if (!known) name = nil;
    }
    if (!name.length || ![UIFont fontWithName:name size:17]) {
        LTRecord(@"font", -1);
        return;
    }
    Class descriptor = NSClassFromString(@"_TtC12TUXSwiftBase17TUXFontDescriptor");
    BOOL installed = LTInstallFontFactories(UIFont.class, descriptor, ^id(id original) {
        return replacement(name, original) ?: original;
    });
    for (NSString *label in @[@"AWEUserNameLabel", @"AWEPlayInteractionDescriptionLabel", @"AWEFoldingLabel",
                              @"AWEPlayInteractionDescriptionTailLabel", @"TTKFeedDragCleanModeCaptionLabel",
                              @"TTKDetailCollectionDescriptionLabel", @"TTKMediaSubtitleLabel", @"TTKDanmakuLabel",
                              @"TTKPhotoModeBackdropLabel", @"TTKCommentTagLabel", @"TTKMusicCycleLoopLabel",
                              @"TTKBioSignatureLabel", @"AWEUserProfilePrivacyLabel", @"TTKUserSuggestionReasonLabel",
                              @"TTKProfileViewsUserCardActivityLabel", @"AWEIMOrgAccountLabel", @"TTKSearchLabel",
                              @"TTKMutualConnectionLabel", @"TUXLabel", @"YYLabel"]) {
        if (installLabel(NSClassFromString(label), name)) installed = YES;
    }
    // Cover screens TikTok renders with plain UIKit text classes.
    for (Class cls in @[UILabel.class, UITextView.class, UITextField.class, UIButton.class]) {
        if (installLabel(cls, name)) installed = YES;
    }
    if (!installed) LTRecord(@"font", -1);
}
