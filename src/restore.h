#pragma once
#import <Foundation/Foundation.h>

// A session-local record. No paths are persisted to disk.
@interface DSRestoreRecord : NSObject
- (instancetype)initWithOriginalPath:(NSString *)path trashURL:(NSURL *)url;
- (BOOL)restore:(NSString **)errorMessage;
@property(nonatomic, readonly, copy) NSString *originalPath;
@end
