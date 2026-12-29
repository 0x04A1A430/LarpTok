#import "../Runtime.h"
#import "Account.h"

extern void LTPresentMenu(UIWindow *window);

@protocol LTCellPlugin <NSObject>
- (instancetype)initWithPluginContext:(id)context;
@end

@protocol LTSettingItem <NSObject>
- (instancetype)initWithIdentifier:(NSString *)identifier;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, strong) UIImage *iconImage;
@property(nonatomic) BOOL ignoreTitleTranslate, isEnable;
@property(nonatomic) NSInteger cellType;
@end

static Class settingsPlugin(Class base, Class item) {
    if (!LTMethod(base, @selector(initWithPluginContext:), "@24@0:8@16") ||
        !LTMethod(base, NSSelectorFromString(@"createSettingItemModel"), "@16@0:8") ||
        !LTMethod(base, NSSelectorFromString(@"didSelectItemAtIndex:"), "v24@0:8q16") ||
        !LTMethod(item, @selector(initWithIdentifier:), "@24@0:8@16") ||
        !LTMethod(item, @selector(setTitle:), "v24@0:8@16") ||
        !LTMethod(item, @selector(cellType), "q16@0:8") ||
        !LTMethod(item, @selector(setCellType:), "v24@0:8q16") ||
        !LTMethod(item, @selector(setIconImage:), "v24@0:8@16") ||
        !LTMethod(item, @selector(setIgnoreTitleTranslate:), "v20@0:8B16") ||
        !LTMethod(item, @selector(setIsEnable:), "v20@0:8B16")) return Nil;
    Class cls = objc_allocateClassPair(base, "LTAccountSettingsPlugin", 0);
    if (!cls) return Nil;
    class_addMethod(cls, NSSelectorFromString(@"createSettingItemModel"), imp_implementationWithBlock(^id(id plugin) {
        id<LTSettingItem> row = [(id<LTSettingItem>)[item alloc] initWithIdentifier:LTSettingsID];
        NSNumber *style = objc_getAssociatedObject(plugin, &LTSettingsID);
        if (style) row.cellType = style.integerValue;
        row.ignoreTitleTranslate = YES;
        row.title = LTTitle(@"Настройки LarpTok", @"LarpTok settings");
        row.iconImage = [[UIImage systemImageNamed:@"gearshape"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        row.isEnable = YES;
        return row;
    }), "@16@0:8");
    class_addMethod(cls, NSSelectorFromString(@"shouldShowCell"), imp_implementationWithBlock(^_Bool(id plugin) {
        return YES;
    }), "B16@0:8");
    class_addMethod(cls, NSSelectorFromString(@"frameworkIdentifier"), imp_implementationWithBlock(^id(id plugin) {
        return LTSettingsID;
    }), "@16@0:8");
    class_addMethod(cls, NSSelectorFromString(@"didSelectItemAtIndex:"), imp_implementationWithBlock(^(id plugin, NSInteger index) {
        UIViewController *page = LTObject(LTObject(plugin, @"context"), @"containerVC");
        UIWindow *window = [page isKindOfClass:UIViewController.class] ? page.viewIfLoaded.window : nil;
        if (!window) window = LTTopController(nil).viewIfLoaded.window;
        if (window.isKeyWindow) {
            LTRecord(@"menu.accountTap", 1);
            LTPresentMenu(window);
        }
    }), "v24@0:8q16");
    objc_registerClassPair(cls);
    return cls;
}

void LTInstallAccountRow(void) {
    Class manager = NSClassFromString(@"AWEPluginManager");
    Class account = NSClassFromString(@"TTKSettingsAccountCellPlugin");
    SEL append = NSSelectorFromString(@"p_appendPluginInstance:forIdentifier:");
    Method method = LTMethod(manager, append, "v32@0:8@16@24");
    Class base = NSClassFromString(@"TTKSettingsBaseCellPlugin");
    Class cls = method && base && class_getSuperclass(account) == base ?
        settingsPlugin(base, NSClassFromString(@"AWESettingItemModel")) : Nil;
    LTRecord(@"menu.account", cls ? 0 : -1);
    if (!cls) return;
    void (*original)(id, SEL, id, id) = (void *)method_getImplementation(method);
    class_replaceMethod(manager, append, imp_implementationWithBlock(^(id owner, id plugin, id identifier) {
        if (LTNeedsSettingsRow(owner, plugin, identifier, account)) {
            id context = LTObject(plugin, @"context");
            Protocol *required = LTObject(owner, @"pluginProtocol");
            id entry = context && required && [cls conformsToProtocol:required] ?
                [(id<LTCellPlugin>)[cls alloc] initWithPluginContext:context] : nil;
            // Keep TikTok's identifier and plugin arrays in sync through its own insertion path.
            if (entry) {
                id<LTSettingItem> model = LTObject(plugin, @"itemModel");
                if ([model isKindOfClass:NSClassFromString(@"AWESettingItemModel")])
                    objc_setAssociatedObject(entry, &LTSettingsID, @(model.cellType), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                original(owner, append, entry, LTSettingsID);
            }
            BOOL added = [LTObject(owner, @"pluginIdentifiers") containsObject:LTSettingsID];
            LTRecord(@"menu.account", added ? 1 : -1);
        }
        original(owner, append, plugin, identifier);
    }), method_getTypeEncoding(method));
}
