#import "../Runtime.h"

static void ask(id source, id sender, NSString *key, NSString *ru, NSString *en, void (^perform)(void)) {
    if (!LTEnabled(key) || LTFlag(source, @"isOn")) {
        perform();
        return;
    }
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ ask(source, sender, key, ru, en, perform); });
        return;
    }
    UIView *view = [source isKindOfClass:UIView.class] ? source : LTObject(source, @"viewIfLoaded");
    if (!view && [sender isKindOfClass:UIView.class]) view = sender;
    UIWindow *window = view.window;
    if (!view) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (scene.activationState != UISceneActivationStateForegroundActive ||
                ![scene isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *candidate in ((UIWindowScene *)scene).windows) {
                if (candidate.isKeyWindow) window = candidate;
            }
        }
    }
    UIViewController *controller = window.rootViewController;
    while (controller.presentedViewController) controller = controller.presentedViewController;
    if (!controller || [controller isKindOfClass:UIAlertController.class] || controller.isBeingDismissed) {
        perform();
        return;
    }
    BOOL english = [[NSUserDefaults.standardUserDefaults stringForKey:@"larptok.selected_language"] isEqual:@"en"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"LarpTok"
        message:english ? en : ru preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:english ? @"Cancel" : @"Отмена"
        style:UIAlertActionStyleCancel handler:nil]];
    id model = LTObject(source, @"model");
    [alert addAction:[UIAlertAction actionWithTitle:english ? @"Confirm" : @"Подтвердить"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            // A recycled cell might now represent another post.
            if ((!view || view.window == window) && window.isKeyWindow &&
                LTObject(source, @"model") == model) perform();
        }]];
    [controller presentViewController:alert animated:YES completion:nil];
}

static void install(NSString *name, NSString *action, NSString *key, NSString *ru, NSString *en) {
    Class cls = NSClassFromString(name);
    SEL sel = NSSelectorFromString(action);
    BOOL takesSender = [action hasSuffix:@":"];
    Method method = LTMethod(cls, sel, takesSender ? "v24@0:8@16" : "v16@0:8");
    LTRecord(key, method ? 0 : -1);
    if (!method) return;
    IMP prior = method_getImplementation(method);
    IMP hook;
    if (takesSender) {
        hook = imp_implementationWithBlock(^(id source, id sender) {
            LTRecord(key, 1);
            ask(source, sender, key, ru, en, ^{ ((void(*)(id,SEL,id))prior)(source, sel, sender); });
        });
    } else {
        hook = imp_implementationWithBlock(^(id source) {
            LTRecord(key, 1);
            ask(source, nil, key, ru, en, ^{ ((void(*)(id,SEL))prior)(source, sel); });
        });
    }
    class_replaceMethod(cls, sel, hook, method_getTypeEncoding(method));
}

void LTInstallConfirmations(void) {
    install(@"TTKStoryLikeButton", @"buttonClicked:", @"story.confirm",
            @"Поставить лайк истории?", @"Like this story?");
    install(@"TTKPlayInteractionLikeElement", @"triggerButtonClick", @"confirm.like",
            @"Поставить лайк?", @"Like this post?");
    install(@"TTKPlayInteractionFavoriteElement", @"triggerButtonClick", @"confirm.favorite",
            @"Добавить в избранное?", @"Add to favorites?");
    install(@"AWEPlayInteractionUserAvatarElement", @"onFollowViewClicked:", @"confirm.follow",
            @"Подписаться на автора?", @"Follow this creator?");
    install(@"AWECommentPanelBaseCell", @"onLikeAction:", @"confirm.commentLike",
            @"Оценить комментарий?", @"Like this comment?");
    install(@"AWECommentPanelBaseCell", @"onDislikeAction:", @"confirm.commentDislike",
            @"Поставить дизлайк комментарию?", @"Dislike this comment?");
    install(@"TTKRepostButtonView", @"repostButtonTapped:", @"confirm.repost",
            @"Сделать репост?", @"Repost this video?");
    install(@"AWEIMQuickSharePanelPresenter", @"p_sendMessageWithShareModel:", @"confirm.quick",
            @"Поделиться с контактом?", @"Quick share with this contact?");
    install(@"AWEIMShareInputViewController", @"p_handleShareButtonClick", @"confirm.send",
            @"Отправить выбранным получателям?", @"Send to selected recipients?");
    for (NSString *action in @[@"p_voiceCallBtnClicked:", @"p_videoCallBtnClicked:"]) {
        install(@"AWEIMChatRoomSingleChatTitleComponent", action, @"confirm.call",
                @"Начать звонок?", @"Start a call?");
    }
}
