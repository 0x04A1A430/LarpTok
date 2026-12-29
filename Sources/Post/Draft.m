#import "../Runtime.h"
#import "Draft.h"
#import "DraftMovie.h"
#import "Filenames.h"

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
    NSString *account = [LTObject(draft, @"userID") copy];
    NSDictionary *snapshot = LTDraftSnapshot(draft);
    NSArray *urls = snapshot[@"sources"], *clips = snapshot[@"clips"], *ranges = snapshot[@"ranges"];
    __weak UIView *weakCell = cell;
    __weak UIViewController *weakTop = top;
    BOOL (^valid)(void) = ^BOOL{
        UIView *source = weakCell;
        id current = ownDraft(source);
        return source.window.isKeyWindow && [source isDescendantOfView:weakTop.viewIfLoaded] &&
            LTEnabled(@"media.draftSource") && [account isEqual:LTObject(current, @"userID")] &&
            [identifier isEqual:LTObject(current, @"draftID")] && [snapshot isEqual:LTDraftSnapshot(current)];
    };
    NSString *message = snapshot ? LTTitle(@"Готовая копия может быть устаревшей. Сборка клипов не включает эффекты и добавленную музыку. Части Live Photo сохраняются отдельно.",
        @"A saved copy may be out of date. Joining clips excludes effects and added music. Live Photo parts are separate.")
        : LTTitle(@"Для этого черновика нет доступных исходников.", @"No accessible media in this draft.");
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Экспорт черновика", @"Export draft")
        message:message preferredStyle:UIAlertControllerStyleAlert];
    void (^choose)(NSString *, NSInteger) = ^(NSString *title, NSInteger mode) {
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            if (!valid()) {
                LTRecord(@"media.draftChanged", 1);
                if (top.viewIfLoaded.window.isKeyWindow) {
                    UIAlertController *error = [UIAlertController alertControllerWithTitle:@"LarpTok"
                        message:LTTitle(@"Черновик изменился. Откройте его заново.", @"The draft changed. Reopen it.")
                        preferredStyle:UIAlertControllerStyleAlert];
                    [error addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
                    [top presentViewController:error animated:YES completion:nil];
                }
                return;
            }
            if (mode == 0) {
                UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
                    initForExportingURLs:urls asCopy:YES];
                [top presentViewController:picker animated:YES completion:nil];
                LTRecord(@"media.draftPicker", 1);
                return;
            }
            id user = LTObject(NSClassFromString(@"AWEUser"), @"currentUser");
            NSString *name = LTEnabled(@"media.author") ? LTPostName(LTObject(user, @"mentionUniqueID"),
                LTObject(ownDraft(weakCell), @"title")) : @"LarpTok";
            LTSaveDraftMovie(top, snapshot, mode == 2, name, valid);
        }]];
    };
    if (snapshot[@"render"]) choose(LTTitle(@"Готовая копия", @"Saved video"), 1);
    if (clips.count > 1 || ranges.count) {
        choose(ranges.count ? LTTitle(@"Собрать по обрезкам", @"Join trimmed clips")
                            : LTTitle(@"Соединить целые клипы", @"Join full clips"), 2);
    }
    if (urls.count) choose([NSString stringWithFormat:LTTitle(@"Исходники в Файлы (%lu)", @"Sources to Files (%lu)"),
                           (unsigned long)urls.count], 0);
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
        UIAction *open = [UIAction actionWithTitle:LTTitle(@"Экспорт", @"Export") image:nil identifier:nil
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
