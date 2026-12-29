#pragma once
#import <Foundation/Foundation.h>

NSArray<NSString *> *LTMenuGroups(void);
NSArray<NSString *> *LTMenuItems(NSString *group);
void LTSetOrder(NSString *group, NSArray *items);
NSString *LTMenuTitle(NSString *key);
NSString *LTMenuPreference(NSString *key);
BOOL LTMenuVisible(NSString *key);
NSArray *LTVisibleItems(NSString *group, NSDictionary *available);
NSString *LTQuickItem(NSDictionary *available);
void LTShowMenuEditor(void);

typedef void (^LTPostCommand)(void);
typedef NSMutableDictionary<NSString *, LTPostCommand> LTCommands;
