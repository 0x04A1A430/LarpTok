#pragma once
#import <UIKit/UIKit.h>

@interface LTToastAction : NSObject
@property(nonatomic, copy, readonly) NSString *title;
@property(nonatomic, copy, readonly) dispatch_block_t handler;
@property(nonatomic, readonly) BOOL emphasized;
+ (instancetype)actionWithTitle:(NSString *)title handler:(dispatch_block_t)handler;
+ (instancetype)actionWithTitle:(NSString *)title emphasized:(BOOL)emphasized handler:(dispatch_block_t)handler;
@end

// A non-modal notice anchored above the bottom safe area. Each toast removes
// itself before running the selected action, so the handler owns its cleanup.
@interface LTDownloadToast : UIView
+ (instancetype)showInWindow:(UIWindow *)window
                       title:(NSString *)title
                     message:(NSString *)message
                    progress:(BOOL)progress
                     actions:(NSArray<LTToastAction *> *)actions;
- (void)updateTitle:(NSString *)title
            message:(NSString *)message
           progress:(BOOL)progress
            actions:(NSArray<LTToastAction *> *)actions;
- (void)updateMessage:(NSString *)message;
- (void)updateProgress:(double)value;
- (void)dismiss;
@end
