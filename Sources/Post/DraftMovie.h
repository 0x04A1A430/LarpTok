#pragma once
#import <UIKit/UIKit.h>

void LTSaveDraftMovie(UIViewController *presenter, NSDictionary *snapshot, NSURL *source,
                      NSString *name, BOOL (^valid)(void));
