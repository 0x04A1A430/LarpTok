#import "../Runtime.h"
#import "../Region.h"
#import "UploadDate.h"

static char likesKey, metadataKey, dateKey, dateValueKey;
static NSHashTable *authors, *thumbnails;
static BOOL showLikes, showDate;

static void readThumbnailOptions(void) {
    showLikes = LTEnabled(@"display.likes");
    showDate = LTEnabled(@"display.timestamp");
}

static UILabel *overlay(UIView *view, const void *key, NSString *value) {
    UILabel *label = objc_getAssociatedObject(view, key);
    if (!value.length) {
        label.hidden = YES;
        return nil;
    }
    if (!label) {
        label = [UILabel new];
        label.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
        label.textColor = UIColor.whiteColor;
        label.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
        label.layer.cornerRadius = 5;
        label.clipsToBounds = YES;
        label.textAlignment = NSTextAlignmentCenter;
        label.userInteractionEnabled = NO;
        objc_setAssociatedObject(view, key, label, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [view addSubview:label];
    }
    label.hidden = NO;
    if (![label.text isEqual:value]) label.text = value;
    return label;
}

static void displayName(id owner, id post) {
    static char nameKey;
    UILabel *label = LTObject(LTObject(owner, @"authorButton"), @"authorLabel");
    if (![label isKindOfClass:UILabel.class]) return;
    NSArray<NSAttributedString *> *saved = objc_getAssociatedObject(label, &nameKey);
    BOOL showHandle = LTEnabled(@"display.handle"), showRegion = LTEnabled(@"display.region");
    if (!saved && !showHandle && !showRegion) return;
    NSAttributedString *current = label.attributedText;
    if (!current && label.text.length) current = [[NSAttributedString alloc] initWithString:label.text];
    // Reused labels may already contain native text for a different post.
    NSAttributedString *source = current && [saved.lastObject isEqualToAttributedString:current] ? saved.firstObject : current;
    id handle = showHandle ? LTObject(LTObject(post, @"author"), @"mentionUniqueID") : nil;
    id region = showRegion ? LTObject(post, @"region") : nil;
    NSAttributedString *next = LTFeedName(source, handle, region);
    if (next && ![current isEqualToAttributedString:next]) label.attributedText = next;
    NSArray *state = next != source ? @[[source copy], [label.attributedText copy] ?: next] : nil;
    objc_setAssociatedObject(label, &nameKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void metadata(id owner) {
    UIView *view = LTObject(owner, @"viewIfLoaded");
    if (![view isKindOfClass:UIView.class]) return;
    [authors addObject:owner];
    id post = LTObject(owner, @"model");
    displayName(owner, post);
    NSMutableArray *parts = [NSMutableArray array];
    if (LTEnabled(@"display.timestamp")) {
        NSString *stamp = LTUploadLabel(LTUploadDate(LTObject(post, @"createTime")), NO);
        if (stamp.length) [parts addObject:stamp];
    }
    if (LTEnabled(@"display.duration")) {
        id video = LTObject(post, @"video");
        SEL sel = NSSelectorFromString(@"durationS");
        Method method = LTMethod(object_getClass(video), sel, "d16@0:8");
        double seconds = method ? ((double(*)(id,SEL))method_getImplementation(method))(video, sel) : 0;
        if (seconds > 0 && seconds < 86400) {
            int rounded = (int)ceil(seconds);
            [parts addObject:[NSString stringWithFormat:@"%d:%02d", rounded / 60, rounded % 60]];
        }
    }
    UILabel *label = overlay(view, &metadataKey, [parts componentsJoinedByString:@" · "]);
    if (label) {
        label.frame = CGRectMake(0, -21, label.intrinsicContentSize.width + 10, 19);
        LTRecord(@"display.metadata", 1);
    }
}

static void thumbnail(UIView *cell) {
    [thumbnails addObject:cell];
    id model = (showLikes || showDate) ? LTObject(cell, @"model") : nil;
    id likes = showLikes ? LTObject(LTObject(model, @"statistics"), @"diggCount") : nil;
    NSString *text = [likes isKindOfClass:NSNumber.class] ? [@"♥ " stringByAppendingString:[likes stringValue]] : nil;
    UILabel *label = overlay(cell, &likesKey, text);
    if (label) label.frame = CGRectMake(5, 5, label.intrinsicContentSize.width + 10, 20);

    NSDate *date = showDate ? LTUploadDate(LTObject(model, @"createTime")) : nil;
    UILabel *stamp = objc_getAssociatedObject(cell, &dateKey);
    if (!date) {
        stamp.hidden = YES;
        return;
    }
    // Collection cells are reused, and layout can run repeatedly for the same post.
    if (![date isEqual:objc_getAssociatedObject(cell, &dateValueKey)]) {
        stamp = overlay(cell, &dateKey, LTUploadLabel(date, YES));
        stamp.adjustsFontSizeToFitWidth = YES;
        stamp.minimumScaleFactor = 0.75;
        objc_setAssociatedObject(cell, &dateValueKey, date, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        LTRecord(@"display.uploadDate", 1);
    }
    CGFloat width = CGRectGetWidth(cell.bounds) - 10;
    CGFloat y = label ? 28 : 5;
    stamp.hidden = width < 50 || CGRectGetHeight(cell.bounds) < y + 20;
    if (!stamp.hidden) stamp.frame = CGRectMake(5, y, MIN(width, stamp.intrinsicContentSize.width + 10), 20);
}

static void installFollowing(void) {
    Class cls = NSClassFromString(@"AWEFeedContainerViewController");
    SEL sel = @selector(viewDidAppear:);
    Method method = LTMethod(cls, sel, "v20@0:8B16");
    LTRecord(@"display.following", method ? 0 : -1);
    if (!method) return;
    IMP prior = method_getImplementation(method);
    __block BOOL attempted = NO;
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(id owner, BOOL animated) {
        ((void(*)(id, SEL, BOOL))prior)(owner, sel, animated);
        if (attempted) return;
        attempted = YES;
        if (!LTEnabled(@"display.following")) return;
        id follow = LTObject(owner, @"followItemControl");
        id control = LTObject(owner, @"tabControl");
        NSArray *items = LTObject(control, @"itemList");
        SEL select = NSSelectorFromString(@"switchToItem:");
        Method target = LTMethod(object_getClass(control), select, "v24@0:8@16");
        if (target && follow && [items isKindOfClass:NSArray.class] &&
            [items indexOfObjectIdenticalTo:follow] != NSNotFound) {
            ((void(*)(id,SEL,id))method_getImplementation(target))(control, select, follow);
            LTRecord(@"display.following", 1);
        }
    }), method_getTypeEncoding(method));
}

void LTInstallDisplay(void) {
    installFollowing();
    authors = [NSHashTable weakObjectsHashTable];
    thumbnails = [NSHashTable weakObjectsHashTable];
    readThumbnailOptions();
    LTAfter(@"TTKAwemeListCollectionViewCell", @"layoutSubviews", ^(id owner) { thumbnail(owner); });
    for (NSString *name in @[@"LTOptionChanged", NSCurrentLocaleDidChangeNotification, UIApplicationSignificantTimeChangeNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) {
                if ([name isEqual:@"LTOptionChanged"] &&
                    ![@[@"display.likes", @"display.timestamp", @"display.duration", @"display.region", @"display.handle"] containsObject:note.object]) return;
                readThumbnailOptions();
                for (UIView *cell in thumbnails.allObjects) {
                    objc_setAssociatedObject(cell, &dateValueKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    [cell setNeedsLayout];
                }
                for (id owner in authors.allObjects) metadata(owner);
            }];
    }
    LTAfter(@"AWEPlayInteractionAuthorElement", @"containerWillDisplay", ^(id owner) { metadata(owner); });
    LTAfter(@"AWEPlayInteractionAuthorElement", @"updateAuthorLabel", ^(id owner) { metadata(owner); });
}
