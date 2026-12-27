#import "trash.h"
#include <fcntl.h>
#include <unistd.h>

BOOL trashEntry(NSString *path, const Entry *entry, NSString **errorMessage) {
    NSString *why = nil;
    if (classify(path, entry->usage, &why) == 2) {
        *errorMessage = why; return NO;
    }
    NSString *parent = path.stringByDeletingLastPathComponent;
    if (![path.lastPathComponent isEqualToString:nameString(entry->name)] ||
        ![canonicalPath(parent) isEqualToString:parent]) {
        *errorMessage = @"Yol doğrulanamadı. Yeniden tarayın."; return NO;
    }
    int fd = open(parent.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    struct stat st, parentSt;
    if (fd < 0 || fstat(fd, &parentSt) || fstatat(fd, entry->name, &st, AT_SYMLINK_NOFOLLOW) ||
        st.st_dev != entry->st.st_dev || st.st_ino != entry->st.st_ino ||
        (st.st_mode & S_IFMT) != (entry->st.st_mode & S_IFMT) ||
        ![canonicalPath(parent) isEqualToString:parent]) {
        if (fd >= 0) close(fd);
        *errorMessage = @"Dosya veya yol değişmiş. Yeniden tarayın."; return NO;
    }
    Usage fresh = measureAt(fd, entry->name, &st, parentSt.st_dev, 0, 0);
    close(fd);
    if (classify(path, fresh, &why) == 2) { *errorMessage = why; return NO; }
    struct stat check;
    if (lstat(path.fileSystemRepresentation, &check) || check.st_dev != st.st_dev ||
        check.st_ino != st.st_ino || ![canonicalPath(parent) isEqualToString:parent]) {
        *errorMessage = @"Dosya veya yol değişmiş. Yeniden tarayın."; return NO;
    }
    NSError *error = nil;
    BOOL ok = [[NSFileManager defaultManager] trashItemAtURL:[NSURL fileURLWithPath:path]
                                         resultingItemURL:NULL error:&error];
    if (!ok) *errorMessage = error.localizedDescription ?: @"Çöp Sepeti'ne taşınamadı.";
    return ok;
}
