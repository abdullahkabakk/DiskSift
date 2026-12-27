#import "ui.h"
#include <sys/statvfs.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int colorEnabled;
void initUI(void) {
    colorEnabled = isatty(STDOUT_FILENO) && !getenv("NO_COLOR") &&
        (!getenv("TERM") || strcmp(getenv("TERM"), "dumb"));
}

static void printColored(int kind, NSString *s) {
    const char *c = kind == 2 ? "\033[31m" : kind == 1 ? "\033[32m" : "\033[33m";
    printf("%s%s%s", colorEnabled ? c : "", s.UTF8String, colorEnabled ? "\033[0m" : "");
}
static NSString *tag(int kind) {
    return kind == 2 ? @"KORUMALI" : kind == 1 ? @"ADAY" : @"DIKKAT";
}
void showListing(NSString *path, Listing *l, size_t page, int all) {
    printf("\n%s\n", displayString(path).UTF8String);
    struct statvfs v;
    if (!statvfs(path.fileSystemRepresentation, &v)) {
        printf("Toplam ölçülen alan %s  |  Birimde kullanılabilir %s\n",
            formatBytes(l->totalBytes).UTF8String,
            formatBytes((uint64_t)v.f_bavail * v.f_frsize).UTF8String);
    } else printf("Toplam ölçülen alan %s\n", formatBytes(l->totalBytes).UTF8String);
    printf("%llu doğrudan öğe", (unsigned long long)l->totalItems);
    if (l->totalItems > l->count) printf(" | En büyük %zu gösteriliyor", l->count);
    if (l->skipped) printf(" | Eksik okuma: %llu", (unsigned long long)l->skipped);
    printf("\n");
    size_t start = all ? 0 : page * DS_PAGE_SIZE, end = all ? l->count : start + DS_PAGE_SIZE;
    if (end > l->count) end = l->count;
    for (size_t i = start; i < end; i++) {
        Entry *e = &l->items[i]; NSString *why;
        int kind = classify(entryPath(path,e), e->usage, &why);
        printf("%3zu  %10s  ", i+1, formatBytes(e->usage.bytes).UTF8String);
        printColored(kind, [NSString stringWithFormat:@"%-9s", tag(kind).UTF8String]);
        printf(" %s%s%s\n", S_ISDIR(e->st.st_mode) ? "▸ " : "  ",
            displayString(nameString(e->name)).UTF8String, (e->usage.flags & INCOMPLETE) ? " [eksik]" : "");
    }
    if (!all && l->count > DS_PAGE_SIZE) printf("Sayfa %zu/%zu\n", page+1, (l->count+DS_PAGE_SIZE-1)/DS_PAGE_SIZE);
    if (!l->count) printf("Gösterilecek öğe yok.\n");
}
static NSString *spaceExplanation(NSString *path, const struct stat *st) {
    NSString *p = path.lowercaseString;
    NSString *name = path.lastPathComponent.lowercaseString;
    NSString *ext = name.pathExtension;
    if ([p hasSuffix:@"/.codex/worktrees"] || [p containsString:@"/.codex/worktrees/"])
        return @"Codex çalışma ağaçları proje kopyaları ve yerel değişiklikler içerebilir.";
    if ([p containsString:@"/.npm/_cacache"] || [p containsString:@"/.npm/_npx"])
        return @"npm indirdiği paketleri veya geçici çalıştırma ortamlarını burada tutar.";
    if ([p containsString:@"/library/caches/"] || [p containsString:@"/.cache/"] || [p containsString:@"/.codex/cache"])
        return @"Uygulamalar burada geçici veya yeniden indirilebilir veriler tutabilir.";
    if ([p containsString:@"/library/application support/"] || [p containsString:@"/library/containers/"])
        return @"Uygulama verileri ve ayarlar burada tutulabilir. Kişisel veriler de içerebilir.";
    if ([p containsString:@"docker"] || [@[@"qcow2", @"vmdk", @"vdi", @"sparsebundle"] containsObject:ext])
        return @"Sanal disk veya konteyner verileri yer kaplıyor olabilir.";
    if ([name isEqualToString:@"node_modules"])
        return @"JavaScript projesinin paketleri ve bağımlılıkları burada bulunur.";
    if ([@[@"build", @"dist", @".next", @"deriveddata", @"__pycache__"] containsObject:name])
        return @"Derleme veya çalışma sırasında üretilen çıktılar burada bulunabilir.";
    if ([@[@"zip", @"tar", @"gz", @"7z", @"rar", @"dmg", @"iso"] containsObject:ext])
        return @"Arşiv veya disk görüntüsünün kendi boyutu yüksek olabilir.";
    if ([@[@"mp4", @"mov", @"mkv", @"avi", @"wav", @"psd", @"raw"] containsObject:ext])
        return @"Video, ses veya büyük görsel verileri yüksek alan kullanabilir.";
    if (S_ISDIR(st->st_mode))
        return @"Boyut, klasörün okunabilen alt öğelerinin toplamını içerir. İçeri girmek için numarasını yazın.";
    return @"Gösterilen alan dosyanın diskte ayırdığı bloklardan hesaplanır.";
}
void showInfo(NSString *path, Entry *e) {
    NSString *why; int kind = classify(path, e->usage, &why);
    printf("\n%s\n", displayString(path).UTF8String);
    printColored(kind, tag(kind));
    printf("  %s\n", why.UTF8String);
    printf("Diskte %s | Mantıksal boyut %s | Dosya/bağ %llu\n",
        formatBytes(e->usage.bytes).UTF8String, formatBytes(e->usage.logical).UTF8String,
        (unsigned long long)e->usage.files);
    printf("Neden: %s\n", spaceExplanation(path, &e->st).UTF8String);
    if (e->usage.skipped) printf("Okunamayan veya atlanan bölüm %llu\n", (unsigned long long)e->usage.skipped);
    if (kind == 1) printf("Aday etiketi güvenli silme garantisi vermez. İçeriği kontrol edin.\n");
}
void help(void) {
    puts("disksift — macOS disk alanı gezgini\n"
         "Kullanım\n"
         "  disksift                  Ev dizinini etkileşimli aç\n"
         "  disksift [klasör]         Belirtilen klasörü aç\n"
         "  disksift scan [klasör]    Listeyi yazdır ve çık\n"
         "  disksift /                Mac kök dizinini aç (uzun sürebilir)\n"
         "  disksift --help           Yardım\n"
         "  disksift --version        Sürüm\n"
         "Gezinme\n"
         "  3 = klasöre gir   i 3 = bilgi   s 3 = Çöp Sepeti'ne taşı\n"
         "  g = geri         y = yenile     n/p = sonraki/önceki sayfa\n"
         "  q = çık\n"
         "Kırmızı KORUMALI öğeler araçla taşınamaz. Yeşil ADAY etiketi\n"
         "yalnızca bir tahmindir. Silme öncesinde içeriği kontrol edin.");
}
