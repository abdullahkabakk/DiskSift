#pragma once
#include <stdint.h>
#import <Foundation/Foundation.h>

typedef struct {
    uint64_t privateBytes;
    uint64_t unavailableFiles;
    uint64_t hardLinkedFiles;
    uint64_t skippedDirectories;
} ReclaimEstimate;

// On-demand estimate of private file data. Does not follow symlinks.
// Shared blocks, hard links, snapshots and filesystem support can affect results.
BOOL estimateReclaimable(NSString *path, ReclaimEstimate *estimate);
