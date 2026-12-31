#import "../Runtime.h"
#import "../Region.h"
#import "UploadDate.h"
#import "Author.h"

static char likesKey, dateKey, dateValueKey;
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
        if (key == &dateKey) {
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

static char rowKey, layoutKey, nativeAlphaKey;

@interface LTAuthorRow : NSObject
@property(nonatomic, weak) UILabel *nativeName, *nativeTime;
@property(nonatomic, weak) UIView *host, *layoutView;
@property(nonatomic, strong) UILabel *name, *time;
@property(nonatomic, copy) NSString *handle, *flag;
@property(nonatomic) CGFloat nameAlpha, timeAlpha;
@property(nonatomic) BOOL placing, photo;
- (void)restore;
- (void)place;
@end

static BOOL photoPost(id post) {
    if (LTFlag(post, @"isPhotoClip")) return YES;
    id photos = LTObject(LTObject(post, @"photoAlbum"), @"photos");
    return [photos isKindOfClass:NSArray.class] && [photos count] > 0;
}

// A stack may reserve space before its first visible child. Count the tag
// or the actual text/image, never the stack's empty leading margin.
static CGFloat photoEdge(UIView *view, UIView *host, UILabel *ignored, CGFloat edge,
                         CGFloat left, CGFloat center, unsigned depth) {
    if (view == ignored || view.hidden || view.alpha <= 0.01 || CGRectIsEmpty(view.bounds)) return edge;
    CGRect frame = [view convertRect:view.bounds toView:host];
    if (CGRectGetMaxX(frame) <= left || CGRectGetMinX(frame) >= edge + 5 ||
        center < CGRectGetMinY(frame) || center > CGRectGetMaxY(frame)) return edge;
    if ([view isKindOfClass:NSClassFromString(@"AWEFeedPhotoAlbumTagView")] ||
        ([view isKindOfClass:UILabel.class] && ((UILabel *)view).text.length) ||
        ([view isKindOfClass:UIImageView.class] && ((UIImageView *)view).image)) {
        return LTAuthorRightEdge(edge, left, center, CGRectGetMinX(frame), CGRectGetMinY(frame), frame.size.height);
    }
    if (depth) for (UIView *child in view.subviews)
        edge = photoEdge(child, host, ignored, edge, left, center, depth - 1);
    return edge;
}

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
    if (_photo) {
        // Keep the labels inside the feed item but outside narrow clipping stacks.
        for (int i = 0; i < 6 && host.superview && ![host.superview isKindOfClass:UIScrollView.class] &&
             ![host.superview isKindOfClass:UIWindow.class] && ![host isKindOfClass:UICollectionViewCell.class]; ++i) {
            if (CGRectGetWidth(host.bounds) >= CGRectGetWidth(host.window.bounds) - 90 &&
                (!host.clipsToBounds || CGRectGetHeight(host.bounds) > 60)) break;
            host = host.superview;
        }
    }
    NSString *base = _handle ?: label.text;
    if (!base.length) { [self restore]; return; }
    CGRect anchor = [label convertRect:label.bounds toView:host];
    CGRect safe = [host.window convertRect:host.window.safeAreaLayoutGuide.layoutFrame toView:host];
    CGFloat left = CGRectGetMinX(anchor), center = CGRectGetMidY(anchor);
    CGFloat edge = CGRectGetMaxX(safe) - 74; // Keep clear of the right-hand actions.
    CGFloat fullEdge = edge;
    // Include native verification, streak and Photo views, even in nested stack views.
    for (UIView *part = label; part && part != host; part = part.superview) {
        UIView *parent = part.superview;
        if (parent.hidden || parent.alpha <= 0.01) { [self restore]; return; }
        for (UIView *sibling in parent.subviews) {
            if (sibling == part || sibling == _name || sibling == _time || sibling.hidden ||
                sibling.alpha <= 0.01 || CGRectIsEmpty(sibling.bounds) ||
                (sibling == _nativeTime && _time.text.length)) continue;
            if (_photo) {
                edge = photoEdge(sibling, host, _time.text.length ? _nativeTime : nil, edge, left, center, 4);
                continue;
            }
            CGRect frame = [sibling convertRect:sibling.bounds toView:host];
            edge = LTAuthorRightEdge(edge, left, center, CGRectGetMinX(frame), CGRectGetMinY(frame), frame.size.height);
        }
    }
    if (host.clipsToBounds) {
        fullEdge = MIN(fullEdge, CGRectGetMaxX(host.bounds));
        edge = MIN(edge, fullEdge);
    }
    if (fullEdge - left < 24 || CGRectGetHeight(anchor) < 1) { [self restore]; return; }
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
        if (_photo || ceil([flagged sizeWithAttributes:@{NSFontAttributeName:font}].width) + 1 <= available) text = flagged;
    }
    if (![_name.text isEqual:text]) _name.text = text;
    CGSize size = _name.intrinsicContentSize;
    CGSize stamp = _time.intrinsicContentSize;
    CGFloat timeWidth = _time.text.length ? stamp.width : 0;
    if (_photo && LTPhotoNeedsLine(available, fullEdge - left, size.width, timeWidth)) {
        CGFloat above = CGRectGetMinY(anchor) - 3 - ceil(size.height) / 2;
        if (!host.clipsToBounds || above - size.height / 2 >= CGRectGetMinY(host.bounds)) {
            center = above;
            available = fullEdge - left;
        }
    }
    if (available < 24) { [self restore]; return; }
    LTAuthorLayout fit = LTAuthorFit(available, size.width, timeWidth);
    if (_photo && timeWidth > 0 && !fit.showTime && available > ceil(timeWidth) + 50) {
        fit.nameWidth = floor(available) - ceil(timeWidth) - 1;
        fit.showTime = YES;
    }
    if (!fit.nameWidth) { [self restore]; return; }
    if (_name.superview != host) [host addSubview:_name];
    if (_time.superview != host) [host addSubview:_time];
    CGRect frame = CGRectMake(left, center - ceil(size.height) / 2, fit.nameWidth, ceil(size.height));
    if (!CGRectEqualToRect(_name.frame, frame)) _name.frame = frame;
    if (_name.hidden) _name.hidden = NO;
    if (label.alpha > 0) { _nameAlpha = label.alpha; label.alpha = 0; }
    if (_nativeTime.alpha > 0) {
        if (!_timeAlpha) _timeAlpha = _nativeTime.alpha;
        _nativeTime.alpha = 0;
    }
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

static void applyNativeTimestamp(id owner) {
    UILabel *nativeTime = LTObject(owner, @"timeStampLabel");
    if (![nativeTime isKindOfClass:UILabel.class]) return;
    NSNumber *saved = objc_getAssociatedObject(owner, &nativeAlphaKey);
    if (!showDate) {
        if (nativeTime.alpha > 0) {
            objc_setAssociatedObject(owner, &nativeAlphaKey, @(nativeTime.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            nativeTime.alpha = 0;
        }
    } else if (saved) {
        if (nativeTime.alpha == 0) nativeTime.alpha = saved.doubleValue;
        objc_setAssociatedObject(owner, &nativeAlphaKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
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
    if (!handle && !flag && !stamp) { clearRow(owner); applyNativeTimestamp(owner); return; }
    UIView *layout = LTObject(owner, @"authorView") ?: host;
    UILabel *nativeTime = LTObject(owner, @"timeStampLabel");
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
    row.photo = photoPost(post);
    NSString *username = handle ? [@"@" stringByAppendingString:handle] : nil;
    if (username && ![username isEqual:row.handle]) LTRecord(@"display.handle", 1);
    row.handle = username;
    row.flag = flag;
    NSString *suffix = stamp ? [@" · " stringByAppendingString:stamp] : @"";
    if (!handle && !flag && !suffix.length) { clearRow(owner); return; }
    row.time.text = suffix;
    [row place];
    applyNativeTimestamp(owner);
    scheduleTimeUpdate(delay);
}

static void metadata(id owner) {
    UIView *view = LTObject(owner, @"viewIfLoaded");
    if (![view isKindOfClass:UIView.class]) return;
    [authors addObject:owner];
    id post = LTObject(owner, @"model");
    displayName(owner, post);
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

// The photo tag is not needed: photo posts are identifiable from the author row.
static void suppressPhotoBadge(void) {
    Class cls = NSClassFromString(@"AWEFeedPhotoAlbumTagView");
    if (![cls isSubclassOfClass:UIView.class]) return;
    SEL hidden = @selector(setHidden:);
    Method method = LTMethod(cls, hidden, "v20@0:8B16");
    if (!method) return;
    void (*original)(id, SEL, _Bool) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, hidden, imp_implementationWithBlock(^(UIView *view, __unused _Bool flag) {
        original(view, hidden, true);
    }), method_getTypeEncoding(method));
    LTAfter(@"AWEFeedPhotoAlbumTagView", @"didMoveToWindow", ^(UIView *view) {
        if (view.window && !view.hidden) view.hidden = YES;
    });
}

void LTInstallDisplay(void) {
    suppressPhotoBadge();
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
                    ![@[@"display.likes", @"display.timestamp", @"display.region", @"display.handle"] containsObject:note.object]) return;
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
    for (NSString *event in @[@"updateGenreTagView", @"layoutTimeStampLabel", @"updateAuthorlabelLengthIfNeeded"]) {
        LTAfter(@"AWEPlayInteractionAuthorElement", event, ^(id owner) {
            LTAuthorRow *row = objc_getAssociatedObject(owner, &rowKey);
            if (row.photo) [row place];
        });
    }
    LTAfter(@"AWEPlayInteractionAuthorElement", @"containerWillDisplay", ^(id owner) { metadata(owner); });
    LTAfter(@"AWEPlayInteractionAuthorElement", @"updateAuthorLabel", ^(id owner) { metadata(owner); });
}
