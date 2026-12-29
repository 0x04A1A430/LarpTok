#pragma once
#import <Foundation/Foundation.h>

NSArray<NSString *> *LTMenuGroups(BOOL panel);
NSArray<NSString *> *LTMenuItems(BOOL panel, NSString *group);
void LTSetOrder(BOOL panel, NSString *group, NSArray *items);
NSString *LTMenuTitle(NSString *key);
NSString *LTMenuPreference(BOOL panel, NSString *key);
BOOL LTMenuVisible(BOOL panel, NSString *key);
NSArray *LTVisibleItems(BOOL panel, NSString *group, NSDictionary *available);
BOOL LTMenuSubmenu(BOOL panel, NSString *group);
NSString *LTQuickPreference(void);
NSString *LTQuickItem(NSDictionary *available);
void LTShowMenuEditor(BOOL panel);

typedef void (^LTPostCommand)(void);
typedef NSMutableDictionary<NSString *, LTPostCommand> LTCommands;
