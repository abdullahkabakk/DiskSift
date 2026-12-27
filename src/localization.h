#import <Foundation/Foundation.h>

// English by default. Set DISKSIFT_LANG=tr to retain the original Turkish text.
FOUNDATION_EXPORT NSString *DSLocalize(NSString *text);
// Returned pointer remains valid through the current autorelease pool.
FOUNDATION_EXPORT const char *DSLocalizeUTF8(const char *text);
