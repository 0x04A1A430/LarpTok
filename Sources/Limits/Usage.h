#pragma once
#import "../Runtime.h"
#import "Budget.h"

LTBudget LTLimitValues(BOOL extra);
void LTResetToday(void);
void LTFlushUsage(void);
void LTShowBudget(UIViewController *presenter);
