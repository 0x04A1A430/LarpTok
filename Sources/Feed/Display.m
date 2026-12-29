#import "../Runtime.h"

static char likesKey, metadataKey;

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
    label.text = value;
    [label sizeToFit];
    return label;
}

static void metadata(id owner) {
    UIView *view = LTObject(owner, @"viewIfLoaded");
    if (![view isKindOfClass:UIView.class]) return;
    id post = LTObject(owner, @"model");
    NSMutableArray *parts = [NSMutableArray array];
    if (LTEnabled(@"display.timestamp")) {
        NSNumber *created = LTObject(post, @"createTime");
        double epoch = [created isKindOfClass:NSNumber.class] ? created.doubleValue : 0;
        if (epoch >= 1e12) epoch /= 1000;
        if (epoch >= 1e9 && epoch < 4102444800.0) {
            [parts addObject:[NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:epoch]
                dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle]];
        }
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
        label.frame = CGRectMake(0, -21, CGRectGetWidth(label.bounds) + 10, 19);
        LTRecord(@"display.metadata", 1);
    }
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
    LTAfter(@"TTKAwemeListCollectionViewCell", @"layoutSubviews", ^(id owner) {
        UIView *cell = owner;
        NSNumber *likes = LTEnabled(@"display.likes") ?
            LTObject(LTObject(LTObject(owner, @"model"), @"statistics"), @"diggCount") : nil;
        NSString *text = [likes isKindOfClass:NSNumber.class] ? [@"♥ " stringByAppendingString:likes.stringValue] : nil;
        UILabel *label = overlay(cell, &likesKey, text);
        if (label) label.frame = CGRectMake(5, 5, CGRectGetWidth(label.bounds) + 10, 20);
    });
    LTAfter(@"AWEPlayInteractionAuthorElement", @"containerWillDisplay", ^(id owner) { metadata(owner); });
    LTAfter(@"AWEPlayInteractionAuthorElement", @"updateAuthorLabel", ^(id owner) {
        UILabel *label = LTObject(LTObject(owner, @"authorButton"), @"authorLabel");
        if (![label isKindOfClass:UILabel.class]) return;
        NSString *handle = LTEnabled(@"display.handle") ?
            LTObject(LTObject(LTObject(owner, @"model"), @"author"), @"mentionUniqueID") : nil;
        if (![handle isKindOfClass:NSString.class] || !handle.length) {
            return;
        }
        NSString *next = [handle hasPrefix:@"@"] ? handle : [@"@" stringByAppendingString:handle];
        if (![label.text isEqual:next]) label.text = next;
    });
}
