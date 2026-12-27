#pragma once
#import "common.h"

extern NSString *homePath;
void initPolicy(void);
// 0 = personal data, 1 = cleanup candidate, 2 = protected.
int classify(NSString *path, Usage usage, NSString **reason);
// Shared by classification and the descriptor-based trash preflight.
BOOL protectedComponent(const char *name);
