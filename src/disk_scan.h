#pragma once
#import <Foundation/Foundation.h>
#include <sys/stat.h>
#include <stdint.h>

#define MAX_ITEMS 200
#define MAX_DEPTH 96
enum { INCOMPLETE = 1, SENSITIVE = 2 };
typedef struct {
    uint64_t bytes, logical, files, skipped;
    unsigned flags;
} Usage;
typedef struct {
    char *name;
    struct stat st;
    Usage usage;
} Entry;
typedef struct {
    Entry items[MAX_ITEMS];
    size_t count;
    uint64_t totalItems, totalBytes, skipped;
} Listing;

int sensitiveName(const char *name);
Usage measureAt(int parent, const char *name, const struct stat *st,
                dev_t device, int depth, int skipSystemVolumes);
int scanDirectory(NSString *path, Listing *listing);
void freeListing(Listing *listing);
