#import "trash.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        homePath = @"/Users/test";
        Usage empty = {0};
        NSString *reason = nil;
        assert(classify(@"/Users/test", empty, &reason) == 2);
        assert(classify(@"/Users/test-other/Documents/file", empty, &reason) == 2);
        assert(classify(@"/Users/TEST/Documents/file", empty, &reason) == 2);
        assert(classify(@"/Users/test/Documents/../Library", empty, &reason) == 2);
        assert(classify(@"/Users/test/Documents", empty, &reason) == 2);
        assert(classify(@"/Users/test/Library", empty, &reason) == 2);
        assert(classify(@"/Users/test/Library/Caches", empty, &reason) == 2);
        assert(classify(@"/Users/test/Library/Caches/app", empty, &reason) == 1);
        assert(classify(@"/Users/test/Library/Application Support/app", empty, &reason) == 2);
        assert(classify(@"/Users/test/.ssh/id_rsa", empty, &reason) == 2);
        assert(classify(@"/Users/test/.cache/tool", empty, &reason) == 1);
        assert(classify(@"/Users/test/Documents/project/.env.local", empty, &reason) == 2);
        assert(classify(@"/Users/test/Documents/project/file", empty, &reason) == 0);
        assert(classify(@"/Users/test/Documents/project/build", empty, &reason) == 1);
        Usage incomplete = {.flags = INCOMPLETE};
        Usage sensitive = {.flags = SENSITIVE};
        assert(classify(@"/Users/test/Documents/project/build", incomplete, &reason) == 2);
        assert(classify(@"/Users/test/Documents/project/build", sensitive, &reason) == 2);
        assert(protectedComponent("vault.kdbx"));
        assert(protectedComponent(".git"));
        assert(protectedComponent("../"));
        assert(!protectedComponent("ordinary.txt"));
        NSString *error = nil;
        assert(!trashEntry(@"/Users/test/Documents", NULL, NULL, &error));
        assert(error);
        puts("Safety policy tests passed.");
    }
    return 0;
}
