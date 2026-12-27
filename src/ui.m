#import "ui.h"
#import "localization.h"
#include <sys/statvfs.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int colorEnabled;
static NSUInteger selectedItem = NSNotFound;
void setSelectedItem(NSUInteger index) { selectedItem = index; }
void initUI(void) {
    colorEnabled = isatty(STDOUT_FILENO) && !getenv("NO_COLOR") &&
        (!getenv("TERM") || strcmp(getenv("TERM"), "dumb"));
}

static void printColored(int kind, NSString *s) {
    const char *c = kind == 2 ? "\033[31m" : kind == 1 ? "\033[32m" : "\033[33m";
    printf(DSLocalizeUTF8("%s%s%s"), colorEnabled ? c : "", s.UTF8String, colorEnabled ? "\033[0m" : "");
}
static NSString *tag(int kind) {
    return DSLocalize(kind == 2 ? @"KORUMALI" : kind == 1 ? @"ADAY" : @"DIKKAT");
}
static void renderListing(NSString *path, Listing *l, NSIndexSet *indices, size_t page, int all) {
    printf(DSLocalizeUTF8("\n%s\n"), displayString(path).UTF8String);
    struct statvfs v;
    if (!statvfs(path.fileSystemRepresentation, &v)) {
        printf(DSLocalizeUTF8("Ölçülen ayrılmış alan %s  |  Birimde kullanılabilir %s\n"),
            formatBytes(l->totalBytes).UTF8String,
            formatBytes((uint64_t)v.f_bavail * v.f_frsize).UTF8String);
    } else printf(DSLocalizeUTF8("Ölçülen ayrılmış alan %s\n"), formatBytes(l->totalBytes).UTF8String);
    printf(DSLocalizeUTF8("%llu doğrudan öğe"), (unsigned long long)l->totalItems);
    if (l->totalItems > l->count) printf(DSLocalizeUTF8(" | En büyük %zu gösteriliyor"), l->count);
    if (l->skipped) printf(DSLocalizeUTF8(" | Eksik okuma: %llu"), (unsigned long long)l->skipped);
    printf("%s", DSLocalizeUTF8("\n"));
    if (l->totalItems > l->count) {
        uint64_t shownBytes = 0;
        for (size_t i = 0; i < l->count; i++) shownBytes += l->items[i].usage.bytes;
        printf(DSLocalizeUTF8("Gösterilmeyen öğeler: %llu | Bu öğelerin ölçülen ayrılmış alanı: %s\n"),
            (unsigned long long)(l->totalItems - l->count),
            formatBytes(l->totalBytes >= shownBytes ? l->totalBytes - shownBytes : 0).UTF8String);
    }
    puts(DSLocalizeUTF8("Ayrılmış alan ölçümüdür; silince geri kazanılacak alanla aynı olmayabilir."));
    size_t count = indices ? indices.count : l->count;
    size_t start = all ? 0 : page * DS_PAGE_SIZE, end = all ? count : start + DS_PAGE_SIZE;
    if (end > count) end = count;
    for (size_t pos = start; pos < end; pos++) {
        size_t i = pos;
        if (indices) {
            NSUInteger index = indices.firstIndex;
            for (size_t n = 0; n < pos; n++) index = [indices indexGreaterThanIndex:index];
            i = index;
        }
        Entry *e = &l->items[i]; NSString *why;
        int kind = classify(entryPath(path,e), e->usage, &why);
        double fraction = l->count && l->items[0].usage.bytes ?
            (double)e->usage.bytes / l->items[0].usage.bytes : 0;
        int filled = fraction > 0 ? (int)(fraction * 8 + 0.5) : 0;
        if (filled > 8) filled = 8;
        printf("%c", i == selectedItem ? '>' : ' ');
        printf(DSLocalizeUTF8("%3zu  %10s  ["), i+1, formatBytes(e->usage.bytes).UTF8String);
        for (int j = 0; j < 8; j++) putchar(j < filled ? '#' : '.');
        printf("%s", DSLocalizeUTF8("] "));
        printColored(kind, [NSString stringWithFormat:@"%-9s", tag(kind).UTF8String]);
        printf(DSLocalizeUTF8(" %s%s%s\n"), S_ISDIR(e->st.st_mode) ? "▸ " : "  ",
            displayString(nameString(e->name)).UTF8String, (e->usage.flags & INCOMPLETE) ? DSLocalizeUTF8(" [eksik]") : "");
    }
    if (indices) printf(DSLocalizeUTF8("Eşleşen öğe %zu\n"), count);
    if (!all && count > DS_PAGE_SIZE) printf(DSLocalizeUTF8("Sayfa %zu/%zu\n"), page+1, (count+DS_PAGE_SIZE-1)/DS_PAGE_SIZE);
    if (!count) printf("%s", DSLocalizeUTF8("Gösterilecek öğe yok.\n"));
}
void showListing(NSString *path, Listing *l, size_t page, int all) {
    renderListing(path, l, nil, page, all);
}
void showFilteredListing(NSString *path, Listing *l, NSIndexSet *indices, size_t page) {
    renderListing(path, l, indices, page, 0);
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
    printf(DSLocalizeUTF8("\n%s\n"), displayString(path).UTF8String);
    printColored(kind, tag(kind));
    printf(DSLocalizeUTF8("  %s\n"), DSLocalize(why).UTF8String);
    printf(DSLocalizeUTF8("Ayrılmış alan %s | Mantıksal boyut %s | Dosya/bağ %llu\n"),
        formatBytes(e->usage.bytes).UTF8String, formatBytes(e->usage.logical).UTF8String,
        (unsigned long long)e->usage.files);
    printf(DSLocalizeUTF8("Neden: %s\n"), DSLocalize(spaceExplanation(path, &e->st)).UTF8String);
    if (e->usage.skipped) printf(DSLocalizeUTF8("Okunamayan veya atlanan bölüm %llu\n"), (unsigned long long)e->usage.skipped);
    if (kind == 1) {
        NSString *name = path.lastPathComponent.lowercaseString;
        if ([name isEqualToString:@"node_modules"])
            puts(DSLocalizeUTF8("Check the lockfile and confirm dependencies can be reinstalled before removing this folder."));
        else if ([path containsString:@"/.npm/_cacache"])
            puts(DSLocalizeUTF8("This is npm's download cache. Check offline needs before clearing it."));
        else if ([path containsString:@"/.gradle/caches"])
            puts(DSLocalizeUTF8("Gradle may need to download dependencies again. Close active builds first."));
        else if ([name isEqualToString:@"deriveddata"])
            puts(DSLocalizeUTF8("Close Xcode and check active builds before removing derived data."));
        else puts(DSLocalizeUTF8("Check whether this data can be regenerated and whether an app is using it."));
    }
    if (kind == 1) printf("%s", DSLocalizeUTF8("Aday etiketi güvenli silme garantisi vermez. İçeriği kontrol edin.\n"));
}
void help(void) {
    puts(DSLocalizeUTF8("disksift — macOS disk alanı gezgini\n"
         "Kullanım\n"
         "  disksift                  Ev dizinini etkileşimli aç\n"
         "  disksift [klasör]         Belirtilen klasörü aç\n"
         "  disksift scan [klasör]    Doğrudan öğeleri ve alt klasör ölçülerini yazdır\n"
         "  disksift scan --json [klasör]    Makinece okunabilir JSON raporu\n"
         "  disksift /                Mac kök dizinini aç (uzun sürebilir)\n"
         "  disksift --help           Yardım\n"
         "  disksift --version        Sürüm\n"
         "Gezinme\n"
         "  3 = klasöre gir   i 3 = bilgi   s 3 = Çöp Sepeti'ne taşı\n"
         "  g = geri         y = yenile     n/p = sonraki/önceki sayfa\n"
         "  / metin = ada göre ara   f aday|dikkat|korumali = etiketi süz\n"
         "  / veya f temizle = süzgeci kaldır   q = çık\n"
         "Kırmızı KORUMALI öğeler araçla taşınamaz. Yeşil ADAY etiketi\n"
         "yalnızca bir tahmindir. Ayrılmış alan, silince açılan alan garantisi değildir.\n"
         "JSON raporu doğrudan öğeleri döndürür; klasör boyutları alt öğeleri kapsar."));
}
