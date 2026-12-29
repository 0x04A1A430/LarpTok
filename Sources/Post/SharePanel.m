#import "../Runtime.h"
#import "PostContext.h"

extern void LTShowPost(UIViewController *, id, BOOL, BOOL);

static char panelButton;

static void attach(UIViewController *panel) {
    UIButton *button = objc_getAssociatedObject(panel, &panelButton);
    if (!LTEnabled(@"media.panel")) { button.hidden = YES; return; }
    if (!LTPanelPost(panel, NSClassFromString(@"AWEAwemeModel"))) {
        LTRecord(@"panel.noPost", 1);
        button.hidden = YES;
        return;
    }
    if (!button) {
        __weak UIViewController *weakPanel = panel;
        UIAction *open = [UIAction actionWithHandler:^(UIAction *action) {
            UIViewController *current = weakPanel;
            id post = LTPanelPost(current, NSClassFromString(@"AWEAwemeModel"));
            if (!post || !current.viewIfLoaded.window || current.presentedViewController) return;
            LTRecord(@"panel.open", 1);
            LTShowPost(current, post, NO, YES);
        }];
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:open];
        button.accessibilityLabel = LTTitle(@"Действия LarpTok", @"LarpTok actions");
        button.backgroundColor = UIColor.secondarySystemBackgroundColor;
        button.tintColor = UIColor.labelColor;
        button.layer.cornerRadius = 22;
        [button setImage:[UIImage systemImageNamed:@"arrow.down.to.line"] forState:UIControlStateNormal];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [panel.view addSubview:button];
        UILayoutGuide *safe = panel.view.safeAreaLayoutGuide;
        [NSLayoutConstraint activateConstraints:@[
            [button.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
            [button.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
            [button.widthAnchor constraintEqualToConstant:44],
            [button.heightAnchor constraintEqualToConstant:44]
        ]];
        objc_setAssociatedObject(panel, &panelButton, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        LTRecord(@"panel.attached", 1);
    }
    button.hidden = NO;
}

void LTInstallSharePanel(void) {
    SEL sel = @selector(viewDidAppear:);
    for (NSString *name in @[@"TTKNSharePanelViewController", @"TTKNSharePanelV2ViewController"]) {
        Class cls = NSClassFromString(name);
        Method method = LTMethod(cls, sel, "v20@0:8B16");
        LTRecord(name, method ? 0 : -1);
        if (!method) continue;
        IMP prior = method_getImplementation(method);
        class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIViewController *owner, BOOL animated) {
            ((void(*)(id, SEL, BOOL))prior)(owner, sel, animated);
            attach(owner);
        }), method_getTypeEncoding(method));
    }
}
