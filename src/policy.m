#import "policy.h"

NSString *homePath;
void initPolicy(void) {
    homePath = canonicalPath(NSHomeDirectory()) ?: NSHomeDirectory();
}

static int under(NSString *p, NSString *base) {
    return [p caseInsensitiveCompare:base] == NSOrderedSame ||
        [p rangeOfString:[base stringByAppendingString:@"/"] options:NSCaseInsensitiveSearch | NSAnchoredSearch].location != NSNotFound;
}
static int allowedLibraryChild(NSString *p) {
    NSArray *bases = @[@"Library/Caches", @"Library/Logs", @"Library/Developer/Xcode/DerivedData"];
    for (NSString *rel in bases) {
        NSString *base = [homePath stringByAppendingPathComponent:rel];
        if (under(p, base) && [p caseInsensitiveCompare:base] != NSOrderedSame) return 1;
    }
    return 0;
}
static int allowedHiddenChild(NSString *p) {
    for (NSString *rel in @[@".cache", @".npm/_cacache", @".npm/_npx", @".gradle/caches", @".codex/cache"]) {
        NSString *base = [homePath stringByAppendingPathComponent:rel];
        if (under(p, base)) return 1;
    }
    return 0;
}
/* 0 = personal, 1 = cleanup candidate, 2 = protected */
static int containsName(NSArray<NSString *> *names, NSString *name) {
    for (NSString *candidate in names)
        if ([candidate caseInsensitiveCompare:name] == NSOrderedSame) return 1;
    return 0;
}
int classify(NSString *p, Usage u, NSString **reason) {
    if (!under(p, homePath) || [p caseInsensitiveCompare:homePath] == NSOrderedSame) {
        *reason = @"Ev dizini dışı veya ev dizininin tamamı"; return 2;
    }
    NSString *rel = [p substringFromIndex:homePath.length+1];
    NSArray *parts = [rel pathComponents];
    NSString *first = parts.firstObject;
    for (NSString *part in parts) {
        if (sensitiveName(part.fileSystemRepresentation)) {
            *reason = @"Hassas dosya, uygulama veya sürüm kontrolü verisi"; return 2;
        }
    }
    if ([first caseInsensitiveCompare:@"Library"] == NSOrderedSame && !allowedLibraryChild(p)) {
        *reason = @"macOS ve uygulama verileri"; return 2;
    }
    if ([first hasPrefix:@"."] && !allowedHiddenChild(p)) {
        *reason = @"Gizli ayar veya uygulama dizini"; return 2;
    }
    if (parts.count == 1 && containsName(@[@"Desktop", @"Documents", @"Downloads", @"Movies", @"Music",
                               @"Pictures", @"Public", @"Applications"], first)) {
        *reason = @"Standart kullanıcı klasörü"; return 2;
    }
    if (u.flags & INCOMPLETE) { *reason = @"Tarama eksik, içerik doğrulanamadı"; return 2; }
    if (u.flags & SENSITIVE) { *reason = @"İçerikte hassas veri var veya öğe sembolik bağlantı"; return 2; }
    NSString *name = p.lastPathComponent;
    if (allowedLibraryChild(p) || allowedHiddenChild(p) ||
        [@[@"node_modules", @"DerivedData", @".next", @"build", @"dist", @"__pycache__"] containsObject:name]) {
        *reason = @"Önbellek veya yeniden üretilebilir çıktı adayı"; return 1;
    }
    if ([first isEqualToString:@"Downloads"]) { *reason = @"İndirilen kişisel dosya"; return 0; }
    *reason = @"Kişisel dosya veya proje verisi"; return 0;
}
