#import "localization.h"
#import "disk_scan.h"
#import "policy.h"
#include <fcntl.h>
#include <dirent.h>
#include <unistd.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <time.h>

static int progressEnabled;
static uint64_t visited;
static double lastProgress;

static double nowSeconds(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (double)t.tv_sec + t.tv_nsec / 1e9;
}
static void progress(void) {
    visited++;
    if (!progressEnabled || (visited & 4095)) return;
    double t = nowSeconds();
    if (t - lastProgress > 0.35) {
        fprintf(stderr, DSLocalizeUTF8("\rTaranıyor… %llu öğe"), (unsigned long long)visited);
        fflush(stderr);
        lastProgress = t;
    }
}
static int endsWith(const char *s, const char *suffix) {
    size_t n = strlen(s), m = strlen(suffix);
    return n >= m && strcasecmp(s + n - m, suffix) == 0;
}
int sensitiveName(const char *s) {
    const char *names[] = {".git", ".ssh", ".gnupg", ".aws", ".kube", ".docker",
        ".config", ".Trash", ".Trashes", ".env", "Keychains", "Login Data",
        "Cookies", "credentials", "credentials.json", "id_rsa", "id_ed25519",
        "id_ecdsa", "id_dsa", "auth.json", ".npmrc", ".netrc", ".gitconfig", NULL};
    for (int i = 0; names[i]; i++) if (!strcasecmp(s, names[i])) return 1;
    if (!strncasecmp(s, ".env.", 5) || !strncasecmp(s, "id_rsa.", 7) ||
        !strncasecmp(s, "id_ed25519.", 11)) return 1;
    return endsWith(s, ".app") || endsWith(s, ".keychain") ||
        endsWith(s, ".keychain-db") || endsWith(s, ".pem") || endsWith(s, ".key") ||
        endsWith(s, ".sqlite") || endsWith(s, ".sqlite3") || endsWith(s, ".sqlite-wal") ||
        endsWith(s, ".sqlite-shm") || endsWith(s, ".db");
}
static void addUsage(Usage *a, Usage b) {
    a->bytes += b.bytes; a->logical += b.logical; a->files += b.files;
    a->skipped += b.skipped; a->flags |= b.flags;
}
static Usage statUsage(const struct stat *st, const char *name) {
    Usage u = {0};
    if (st->st_blocks > 0) u.bytes = (uint64_t)st->st_blocks * 512;
    if (S_ISREG(st->st_mode) || S_ISLNK(st->st_mode)) {
        if (st->st_size > 0) u.logical = (uint64_t)st->st_size;
        u.files = 1;
    }
    if (protectedComponent(name) || S_ISLNK(st->st_mode) || (S_ISREG(st->st_mode) && st->st_nlink > 1)) u.flags |= SENSITIVE;
    return u;
}
static void markSkipped(Usage *u) { u->flags |= INCOMPLETE; u->skipped++; }

/* Walk using directory descriptors, never following symlinks or crossing devices. */
Usage measureAt(int parent, const char *name, const struct stat *st,
                       dev_t device, int depth, int skipSystemVolumes) {
    Usage u = statUsage(st, name);
    if (depth == 0 && S_ISLNK(st->st_mode)) u.flags |= SENSITIVE;
    progress();
    if (!S_ISDIR(st->st_mode)) return u;
    if (skipSystemVolumes && depth == 1 && !strcmp(name, "Volumes")) {
        markSkipped(&u); return u;
    }
    if (st->st_dev != device || depth >= MAX_DEPTH) { markSkipped(&u); return u; }
    int fd = openat(parent, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) { markSkipped(&u); return u; }
    struct stat opened;
    if (fstat(fd, &opened) || opened.st_dev != st->st_dev || opened.st_ino != st->st_ino) {
        close(fd); markSkipped(&u); return u;
    }
    DIR *dir = fdopendir(fd);
    if (!dir) { close(fd); markSkipped(&u); return u; }
    for (;;) {
        errno = 0;
        struct dirent *de = readdir(dir);
        if (!de) { if (errno) markSkipped(&u); break; }
        if (!strcmp(de->d_name, ".") || !strcmp(de->d_name, "..")) continue;
        struct stat child;
        if (fstatat(dirfd(dir), de->d_name, &child, AT_SYMLINK_NOFOLLOW)) {
            markSkipped(&u); continue;
        }
        addUsage(&u, measureAt(dirfd(dir), de->d_name, &child, device, depth + 1, skipSystemVolumes));
    }
    closedir(dir);
    return u;
}
static int lessEntry(const Entry *a, const Entry *b) {
    if (a->usage.bytes != b->usage.bytes) return a->usage.bytes < b->usage.bytes;
    return strcmp(a->name, b->name) > 0;
}
static void swapEntry(Entry *a, Entry *b) { Entry tmp = *a; *a = *b; *b = tmp; }
static void keepEntry(Listing *l, Entry e) {
    if (l->count < MAX_ITEMS) {
        size_t i = l->count++;
        l->items[i] = e;
        while (i && lessEntry(&l->items[i], &l->items[(i-1)/2])) {
            swapEntry(&l->items[i], &l->items[(i-1)/2]); i = (i-1)/2;
        }
        return;
    }
    if (!lessEntry(&l->items[0], &e)) { free(e.name); return; }
    free(l->items[0].name); l->items[0] = e;
    size_t i = 0;
    for (;;) {
        size_t a = 2*i+1, b = a+1, smallest = i;
        if (a < l->count && lessEntry(&l->items[a], &l->items[smallest])) smallest = a;
        if (b < l->count && lessEntry(&l->items[b], &l->items[smallest])) smallest = b;
        if (smallest == i) break;
        swapEntry(&l->items[i], &l->items[smallest]); i = smallest;
    }
}
static int descending(const void *a, const void *b) {
    const Entry *x = a, *y = b;
    return lessEntry(x,y) ? 1 : lessEntry(y,x) ? -1 : 0;
}
void freeListing(Listing *l) {
    for (size_t i = 0; i < l->count; i++) free(l->items[i].name);
    memset(l, 0, sizeof(*l));
}
int scanDirectory(NSString *path, Listing *l) {
    memset(l, 0, sizeof(*l));
    progressEnabled = isatty(STDERR_FILENO) && (!getenv("TERM") || strcmp(getenv("TERM"), "dumb"));
    int fd = open(path.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return errno;
    struct stat root;
    if (fstat(fd, &root)) { int e = errno; close(fd); return e; }
    DIR *dir = fdopendir(fd);
    if (!dir) { int e = errno; close(fd); return e; }
    visited = 0; lastProgress = nowSeconds();
    int error = 0;
    int rootView = [path isEqualToString:@"/"];
    int systemView = [path isEqualToString:@"/System"];
    for (;;) {
        errno = 0;
        struct dirent *de = readdir(dir);
        if (!de) { if (errno) { error = errno; l->skipped++; } break; }
        if (!strcmp(de->d_name, ".") || !strcmp(de->d_name, "..")) continue;
        struct stat st;
        if (fstatat(dirfd(dir), de->d_name, &st, AT_SYMLINK_NOFOLLOW)) { l->skipped++; continue; }
        int skipRoot = rootView && (!strcmp(de->d_name, "Volumes") || !strcmp(de->d_name, "dev") ||
            !strcmp(de->d_name, "net") || !strcmp(de->d_name, "home") || !strcmp(de->d_name, "Network") ||
            !strcmp(de->d_name, "automount"));
        Usage u;
        if (skipRoot || (systemView && !strcmp(de->d_name, "Volumes"))) {
            u = statUsage(&st, de->d_name); markSkipped(&u);
        } else {
            dev_t device = rootView ? st.st_dev : root.st_dev;
            int skipVolumes = rootView && !strcmp(de->d_name, "System");
            u = measureAt(dirfd(dir), de->d_name, &st, device, 0, skipVolumes);
        }
        l->totalItems++; l->totalBytes += u.bytes; l->skipped += u.skipped;
        char *name = strdup(de->d_name);
        if (!name) { l->skipped++; continue; }
        Entry e = { .name = name, .st = st, .usage = u };
        keepEntry(l, e);
    }
    closedir(dir);
    if (progressEnabled) fprintf(stderr, "%s", DSLocalizeUTF8("\r\033[2KTarama tamamlandı.\n"));
    qsort(l->items, l->count, sizeof(Entry), descending);
    return error;
}
