#import "Toast.h"
#import <objc/runtime.h>

static char toastStackKey;
static char toastBottomKey;
static char toastWidthKey;

@interface LTToastAction ()
@property(nonatomic, copy, readwrite) NSString *title;
@property(nonatomic, copy, readwrite) dispatch_block_t handler;
@property(nonatomic, readwrite) BOOL emphasized;
@end

@implementation LTToastAction
+ (instancetype)actionWithTitle:(NSString *)title handler:(dispatch_block_t)handler {
    return [self actionWithTitle:title emphasized:NO handler:handler];
}
+ (instancetype)actionWithTitle:(NSString *)title emphasized:(BOOL)emphasized handler:(dispatch_block_t)handler {
    LTToastAction *action = [LTToastAction new];
    action.title = title;
    action.emphasized = emphasized;
    action.handler = handler;
    return action;
}
@end

@implementation LTDownloadToast {
    UIVisualEffectView *_blur;
    UIStackView *_content;
    UIStackView *_header;
    UIActivityIndicatorView *_spinner;
    UILabel *_titleLabel;
    UILabel *_messageLabel;
    UIProgressView *_progressBar;
    UIStackView *_actions;
    UIView *_spacer;
    BOOL _dismissed;
    BOOL _plain;
}

static UIView *visibleTabBar(UIView *view, UIWindow *window, NSUInteger depth) {
    if (![view isKindOfClass:UIView.class] || view.hidden || view.alpha < 0.01 || depth > 12) return nil;
    if ([view isKindOfClass:UITabBar.class] && view.window == window && !CGRectIsEmpty(view.bounds)) return view;
    for (UIView *child in view.subviews) {
        UIView *found = visibleTabBar(child, window, depth + 1);
        if (found) return found;
    }
    return nil;
}

static CGFloat bottomOffset(UIWindow *window) {
    CGFloat safe = window.safeAreaInsets.bottom;
    UIView *root = window.rootViewController.viewIfLoaded;
    UIView *tabBar = root ? visibleTabBar(root, window, 0) : nil;
    if (tabBar) {
        CGRect frame = [tabBar convertRect:tabBar.bounds toView:window];
        CGFloat top = CGRectGetMinY(frame);
        if (top > CGRectGetMidY(window.bounds) && top < CGRectGetHeight(window.bounds)) {
            return -((CGRectGetHeight(window.bounds) - top) - safe + 10);
        }
    }
    return -MAX(12, safe + 8);
}

static void refreshBottom(UIWindow *window) {
    NSLayoutConstraint *bottom = objc_getAssociatedObject(window, &toastBottomKey);
    if (bottom) bottom.constant = bottomOffset(window);
}

static UIStackView *stackForWindow(UIWindow *window) {
    UIStackView *stack = objc_getAssociatedObject(window, &toastStackKey);
    if (stack && stack.superview == window) return stack;
    if (stack) {
        [stack removeFromSuperview];
        objc_setAssociatedObject(window, &toastStackKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentFill;
    stack.spacing = 8;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [window addSubview:stack];
    NSLayoutConstraint *bottom = [stack.bottomAnchor constraintEqualToAnchor:window.safeAreaLayoutGuide.bottomAnchor
                                                                    constant:-12];
    NSLayoutConstraint *width = [stack.widthAnchor constraintEqualToAnchor:window.widthAnchor constant:-32];
    width.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:window.centerXAnchor],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:window.leadingAnchor constant:16],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:window.trailingAnchor constant:-16],
        width,
        [stack.widthAnchor constraintLessThanOrEqualToConstant:440],
        bottom,
    ]];
    objc_setAssociatedObject(window, &toastStackKey, stack, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(window, &toastBottomKey, bottom, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(window, &toastWidthKey, width, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    refreshBottom(window);
    return stack;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.translatesAutoresizingMaskIntoConstraints = NO;
    _blur = [[UIVisualEffectView alloc] initWithEffect:
        [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark]];
    _blur.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_blur];

    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _spinner.color = UIColor.whiteColor;
    _spinner.hidesWhenStopped = YES;

    _titleLabel = [UILabel new];
    _titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _titleLabel.textColor = UIColor.whiteColor;
    _titleLabel.numberOfLines = 2;
    _titleLabel.lineBreakMode = NSLineBreakByWordWrapping;

    _header = [UIStackView new];
    _header.axis = UILayoutConstraintAxisHorizontal;
    _header.alignment = UIStackViewAlignmentCenter;
    _header.spacing = 8;
    [_header addArrangedSubview:_spinner];
    [_header addArrangedSubview:_titleLabel];

    _messageLabel = [UILabel new];
    _messageLabel.font = [UIFont systemFontOfSize:13];
    _messageLabel.textColor = [UIColor colorWithWhite:1 alpha:0.86];
    _messageLabel.numberOfLines = 0;
    _messageLabel.lineBreakMode = NSLineBreakByWordWrapping;

    _progressBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    _progressBar.progressTintColor = UIColor.whiteColor;
    _progressBar.trackTintColor = [UIColor colorWithWhite:1 alpha:0.25];
    _progressBar.hidden = YES;
    _progressBar.translatesAutoresizingMaskIntoConstraints = NO;
    [_progressBar.heightAnchor constraintEqualToConstant:4].active = YES;

    _spacer = [UIView new];
    [_spacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [_spacer setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    _actions = [UIStackView new];
    _actions.axis = UILayoutConstraintAxisHorizontal;
    _actions.alignment = UIStackViewAlignmentCenter;
    _actions.spacing = 8;
    [_actions addArrangedSubview:_spacer];

    _content = [UIStackView new];
    _content.axis = UILayoutConstraintAxisVertical;
    _content.alignment = UIStackViewAlignmentFill;
    _content.spacing = 10;
    _content.translatesAutoresizingMaskIntoConstraints = NO;
    [_content addArrangedSubview:_header];
    [_content addArrangedSubview:_messageLabel];
    [_content addArrangedSubview:_progressBar];
    [_content addArrangedSubview:_actions];
    [self addSubview:_content];
    return self;
}

// Card style: blurred rounded panel with shadow. Plain style: no background,
// no blur and no shadow at all, only the text/progress over the content.
- (void)applyCardStyle:(BOOL)card {
    _plain = !card;
    if (card) {
        self.layer.cornerRadius = 18;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.masksToBounds = YES;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.25;
        self.layer.shadowRadius = 18;
        self.layer.shadowOffset = CGSizeMake(0, 8);
        _blur.hidden = NO;
    } else {
        self.layer.cornerRadius = 0;
        self.layer.masksToBounds = NO;
        self.layer.shadowOpacity = 0;
        _blur.hidden = YES;
    }
    UIView *host = card ? _blur.contentView : self;
    [_content removeFromSuperview];
    [host addSubview:_content];
    [NSLayoutConstraint activateConstraints:@[
        [_content.leadingAnchor constraintEqualToAnchor:host.leadingAnchor constant:14],
        [_content.trailingAnchor constraintEqualToAnchor:host.trailingAnchor constant:-14],
        [_content.topAnchor constraintEqualToAnchor:host.topAnchor constant:12],
        [_content.bottomAnchor constraintEqualToAnchor:host.bottomAnchor constant:-12],
    ]];
}

- (UIButton *)buttonForAction:(LTToastAction *)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *config = action.emphasized ?
        UIButtonConfiguration.filledButtonConfiguration : UIButtonConfiguration.plainButtonConfiguration;
    config.title = action.title;
    config.baseForegroundColor = action.emphasized ? UIColor.blackColor : UIColor.whiteColor;
    config.contentInsets = NSDirectionalEdgeInsetsMake(7, 12, 7, 12);
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    button.configuration = config;
    __weak typeof(self) weakSelf = self;
    dispatch_block_t run = action.handler;
    [button addAction:[UIAction actionWithTitle:action.title image:nil identifier:nil
        handler:^(__unused UIAction *sender) {
            LTDownloadToast *strong = weakSelf;
            [strong dismiss];
            if (run) run();
        }] forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)setTitle:(NSString *)title message:(NSString *)message progress:(BOOL)progress
         actions:(NSArray<LTToastAction *> *)actions {
    _titleLabel.text = title;
    _messageLabel.text = message.length ? message : nil;
    _messageLabel.hidden = message.length == 0;
    if (progress) [_spinner startAnimating];
    else [_spinner stopAnimating];
    for (UIView *view in _actions.arrangedSubviews.copy) {
        if (view == _spacer) continue;
        [_actions removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    for (LTToastAction *action in actions) [_actions addArrangedSubview:[self buttonForAction:action]];
    _actions.hidden = actions.count == 0;
}

+ (instancetype)showInWindow:(UIWindow *)window title:(NSString *)title message:(NSString *)message
                    progress:(BOOL)progress actions:(NSArray<LTToastAction *> *)actions {
    return [self showInWindow:window title:title message:message progress:progress
                      actions:actions card:YES];
}

+ (instancetype)showPlainInWindow:(UIWindow *)window title:(NSString *)title message:(NSString *)message
                         progress:(BOOL)progress actions:(NSArray<LTToastAction *> *)actions {
    return [self showInWindow:window title:title message:message progress:progress
                      actions:actions card:NO];
}

+ (instancetype)showInWindow:(UIWindow *)window title:(NSString *)title message:(NSString *)message
                    progress:(BOOL)progress actions:(NSArray<LTToastAction *> *)actions card:(BOOL)card {
    if (!window) return nil;
    UIStackView *stack = stackForWindow(window);
    refreshBottom(window);
    LTDownloadToast *toast = [[LTDownloadToast alloc] initWithFrame:CGRectZero];
    [toast applyCardStyle:card];
    [toast setTitle:title message:message progress:progress actions:actions];
    [stack addArrangedSubview:toast];
    toast.alpha = 0;
    [window layoutIfNeeded];
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseOut
                     animations:^{ toast.alpha = 1; } completion:nil];
    return toast;
}

- (void)updateMessage:(NSString *)message {
    if (_dismissed) return;
    _messageLabel.text = message.length ? message : nil;
    _messageLabel.hidden = message.length == 0;
}

- (void)updateProgress:(double)value {
    if (_dismissed) return;
    if (!isfinite(value)) return;
    double clamped = fmax(0.0, fmin(1.0, value));
    _progressBar.hidden = NO;
    [_progressBar setProgress:(float)clamped animated:NO];
}

- (void)dismiss {
    if (_dismissed) return;
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf dismiss]; });
        return;
    }
    _dismissed = YES;
    UIStackView *stack = (UIStackView *)self.superview;
    UIWindow *window = stack.window;
    [stack removeArrangedSubview:self];
    [self removeFromSuperview];
    if (stack.arrangedSubviews.count == 0) {
        [stack removeFromSuperview];
        if (window) objc_setAssociatedObject(window, &toastStackKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
@end
