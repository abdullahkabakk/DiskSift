#pragma once
#import "disk_scan.h"
NSString *nameString(const char *name);
NSString *displayString(NSString *value);
NSString *formatBytes(uint64_t bytes);
NSString *canonicalPath(NSString *path);
NSString *entryPath(NSString *directory, const Entry *entry);
char *readLine(void);
