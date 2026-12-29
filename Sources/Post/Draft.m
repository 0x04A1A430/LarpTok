#import "../Runtime.h"
#import "Draft.h"

static char exportKey;

static id ownDraft(UIView *cell) {
    id draft = LTObject(LTObject(cell, @"cellModel"), @"draft");
    NSString *owner = LTObject(draft, @"userID");
    if (!LTDraftText(owner) || !LTDraftText(LTObject(draft, @"draftID")) ||
        ![owner isEqual:LTObject(LTObject(NSClassFromString(@"AWEUser"), @"currentUser"), @"userID")]) return nil;
    return draft;
}

static void exportDraft(UIView *cell, UIButton *button) {
    UIViewController *top = LTTopController(cell.window);
    id draft = ownDraft(cell);
    if (!draft || !cell.window.isKeyWindow || ![cell isDescendantOfView:top.viewIfLoaded] ||
        !LTEnabled(@"media.draftSource") || button.hidden) return;
    NSString *identifier = [LTObject(draft, @"draftID") copy];
    NSURL *url = LTDraftURL(draft);
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Исходник черновика", @"Draft source")
        message:url ? LTTitle(@"Монтаж, эффекты и музыка могут отсутствовать в исходном видео.",
                               @"The source video may not include edits, effects or music.")
                    : LTTitle(@"В папке этого черновика нет доступного MP4 или MOV.", @"No accessible MP4 or MOV in this draft.")
        preferredStyle:UIAlertControllerStyleAlert];
    if (url) [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Сохранить в Файлы", @"Save to Files")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            id current = ownDraft(cell);
            if (!cell.window.isKeyWindow || !LTEnabled(@"media.draftSource") ||
                ![identifier isEqual:LTObject(current, @"draftID")] || ![url isEqual:LTDraftURL(current)]) {
                LTRecord(@"media.draftChanged", 1);
                return;
            }
            UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
                initForExportingURLs:@[url] asCopy:YES];
            [top presentViewController:picker animated:YES completion:nil];
            LTRecord(@"media.draftPicker", 1);
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Закрыть", @"Close") style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:sheet animated:YES completion:nil];
}

static void layout(UIView *cell) {
    UIButton *button = objc_getAssociatedObject(cell, &exportKey);
    if (!LTEnabled(@"media.draftSource") || cell.bounds.size.width < 102 || cell.bounds.size.height < 100 || !ownDraft(cell)) {
        button.hidden = YES;
        return;
    }
    if (!button) {
        __weak UIView *weak = cell;
        UIAction *open = [UIAction actionWithTitle:LTTitle(@"Исходник", @"Source") image:nil identifier:nil
            handler:^(UIAction *action) { exportDraft(weak, action.sender); }];
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:open];
        button.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        button.tintColor = UIColor.whiteColor;
        button.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.65];
        button.layer.cornerRadius = 16;
        objc_setAssociatedObject(cell, &exportKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [cell addSubview:button];
    }
    button.hidden = NO;
    button.frame = CGRectMake(6, 6, 88, 36);
}

void LTInstallDraftExport(void) {
    NSString *name = @"AWEVideoDraftBoxCollectionViewCell";
    Class cls = NSClassFromString(name);
    if (!LTMethod(cls, @selector(layoutSubviews), "v16@0:8") ||
        !LTMethod(cls, NSSelectorFromString(@"cellModel"), "@16@0:8")) {
        LTRecord(@"media.draftSource", -1);
        return;
    }
    LTRecord(@"media.draftSource", 0);
    LTAfter(name, @"layoutSubviews", ^(id cell) { layout(cell); });
    LTAfter(name, @"prepareForReuse", ^(id cell) {
        UIButton *button = objc_getAssociatedObject(cell, &exportKey);
        button.hidden = YES;
    });
}
