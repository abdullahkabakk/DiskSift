#import "policy.h"
#include <string.h>
#include <strings.h>

NSString *homePath;
void initPolicy(void) {
    homePath = canonicalPath(NSHomeDirectory()) ?: NSHomeDirectory();
}

static BOOL containsName(NSArray<NSString *> *names, NSString *name) {
    for (NSString *candidate in names)
        if ([candidate caseInsensitiveCompare:name] == NSOrderedSame) return YES;
    return NO;
}
BOOL protectedComponent(const char *name) {
    if (!name || !*name || !strcmp(name, ".") || !strcmp(name, "..") || strchr(name, '/')) return YES;
    if (sensitiveName(name)) return YES;
    const char *extra[] = {".azure", ".gcloud", ".password-store", ".local", ".mozilla",
        ".config", ".kdbx", ".svn", ".hg", ".bzr", ".venv", "venv",
        "Preferences", "Application Support", "Containers", "Group Containers",
        "Mail", "Messages", "Photos Library.photoslibrary", "Backups.backupdb",
        "secrets", "secret", "private", "token", "tokens", "token.json",
        "service-account.json", "keystore", "known_hosts", "authorized_keys", NULL};
    for (int i = 0; extra[i]; i++) if (!strcasecmp(name, extra[i])) return YES;
    const char *suffixes[] = {".kdbx", ".p12", ".pfx", ".p8", ".mobileprovision",
        ".pem", ".key", ".ovpn", ".sparsebundle", ".backupbundle", ".photoslibrary", NULL};
    size_t n = strlen(name);
    for (int i = 0; suffixes[i]; i++) {
        size_t m = strlen(suffixes[i]);
        if (n >= m && !strcasecmp(name+n-m, suffixes[i])) return YES;
    }
    return NO;
}
static BOOL validAbsolutePath(NSString *path) {
    if (!path.isAbsolutePath) return NO;
    NSArray *parts = [path componentsSeparatedByString:@"/"];
    for (NSUInteger i = 1; i < parts.count; i++)
        if (![parts[i] length] || [parts[i] isEqualToString:@"."] || [parts[i] isEqualToString:@".."]) return NO;
    return YES;
}
static BOOL exactUnder(NSString *p, NSString *base) {
    return [p isEqualToString:base] || [p hasPrefix:[base stringByAppendingString:@"/"]];
}
static BOOL allowedChild(NSString *p, NSArray<NSString *> *bases, BOOL includeBase) {
    for (NSString *rel in bases) {
        NSString *base = [homePath stringByAppendingPathComponent:rel];
        if (exactUnder(p, base) && (includeBase || ![p isEqualToString:base])) return YES;
    }
    return NO;
}
int classify(NSString *p, Usage u, NSString **reason) {
    NSString *why = nil;
    if (!homePath || !validAbsolutePath(p) ||
        !exactUnder(p, homePath) || [p isEqualToString:homePath] ||
        p.length <= homePath.length + 1) {
        why = @"Ev dizini dışı veya geçersiz yol";
    } else {
        NSString *rel = [p substringFromIndex:homePath.length+1];
        NSArray *parts = rel.pathComponents;
        NSString *first = parts.firstObject;
        BOOL libraryChild = allowedChild(p, @[@"Library/Caches", @"Library/Logs", @"Library/Developer/Xcode/DerivedData"], NO);
        BOOL hiddenChild = allowedChild(p, @[@".cache", @".npm/_cacache", @".npm/_npx", @".gradle/caches", @".codex/cache"], YES);
        for (NSString *part in parts) {
            if (protectedComponent(part.fileSystemRepresentation)) {
                why = @"Hassas dosya, uygulama veya sürüm kontrolü verisi"; break;
            }
        }
        if (!why && [first caseInsensitiveCompare:@"Library"] == NSOrderedSame && !libraryChild)
            why = @"macOS ve uygulama verileri";
        if (!why && [first hasPrefix:@"."] && !hiddenChild)
            why = @"Gizli ayar veya uygulama dizini";
        if (!why && parts.count == 1 && containsName(@[@"Desktop", @"Documents", @"Downloads", @"Movies",
            @"Music", @"Pictures", @"Public", @"Applications", @"Sites"], first))
            why = @"Standart kullanıcı klasörü";
        if (!why && (u.flags & INCOMPLETE)) why = @"Tarama eksik, içerik doğrulanamadı";
        if (!why && (u.flags & SENSITIVE)) why = @"İçerikte hassas veri var veya öğe sembolik bağlantı";
        if (!why) {
            if (libraryChild || hiddenChild ||
                [@[@"node_modules", @"DerivedData", @".next", @"build", @"dist", @"__pycache__"] containsObject:p.lastPathComponent]) {
                if (reason) *reason = @"Önbellek veya yeniden üretilebilir çıktı adayı";
                return 1;
            }
            if (reason) *reason = [first caseInsensitiveCompare:@"Downloads"] == NSOrderedSame ?
                @"İndirilen kişisel dosya" : @"Kişisel dosya veya proje verisi";
            return 0;
        }
    }
    if (reason) *reason = why;
    return 2;
}
