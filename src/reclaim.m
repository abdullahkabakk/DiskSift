#import "reclaim.h"
#include <sys/attr.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <dirent.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>

static void measurePrivate(int parent, const char *name, const struct stat *st,
                           dev_t device, int depth, ReclaimEstimate *result) {
    if (st->st_dev != device || depth >= 96) {
        result->skippedDirectories++;
        return;
    }
    if (S_ISREG(st->st_mode)) {
        // Removing one name cannot free a multiply linked file.
        if (st->st_nlink > 1) {
            result->hardLinkedFiles++;
            return;
        }
        struct attrlist request = {0};
        request.bitmapcount = ATTR_BIT_MAP_COUNT;
        request.commonattr = ATTR_CMN_RETURNED_ATTRS;
        request.forkattr = ATTR_CMNEXT_PRIVATESIZE;
        struct __attribute__((packed, aligned(4))) {
            uint32_t length;
            attribute_set_t attributes;
            off_t size;
        } buffer = {0};
        if (getattrlistat(parent, name, &request, &buffer, sizeof(buffer),
                          FSOPT_ATTR_CMN_EXTENDED | FSOPT_NOFOLLOW) ||
            !(buffer.attributes.forkattr & ATTR_CMNEXT_PRIVATESIZE) || buffer.size < 0) {
            result->unavailableFiles++;
        } else {
            result->privateBytes += (uint64_t)buffer.size;
        }
        return;
    }
    if (!S_ISDIR(st->st_mode)) return;
    int fd = openat(parent, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    struct stat opened;
    if (fd < 0 || fstat(fd, &opened) || opened.st_dev != st->st_dev || opened.st_ino != st->st_ino) {
        if (fd >= 0) close(fd);
        result->skippedDirectories++;
        return;
    }
    DIR *dir = fdopendir(fd);
    if (!dir) { close(fd); result->skippedDirectories++; return; }
    for (;;) {
        errno = 0;
        struct dirent *entry = readdir(dir);
        if (!entry) {
            if (errno) result->skippedDirectories++;
            break;
        }
        if (!strcmp(entry->d_name, ".") || !strcmp(entry->d_name, "..")) continue;
        struct stat child;
        if (fstatat(dirfd(dir), entry->d_name, &child, AT_SYMLINK_NOFOLLOW)) {
            result->skippedDirectories++;
            continue;
        }
        measurePrivate(dirfd(dir), entry->d_name, &child, device, depth + 1, result);
    }
    closedir(dir);
}

BOOL estimateReclaimable(NSString *path, ReclaimEstimate *result) {
    *result = (ReclaimEstimate){0};
    NSString *parent = path.stringByDeletingLastPathComponent;
    NSString *name = path.lastPathComponent;
    int fd = open(parent.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return NO;
    struct stat st;
    if (fstatat(fd, name.fileSystemRepresentation, &st, AT_SYMLINK_NOFOLLOW)) {
        close(fd);
        return NO;
    }
    measurePrivate(fd, name.fileSystemRepresentation, &st, st.st_dev, 0, result);
    close(fd);
    return YES;
}
