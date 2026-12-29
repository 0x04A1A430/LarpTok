#import "../Runtime.h"

void LTInstallKeyboard(void) {
    for (NSString *name in @[@"TTKCommentInputTextView", @"AWEIMShareAndForwardInputTextView", @"TUXTextField"]) {
        Class cls = NSClassFromString(name);
        if (![cls isSubclassOfClass:UITextView.class] && ![cls isSubclassOfClass:UITextField.class]) continue;
        SEL sel = @selector(keyboardAppearance);
        Method method = LTMethod(cls, sel, "q16@0:8");
        if (!method) continue;
        IMP prior = method_getImplementation(method);
        class_replaceMethod(cls, sel, imp_implementationWithBlock(^UIKeyboardAppearance(UIView<UITextInputTraits> *view) {
            if (NSThread.isMainThread && LTEnabled(@"appearance.keyboard") &&
                view.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark && !view.isSecureTextEntry)
                return UIKeyboardAppearanceDark;
            return ((UIKeyboardAppearance(*)(id,SEL))prior)(view, sel);
        }), method_getTypeEncoding(method));
        LTRecord([@"appearance.keyboard." stringByAppendingString:name], 0);
    }
}
