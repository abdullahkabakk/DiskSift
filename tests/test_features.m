#import "common.h"
#import "reclaim.h"
#import "restore.h"
#import "localization.h"
#include <assert.h>
#include <stdio.h>
#include <unistd.h>

int main(void) {
    @autoreleasepool {
        NSString *pattern = [NSTemporaryDirectory() stringByAppendingPathComponent:@"disksift-features-XXXXXX"];
        char *buffer = strdup(pattern.fileSystemRepresentation);
        assert(mkdtemp(buffer));
        NSString *dir = canonicalPath([[NSFileManager defaultManager] stringWithFileSystemRepresentation:buffer length:strlen(buffer)]);
        free(buffer);
        NSString *source = [dir stringByAppendingPathComponent:@"trash-fixture"];
        NSString *destination = [dir stringByAppendingPathComponent:@"original"];
        assert([[NSData dataWithBytes:"abc" length:3] writeToFile:source atomically:YES]);

        ReclaimEstimate estimate;
        assert(estimateReclaimable(source, &estimate));
        assert(estimate.unavailableFiles <= 1);
        NSString *link = [dir stringByAppendingPathComponent:@"link"];
        assert(symlink(source.fileSystemRepresentation, link.fileSystemRepresentation) == 0);
        assert(estimateReclaimable(link, &estimate) && estimate.privateBytes == 0);

        DSRestoreRecord *record = [[DSRestoreRecord alloc] initWithOriginalPath:destination
            trashURL:[NSURL fileURLWithPath:source]];
        assert([[NSData data] writeToFile:destination atomically:YES]);
        NSString *error = nil;
        assert(![record restore:&error] && error);
        assert([[NSFileManager defaultManager] removeItemAtPath:destination error:NULL]);
        assert([record restore:&error]);
        assert([[NSData dataWithContentsOfFile:destination] length] == 3);
        assert(![record restore:&error]);
        assert([DSLocalize(@"KORUMALI") length] > 0);
        assert([[NSFileManager defaultManager] removeItemAtPath:dir error:NULL]);
        puts("Feature tests passed.");
    }
    return 0;
}
