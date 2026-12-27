#import "common.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

 NSString *nameString(const char *s) {
    NSString *v = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:s length:strlen(s)];
    return v ?: @"<geçersiz dosya adı>";
}
 NSString *displayString(NSString *s) {
    NSArray *parts = [s componentsSeparatedByCharactersInSet:[NSCharacterSet controlCharacterSet]];
    return [parts componentsJoinedByString:@"�"];
}
 NSString *formatBytes(uint64_t b) {
    const char *units[] = {"B", "KiB", "MiB", "GiB", "TiB", "PiB"};
    double x = (double)b; int i = 0;
    while (x >= 1024 && i < 5) { x /= 1024; i++; }
    return i ? [NSString stringWithFormat:@"%.1f %s", x, units[i]]
             : [NSString stringWithFormat:@"%llu B", (unsigned long long)b];
}
 NSString *canonicalPath(NSString *p) {
    char *resolved = realpath(p.fileSystemRepresentation, NULL);
    if (!resolved) return nil;
    NSString *r = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:resolved length:strlen(resolved)];
    free(resolved); return r;
}
 NSString *entryPath(NSString *dir, const Entry *e) {
    return [dir stringByAppendingPathComponent:nameString(e->name)];
}
 char *readLine(void) {
    char *line = NULL; size_t cap = 0;
    ssize_t n = getline(&line, &cap, stdin);
    if (n < 0) { free(line); return NULL; }
    while (n && (line[n-1] == '\n' || line[n-1] == '\r')) line[--n] = 0;
    return line;
}
