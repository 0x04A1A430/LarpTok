#import "../Sources/Runtime.h"

static __weak UIView<UITextInputTraits> *editing;

static void reloadKeyboard(void) {
    UIView<UITextInputTraits> *field = editing;
    if (field.isFirstResponder && field.window.isKeyWindow && !field.isSecureTextEntry) [field reloadInputViews];
}

void LTInstallKeyboard(void) {
    NSMutableArray<Class> *supported = [NSMutableArray array];
    for (NSString *name in @[@"TTKCommentInputTextView", @"AWEIMShareAndForwardInputTextView", @"TUXTextField",
                             @"TTKCIShareInputTextView", @"TTKProfileTextView", @"TTKRepostTextView",
                             @"AWEIMChangeChatNameTextField", @"TTKInboxBulletinBoardTextView",
                             @"TTKInboxCreateBulletinBoardTextField", @"TTKCreatorBaseTextView",
                             @"_TtC17TikTokCommentImpl16CoreAreaTextView",
                             @"_TtC17TikTokIMImplSwiftP33_0440A4F47D4EC7CA59C3FD900FF502E217ChatInputTextView",
                             @"_TtC16TikTokSearchImpl25SearchVisualInputTextView",
                             @"_TtC21TikTokSocialImplSwift17StoryNoteTextView",
                             @"_TtC21TikTokSocialImplSwift22ThoughtMentionTextView"]) {
        Class cls = NSClassFromString(name);
        if (![cls isSubclassOfClass:UITextView.class] && ![cls isSubclassOfClass:UITextField.class]) continue;
        SEL sel = @selector(keyboardAppearance);
        Method method = LTMethod(cls, sel, "q16@0:8");
        if (!method) continue;
        [supported addObject:cls];
        IMP prior = method_getImplementation(method);
        class_replaceMethod(cls, sel, imp_implementationWithBlock(^UIKeyboardAppearance(UIView<UITextInputTraits> *view) {
            if (NSThread.isMainThread && !view.isSecureTextEntry) {
                if (view.isFirstResponder) editing = view;
                if (LTEnabled(@"appearance.keyboard") && view.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark)
                    return UIKeyboardAppearanceDark;
            }
            return ((UIKeyboardAppearance(*)(id,SEL))prior)(view, sel);
        }), method_getTypeEncoding(method));
        SEL change = @selector(traitCollectionDidChange:);
        Method trait = LTMethod(cls, change, "v24@0:8@16");
        if (trait) {
            void (*original)(id, SEL, id) = (void *)method_getImplementation(trait);
            class_replaceMethod(cls, change, imp_implementationWithBlock(^(UIView *view, UITraitCollection *before) {
                original(view, change, before);
                if (view == editing && before && before.userInterfaceStyle != view.traitCollection.userInterfaceStyle &&
                    LTEnabled(@"appearance.keyboard")) reloadKeyboard();
            }), method_getTypeEncoding(trait));
        }
        LTRecord([@"appearance.keyboard." stringByAppendingString:name], 0);
    }
    if (!supported.count) return;
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    // UIKit may query keyboardAppearance before the field becomes first responder.
    for (NSString *event in @[UITextViewTextDidBeginEditingNotification, UITextFieldTextDidBeginEditingNotification]) {
        [center addObserverForName:event object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            UIView<UITextInputTraits> *field = note.object;
            for (Class cls in supported) {
                if (![field isKindOfClass:cls]) continue;
                editing = field.isSecureTextEntry ? nil : field;
                break;
            }
        }];
    }
    for (NSString *event in @[UITextViewTextDidEndEditingNotification, UITextFieldTextDidEndEditingNotification]) {
        [center addObserverForName:event object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if (editing == note.object) editing = nil;
        }];
    }
    [center addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"appearance.keyboard"]) reloadKeyboard();
        }];
}
