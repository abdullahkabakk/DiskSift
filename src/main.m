#import "common.h"
#include <errno.h>
#include <stdio.h>
#include <string.h>

static void report(NSString *path, Listing *listing) {
    printf("\n%s\n", displayString(path).UTF8String);
    printf("Ölçülen alan %s | %llu öğe", formatBytes(listing->totalBytes).UTF8String,
           (unsigned long long)listing->totalItems);
    if (listing->skipped) printf(" | Eksik okuma %llu", (unsigned long long)listing->skipped);
    if (listing->totalItems > listing->count) printf(" | En büyük %zu", listing->count);
    puts("");
    for (size_t i = 0; i < listing->count; i++) {
        Entry *entry = &listing->items[i];
        printf("%3zu  %10s  %s%s\n", i + 1, formatBytes(entry->usage.bytes).UTF8String,
               displayString(nameString(entry->name)).UTF8String,
               entry->usage.flags & INCOMPLETE ? " [eksik]" : "");
    }
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc > 1 && (!strcmp(argv[1], "--help") || !strcmp(argv[1], "-h"))) {
            puts("DiskSift\n  disksift [klasör]\n  disksift scan [klasör]");
            return 0;
        }
        int arg = argc > 1 && !strcmp(argv[1], "scan") ? 2 : 1;
        if (argc > arg + 1 || (argc > arg && argv[arg][0] == '-')) {
            fprintf(stderr, "Geçersiz seçenek. disksift --help\n"); return 2;
        }
        NSString *input = argc > arg ? nameString(argv[arg]) : NSHomeDirectory();
        if ([input isEqualToString:@"~"]) input = NSHomeDirectory();
        else if ([input hasPrefix:@"~/"])
            input = [NSHomeDirectory() stringByAppendingPathComponent:[input substringFromIndex:2]];
        NSString *path = canonicalPath(input);
        if (!path) { fprintf(stderr, "Klasör bulunamadı.\n"); return 1; }
        Listing listing = {0};
        int error = scanDirectory(path, &listing);
        if (error) {
            fprintf(stderr, "Tarama başarısız: %s\n", strerror(error));
            freeListing(&listing); return 1;
        }
        report(path, &listing);
        freeListing(&listing);
    }
    return 0;
}
