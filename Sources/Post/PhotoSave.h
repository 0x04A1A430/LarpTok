#pragma once
#import <Foundation/Foundation.h>

void LTSaveToPhotos(NSArray<NSURL *> *files, BOOL video, BOOL keepNames,
                    void (^completion)(NSString *failure));
