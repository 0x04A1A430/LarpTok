#import "../Runtime.h"
#import "../Region.h"
#import "UploadDate.h"
#import "Author.h"

static char likesKey, metadataKey, dateKey, dateValueKey;
static NSHashTable *authors, *thumbnails;
static BOOL showLikes, showDate;
static NSTimer *timeUpdate;

static void metadata(id owner);

static void scheduleTimeUpdate(NSTimeInterval delay) {
    if (delay <= 0 || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (timeUpdate && timeUpdate.fireDate.timeIntervalSinceNow <= delay) return;
    [timeUpdate invalidate];
    timeUpdate = [NSTimer scheduledTimerWithTimeInterval:MAX(1, delay) repeats:NO block:^(NSTimer *timer) {
        timeUpdate = nil;
        for (id owner in authors.allObjects) {
            UIView *view = LTObject(owner, @"viewIfLoaded");
            if (view.window && !view.hidden) metadata(owner);
        }
        for (UIView *cell in thumbnails.allObjects) {
            if (!cell.window || cell.hidden) continue;
            objc_setAssociatedObject(cell, &dateValueKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [cell setNeedsLayout];
        }
    }];
}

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
        if (key == &metadataKey || key == &dateKey) {
            label.backgroundColor = UIColor.clearColor;
            label.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
            label.textColor = [UIColor colorWithWhite:1 alpha:0.92];
            label.layer.shadowColor = UIColor.blackColor.CGColor;
            label.layer.shadowOffset = CGSizeMake(0, 1);
            label.layer.shadowOpacity = 0.65;
            label.layer.shadowRadius = 2;
        } else {
            label.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
            label.textColor = UIColor.whiteColor;
            label.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
            label.layer.cornerRadius = 5;
            label.clipsToBounds = YES;
            label.textAlignment = NSTextAlignmentCenter;
        }
        label.userInteractionEnabled = NO;
        objc_setAssociatedObject(view, key, label, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [view addSubview:label];
    }
    label.hidden = NO;
    if (![label.text isEqual:value]) label.text = value;
    return label;
}

static char rowKey, layoutKey;

@interface LTAuthorRow : NSObject
@property(nonatomic, weak) UILabel *nativeName, *nativeTime;
@property(nonatomic, weak) UIView *host, *layoutView;
@property(nonatomic, strong) UILabel *name, *time;
@property(nonatomic, copy) NSString *handle, *flag;
@property(nonatomic) CGFloat nameAlpha, timeAlpha;
@property(nonatomic) BOOL placing;
- (void)restore;
- (void)place;
@end

@implementation LTAuthorRow
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _name = [UILabel new];
    _time = [UILabel new];
    for (UILabel *part in @[_name, _time]) {
        part.backgroundColor = UIColor.clearColor;
        part.userInteractionEnabled = NO;
        part.hidden = YES;
    }
    _name.adjustsFontSizeToFitWidth = YES;
    _name.minimumScaleFactor = 0.65;
    _name.lineBreakMode = NSLineBreakByTruncatingTail;
    _time.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    return self;
}

- (void)restore {
    if (_nameAlpha && _nativeName.alpha == 0) _nativeName.alpha = _nameAlpha;
    if (_timeAlpha && _nativeTime.alpha == 0) _nativeTime.alpha = _timeAlpha;
    _nameAlpha = _timeAlpha = 0;
    if (!_name.hidden) _name.hidden = YES;
    if (!_time.hidden) _time.hidden = YES;
}

- (void)place {
    if (_placing || !NSThread.isMainThread) return;
    _placing = YES;
    @try {
        [self updateFrames];
    } @finally {
        _placing = NO;
    }
}

- (void)updateFrames {
    UIView *host = _host;
    UILabel *label = _nativeName;
    if (!host.window || !label || ![label isDescendantOfView:host] || label.hidden ||
        (label.alpha == 0 && !_nameAlpha)) { [self restore]; return; }
    NSString *base = _handle ?: label.text;
    if (!base.length) { [self restore]; return; }
    CGRect anchor = [label convertRect:label.bounds toView:host];
    CGRect safe = [host.window convertRect:host.window.safeAreaLayoutGuide.layoutFrame toView:host];
    CGFloat left = CGRectGetMinX(anchor), center = CGRectGetMidY(anchor);
    CGFloat edge = CGRectGetMaxX(safe) - 74; // Keep clear of the right-hand actions.
    // Include native verification, streak and Photo views, even in nested stack views.
    for (UIView *part = label; part && part != host; part = part.superview) {
        UIView *parent = part.superview;
        if (parent.hidden || parent.alpha <= 0.01) { [self restore]; return; }
        for (UIView *sibling in parent.subviews) {
            if (sibling == part || sibling == _name || sibling == _time || sibling.hidden ||
                sibling.alpha <= 0.01 || CGRectIsEmpty(sibling.bounds) ||
                (sibling == _nativeTime && _time.text.length)) continue;
            CGRect frame = [sibling convertRect:sibling.bounds toView:host];
            edge = LTAuthorRightEdge(edge, left, center, CGRectGetMinX(frame), CGRectGetMinY(frame), frame.size.height);
        }
    }
    if (host.clipsToBounds) edge = MIN(edge, CGRectGetMaxX(host.bounds));
    if (edge - left < 24 || CGRectGetHeight(anchor) < 1) { [self restore]; return; }
    UIFont *font = label.font ?: [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    if (![_name.font isEqual:font]) _name.font = font;
    UIColor *color = label.textColor ?: UIColor.whiteColor;
    if (![_name.textColor isEqual:color] || !_time.textColor) {
        _name.textColor = color;
        _time.textColor = [color colorWithAlphaComponent:0.78];
    }
    CGFloat available = edge - left;
    NSString *text = base;
    if (_flag.length && ![base hasSuffix:_flag]) {
        NSString *flagged = [base stringByAppendingFormat:@" %@", _flag];
        if (ceil([flagged sizeWithAttributes:@{NSFontAttributeName:font}].width) + 1 <= available) text = flagged;
    }
    if (![_name.text isEqual:text]) _name.text = text;
    CGSize size = _name.intrinsicContentSize;
    CGSize stamp = _time.intrinsicContentSize;
    LTAuthorLayout fit = LTAuthorFit(available, size.width, _time.text.length ? stamp.width : 0);
    if (!fit.nameWidth) { [self restore]; return; }
    if (_name.superview != host) [host addSubview:_name];
    if (_time.superview != host) [host addSubview:_time];
    CGRect frame = CGRectMake(left, center - ceil(size.height) / 2, fit.nameWidth, ceil(size.height));
    if (!CGRectEqualToRect(_name.frame, frame)) _name.frame = frame;
    if (_name.hidden) _name.hidden = NO;
    if (label.alpha > 0) { _nameAlpha = label.alpha; label.alpha = 0; }
    if (_nativeTime.alpha > 0 && _time.text.length) { _timeAlpha = _nativeTime.alpha; _nativeTime.alpha = 0; }
    if (fit.showTime) {
        CGRect next = CGRectMake(CGRectGetMaxX(frame), center - ceil(stamp.height) / 2, ceil(stamp.width) + 1, ceil(stamp.height));
        if (!CGRectEqualToRect(_time.frame, next)) _time.frame = next;
    }
    if (_time.hidden == fit.showTime) _time.hidden = !fit.showTime;
}
@end

static void clearRow(id owner) {
    LTAuthorRow *row = objc_getAssociatedObject(owner, &rowKey);
    if (!row) return;
    [row restore];
    [row.name removeFromSuperview];
    [row.time removeFromSuperview];
    if (objc_getAssociatedObject(row.layoutView, &layoutKey) == row)
        objc_setAssociatedObject(row.layoutView, &layoutKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(owner, &rowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void displayName(id owner, id post) {
    UIView *host = LTObject(owner, @"viewIfLoaded");
    UILabel *label = LTAuthorTextLabel(LTObject(owner, @"authorButton"));
    if (![label isKindOfClass:UILabel.class] || !post) { clearRow(owner); return; }
    NSString *handle = LTEnabled(@"display.handle") ? LTAuthorHandle(LTObject(post, @"author")) : nil;
    NSString *flag = LTEnabled(@"display.region") ? LTRegionFlag(LTObject(post, @"region")) : nil;
    NSTimeInterval delay = 0;
    NSString *stamp = showDate ? LTFeedTimestamp(LTUploadDate(LTObject(post, @"createTime")), NSDate.date,
                                                 NSTimeZone.localTimeZone, &delay) : nil;
    if (!handle && !flag && !stamp) { clearRow(owner); return; }
    UIView *layout = LTObject(owner, @"authorView") ?: host;
    UILabel *nativeTime = stamp ? LTObject(owner, @"timeStampLabel") : nil;
    if (![nativeTime isKindOfClass:UILabel.class]) nativeTime = nil;
    LTAuthorRow *row = objc_getAssociatedObject(owner, &rowKey);
    if (!row || row.host != host || row.layoutView != layout || row.nativeName != label || row.nativeTime != nativeTime) {
        clearRow(owner);
        row = [LTAuthorRow new];
        row.host = host;
        row.layoutView = layout;
        row.nativeName = label;
        row.nativeTime = nativeTime;
        objc_setAssociatedObject(owner, &rowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(layout, &layoutKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSString *username = handle ? [@"@" stringByAppendingString:handle] : nil;
    if (username && ![username isEqual:row.handle]) LTRecord(@"display.handle", 1);
    row.handle = username;
    row.flag = flag;
    row.time.text = stamp ? [@" · " stringByAppendingString:stamp] : nil;
    [row place];
    scheduleTimeUpdate(delay);
}

static void metadata(id owner) {
    UIView *view = LTObject(owner, @"viewIfLoaded");
    if (![view isKindOfClass:UIView.class]) return;
    [authors addObject:owner];
    id post = LTObject(owner, @"model");
    displayName(owner, post);
    NSString *duration = nil;
    if (LTEnabled(@"display.duration")) {
        id video = LTObject(post, @"video");
        SEL sel = NSSelectorFromString(@"durationS");
        Method method = LTMethod(object_getClass(video), sel, "d16@0:8");
        double seconds = method ? ((double(*)(id,SEL))method_getImplementation(method))(video, sel) : 0;
        if (seconds > 0 && seconds < 86400) {
            int rounded = (int)ceil(seconds);
            duration = [NSString stringWithFormat:@"%d:%02d", rounded / 60, rounded % 60];
        }
    }
    UILabel *label = overlay(view, &metadataKey, duration);
    if (label) {
        label.frame = CGRectMake(0, -19, ceil(label.intrinsicContentSize.width), 17);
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
        if (!stamp || stamp.hidden) return;
        objc_setAssociatedObject(cell, &dateValueKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        stamp.hidden = YES;
        return;
    }
    // Collection cells are reused, and layout can run repeatedly for the same post.
    if (!stamp || ![date isEqual:objc_getAssociatedObject(cell, &dateValueKey)]) {
        NSTimeInterval delay;
        NSString *shortDate = LTFeedTimestamp(date, NSDate.date, NSTimeZone.localTimeZone, &delay);
        if (cell.window) scheduleTimeUpdate(delay);
        stamp = overlay(cell, &dateKey, shortDate);
        if (!shortDate) return;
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
    for (NSString *name in @[@"LTOptionChanged", NSCurrentLocaleDidChangeNotification, UIApplicationSignificantTimeChangeNotification,
                             UIApplicationDidBecomeActiveNotification, UIApplicationWillResignActiveNotification,
                             NSSystemTimeZoneDidChangeNotification, NSCalendarDayChangedNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) {
                if ([name isEqual:@"LTOptionChanged"] &&
                    ![@[@"display.likes", @"display.timestamp", @"display.duration", @"display.region", @"display.handle"] containsObject:note.object]) return;
                [timeUpdate invalidate];
                timeUpdate = nil;
                if ([name isEqual:UIApplicationWillResignActiveNotification]) return;
                readThumbnailOptions();
                for (UIView *cell in thumbnails.allObjects) {
                    objc_setAssociatedObject(cell, &dateValueKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    [cell setNeedsLayout];
                }
                for (id owner in authors.allObjects) metadata(owner);
            }];
    }
    for (NSString *event in @[@"layoutSubviews", @"didMoveToWindow"])
        LTAfter(@"AWEPlayInteractionAuthorView", event, ^(id view) {
            LTAuthorRow *row = objc_getAssociatedObject(view, &layoutKey);
            [row place];
        });
    for (NSString *event in @[@"containerPrepareForReuse", @"componentViewDidDisposed"])
        LTAfter(@"AWEPlayInteractionAuthorElement", event, ^(id owner) {
            clearRow(owner);
            [authors removeObject:owner];
        });
    LTAfter(@"AWEPlayInteractionAuthorElement", @"containerWillDisplay", ^(id owner) { metadata(owner); });
    LTAfter(@"AWEPlayInteractionAuthorElement", @"updateAuthorLabel", ^(id owner) { metadata(owner); });
}
