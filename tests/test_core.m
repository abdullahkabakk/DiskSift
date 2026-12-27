#import "policy.h"
#import "trash.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void makeDir(NSString *path) {
    assert([[NSFileManager defaultManager] createDirectoryAtPath:path
        withIntermediateDirectories:YES attributes:nil error:NULL]);
}
static void makeFile(NSString *path, NSUInteger size) {
    assert([[NSMutableData dataWithLength:size] writeToFile:path atomically:YES]);
}

int main(void) {
    @autoreleasepool {
        NSString *pattern = [NSTemporaryDirectory() stringByAppendingPathComponent:@"disksift-test-XXXXXX"];
        char *buffer = strdup(pattern.fileSystemRepresentation);
        assert(mkdtemp(buffer));
        homePath = canonicalPath([[NSFileManager defaultManager]
            stringWithFileSystemRepresentation:buffer length:strlen(buffer)]);
        free(buffer);
        assert(homePath);

        NSString *project = [homePath stringByAppendingPathComponent:@"project"];
        NSString *deps = [project stringByAppendingPathComponent:@"node_modules"];
        makeDir(deps);
        makeFile([deps stringByAppendingPathComponent:@"module.js"], 1024 * 1024);
        makeDir([project stringByAppendingPathComponent:@".git"]);
        assert(symlink("/", [[homePath stringByAppendingPathComponent:@"link"] fileSystemRepresentation]) == 0);

        Listing listing = {0};
        NSString *reason = nil;
        assert(scanDirectory(homePath, &listing) == 0);
        assert(listing.count == 2);
        for (size_t i = 0; i < listing.count; i++)
            assert(classify(entryPath(homePath, &listing.items[i]), listing.items[i].usage, &reason) == 2);
        freeListing(&listing);

        assert(scanDirectory(project, &listing) == 0);
        assert(listing.count == 2);
        assert(!strcmp(listing.items[0].name, "node_modules"));
        assert(listing.items[0].usage.logical == 1024 * 1024);
        assert(classify(deps, listing.items[0].usage, &reason) == 1);
        assert(classify([project stringByAppendingPathComponent:@".git"], listing.items[1].usage, &reason) == 2);
        assert(!trashEntry([project stringByAppendingPathComponent:@".git"], &listing.items[1], NULL, &reason));
        Entry changed = listing.items[0];
        changed.st.st_ino++;
        assert(!trashEntry(deps, &changed, NULL, &reason));
        freeListing(&listing);

        Usage empty = {0}, incomplete = {.flags = INCOMPLETE};
        assert(classify([homePath stringByAppendingPathComponent:@"Library/Caches/example"], empty, &reason) == 1);
        assert(classify([homePath stringByAppendingPathComponent:@"library/Application Support/example"], empty, &reason) == 2);
        assert(classify([homePath stringByAppendingPathComponent:@"Documents"], empty, &reason) == 2);
        assert(classify([homePath stringByAppendingPathComponent:@".npm/_cacache"], empty, &reason) == 1);
        assert(classify([homePath stringByAppendingPathComponent:@"file"], incomplete, &reason) == 2);
        assert(classify(@"/System/Library", empty, &reason) == 2);

        NSString *many = [homePath stringByAppendingPathComponent:@"many"];
        makeDir(many);
        for (int i = 0; i < 250; i++)
            makeFile([many stringByAppendingPathComponent:[NSString stringWithFormat:@"f%03d", i]], 0);
        assert(scanDirectory(many, &listing) == 0);
        assert(listing.count == MAX_ITEMS && listing.totalItems == 250);
        assert(!strcmp(listing.items[0].name, "f000"));
        assert(!strcmp(listing.items[MAX_ITEMS - 1].name, "f199"));
        freeListing(&listing);

        assert([[NSFileManager defaultManager] removeItemAtPath:homePath error:NULL]);
        puts("All tests passed.");
    }
    return 0;
}
