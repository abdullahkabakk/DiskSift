#import "trash.h"
#include <fcntl.h>
#include <unistd.h>
#include <dirent.h>
#include <errno.h>
#include <string.h>

static BOOL sameObject(const struct stat *a, const struct stat *b) {
    return a->st_dev == b->st_dev && a->st_ino == b->st_ino &&
        (a->st_mode & S_IFMT) == (b->st_mode & S_IFMT);
}

// Reject links, special files, mounted directories, unreadable trees and
// sensitive names at every depth. Never follow a directory symlink.
static BOOL validateTree(int parent, const char *name, const struct stat *st, dev_t device, int depth) {
    if (depth >= MAX_DEPTH || st->st_dev != device || protectedComponent(name)) return NO;
    if (S_ISREG(st->st_mode)) return st->st_nlink == 1;
    if (!S_ISDIR(st->st_mode)) return NO;
    int fd = openat(parent, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return NO;
    struct stat opened, after;
    if (fstat(fd, &opened) || !sameObject(st, &opened)) { close(fd); return NO; }
    DIR *dir = fdopendir(fd);
    if (!dir) { close(fd); return NO; }
    BOOL valid = YES;
    for (;;) {
        errno = 0;
        struct dirent *de = readdir(dir);
        if (!de) { if (errno) valid = NO; break; }
        if (!strcmp(de->d_name, ".") || !strcmp(de->d_name, "..")) continue;
        struct stat child;
        if (fstatat(dirfd(dir), de->d_name, &child, AT_SYMLINK_NOFOLLOW) ||
            !validateTree(dirfd(dir), de->d_name, &child, device, depth + 1)) {
            valid = NO; break;
        }
    }
    if (fstat(dirfd(dir), &after) || !sameObject(&opened, &after) ||
        opened.st_mtimespec.tv_sec != after.st_mtimespec.tv_sec ||
        opened.st_mtimespec.tv_nsec != after.st_mtimespec.tv_nsec ||
        opened.st_ctimespec.tv_sec != after.st_ctimespec.tv_sec ||
        opened.st_ctimespec.tv_nsec != after.st_ctimespec.tv_nsec) valid = NO;
    closedir(dir);
    return valid;
}

BOOL trashEntry(NSString *path, const Entry *entry, NSURL **resultingURL, NSString **errorMessage) {
    if (resultingURL) *resultingURL = nil;
    NSString *why = nil;
    if (!entry || !entry->name || classify(path, entry->usage, &why) == 2) {
        if (errorMessage) *errorMessage = why ?: @"Geçersiz öğe.";
        return NO;
    }
    NSString *parent = path.stringByDeletingLastPathComponent;
    const char *last = path.lastPathComponent.fileSystemRepresentation;
    if (!last || strcmp(last, entry->name) || ![canonicalPath(parent) isEqualToString:parent]) {
        if (errorMessage) *errorMessage = @"Yol doğrulanamadı. Yeniden tarayın.";
        return NO;
    }
    int fd = open(parent.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    struct stat st, parentSt;
    if (fd < 0 || fstat(fd, &parentSt) || fstatat(fd, entry->name, &st, AT_SYMLINK_NOFOLLOW) ||
        !sameObject(&st, &entry->st) || st.st_dev != parentSt.st_dev ||
        ![canonicalPath(parent) isEqualToString:parent]) {
        if (fd >= 0) close(fd);
        if (errorMessage) *errorMessage = @"Dosya veya yol değişmiş. Yeniden tarayın.";
        return NO;
    }
    if (!validateTree(fd, entry->name, &st, parentSt.st_dev, 0)) {
        close(fd);
        if (errorMessage) *errorMessage = @"Güvenli olmayan veya değişen içerik. Yeniden tarayın.";
        return NO;
    }
    Usage fresh = measureAt(fd, entry->name, &st, parentSt.st_dev, 0, 0);
    if (classify(path, fresh, &why) == 2) {
        close(fd);
        if (errorMessage) *errorMessage = why;
        return NO;
    }
    struct stat current, currentParent;
    if (lstat(parent.fileSystemRepresentation, &currentParent) || !sameObject(&parentSt, &currentParent) ||
        fstatat(fd, entry->name, &current, AT_SYMLINK_NOFOLLOW) || !sameObject(&st, &current) ||
        lstat(path.fileSystemRepresentation, &current) || !sameObject(&st, &current) ||
        ![canonicalPath(parent) isEqualToString:parent]) {
        close(fd);
        if (errorMessage) *errorMessage = @"Dosya veya yol değişmiş. Yeniden tarayın.";
        return NO;
    }
    // Foundation's Trash API accepts a URL rather than a directory descriptor.
    // Keep the parent descriptor open through the final operation.
    NSError *error = nil;
    NSURL *trashURL = nil;
    BOOL ok = [[NSFileManager defaultManager] trashItemAtURL:[NSURL fileURLWithPath:path]
                                         resultingItemURL:&trashURL error:&error];
    close(fd);
    if (ok && resultingURL) *resultingURL = trashURL;
    if (!ok && errorMessage) *errorMessage = error.localizedDescription ?: @"Çöp Sepeti'ne taşınamadı.";
    return ok;
}
