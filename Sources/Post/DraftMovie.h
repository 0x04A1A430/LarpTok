#pragma once
#import <UIKit/UIKit.h>

void LTSaveDraftMovie(UIViewController *presenter, NSDictionary *snapshot, BOOL join,
                      NSString *name, BOOL (^valid)(void));
