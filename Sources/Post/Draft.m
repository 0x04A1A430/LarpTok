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
    NSArray *extras = snapshot[@"extras"];
    __weak UIView *weakCell = cell;
    __weak UIViewController *weakTop = top;
    BOOL (^valid)(void) = ^BOOL{
        UIView *source = weakCell;
        id current = ownDraft(source);
        return source.window.isKeyWindow && [source isDescendantOfView:weakTop.viewIfLoaded] &&
            LTEnabled(@"media.draftSource") && [account isEqual:LTObject(current, @"userID")] &&
            [identifier isEqual:LTObject(current, @"draftID")] && [snapshot isEqual:LTDraftSnapshot(current)];
    };
    NSUInteger count = [snapshot[@"mix"][@"sounds"] count];
    NSDictionary *firstSound = [snapshot[@"mix"][@"sounds"] firstObject];
    BOOL repeats = [firstSound[@"repeats"] integerValue] > 0;
    NSString *message = snapshot ? LTTitle(@"Готовая копия может быть устаревшей. Сборка клипов без эффектов. Части Live Photo сохраняются отдельно.",
        @"A saved copy may be out of date. Joining clips excludes effects. Live Photo parts are separate.")
        : LTTitle(@"Для этого черновика нет доступных исходников.", @"No accessible media in this draft.");
    if (count) message = [message stringByAppendingString:LTTitle(
        @" Вариант «Со звуком» добавит музыку и озвучку из папки черновика.",
        @" The mix includes available local music and voiceovers.")];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Экспорт черновика", @"Export draft")
        message:message preferredStyle:UIAlertControllerStyleAlert];
    typedef enum { Sources, Extras, Saved, Join, JoinFull, Mix, RepeatMusic, Original } DraftAction;
    NSURL *single = LTDraftSingleClip(snapshot);
    void (^choose)(NSString *, DraftAction) = ^(NSString *title, DraftAction mode) {
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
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
            if (mode == Sources || mode == Extras) {
                UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
                    initForExportingURLs:(mode == Extras ? extras : urls) asCopy:YES];
                [top presentViewController:picker animated:YES completion:nil];
                LTRecord(@"media.draftPicker", 1);
                return;
            }
            id user = LTObject(NSClassFromString(@"AWEUser"), @"currentUser");
            NSString *name = LTEnabled(@"media.author") ? LTPostName(LTObject(user, @"mentionUniqueID"),
                LTObject(ownDraft(weakCell), @"title")) : @"LarpTok";
            NSURL *source = mode == Original ? single : (mode == Saved ? snapshot[@"render"] : nil);
            NSMutableDictionary *timeline = [(mode == JoinFull ? LTDraftFullTimeline(snapshot) : snapshot) mutableCopy];
            if (mode == RepeatMusic) timeline[@"repeatMusic"] = @YES;
            else if (mode != Mix) [timeline removeObjectForKey:@"mix"];
            LTSaveDraftMovie(top, timeline.copy, source, name, valid);
        }]];
    };
    if (snapshot[@"render"]) choose(LTTitle(@"Готовая копия", @"Saved video"), Saved);
    if (repeats) choose(LTTitle(@"Со звуком и повторами музыки", @"Mix with music repeats"), RepeatMusic);
    if (count) choose([NSString stringWithFormat:LTTitle(@"Со звуком (+%lu)", @"Mix in audio (+%lu)"),
                       (unsigned long)count], Mix);
    if (single) choose(clips.count ? LTTitle(@"Оригинал без обрезки", @"Full original clip")
                                   : LTTitle(@"Видеофайл черновика", @"Draft video file"), Original);
    if (ranges.count) {
        choose(clips.count == 1 ? LTTitle(@"Обрезанное видео", @"Trimmed video") :
               LTTitle(@"Собрать по обрезкам", @"Join trimmed clips"), Join);
    }
    if (clips.count > 1) choose(LTTitle(@"Соединить целые клипы", @"Join full clips"), JoinFull);
    if (urls.count) choose([NSString stringWithFormat:LTTitle(@"Исходники в Файлы (%lu)", @"Sources to Files (%lu)"),
                           (unsigned long)urls.count], Sources);
    if (extras.count) choose([NSString stringWithFormat:LTTitle(@"Обложки и озвучка в Файлы (%lu)", @"Covers and voiceovers to Files (%lu)"),
                             (unsigned long)extras.count], Extras);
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
