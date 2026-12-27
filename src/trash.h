#pragma once
#import "policy.h"

// Call only after the user has confirmed the displayed path.
BOOL trashEntry(NSString *path, const Entry *entry, NSString **errorMessage);
