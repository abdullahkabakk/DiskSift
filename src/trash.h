#pragma once
#import "policy.h"

// Call only after confirming the displayed path. On success, resultingURL receives
// the Trash location when supplied. It may be nil if the OS supplies no location.
BOOL trashEntry(NSString *path, const Entry *entry, NSURL **resultingURL, NSString **errorMessage);
