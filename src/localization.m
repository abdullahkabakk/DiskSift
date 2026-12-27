#import "localization.h"

NSString *DSLocalize(NSString *text) {
    if (!text) return text;
    NSString *language = NSProcessInfo.processInfo.environment[@"DISKSIFT_LANG"];
    if ([language.lowercaseString isEqualToString:@"tr"]) {
        NSDictionary *extra = @{
            @"No items to restore in this session.": @"Bu oturumda geri yüklenecek öğe yok.",
            @"Restored %s\n": @"Geri yüklendi %s\n",
            @"Restore failed: %s\n": @"Geri yükleme başarısız: %s\n",
            @"Could not estimate private space.": @"Özel alan tahmin edilemedi.",
            @"Estimated private file space %s\n": @"Tahmini özel dosya alanı %s\n",
            @"Unavailable files %llu | Hard-linked files skipped %llu | Skipped sections %llu\n":
                @"Ölçülemeyen dosyalar %llu | Atlanan sabit bağlantılar %llu | Atlanan bölümler %llu\n",
            @"This estimate excludes directory metadata and may differ from space actually freed.":
                @"Tahmin klasör metaverisini içermez. Açılan gerçek alan farklı olabilir.",
            @"Check the lockfile and confirm dependencies can be reinstalled before removing this folder.":
                @"Klasörü kaldırmadan önce kilit dosyasını ve bağımlılıkların yeniden kurulabildiğini kontrol edin.",
            @"This is npm's download cache. Check offline needs before clearing it.":
                @"Bu npm indirme önbelleği. Temizlemeden önce çevrimdışı ihtiyaçlarınızı kontrol edin.",
            @"Gradle may need to download dependencies again. Close active builds first.":
                @"Gradle bağımlılıkları yeniden indirebilir. Önce etkin derlemeleri kapatın.",
            @"Close Xcode and check active builds before removing derived data.":
                @"Türetilmiş verileri kaldırmadan önce Xcode'u kapatıp etkin derlemeleri kontrol edin.",
            @"Check whether this data can be regenerated and whether an app is using it.":
                @"Verinin yeniden üretilebildiğini ve bir uygulamanın kullanıp kullanmadığını kontrol edin."
        };
        return extra[text] ?: text;
    }
    if ([text hasPrefix:@"disksift — macOS disk alanı gezgini\n"]) {
        return @"disksift — macOS disk space explorer\n"
               @"Usage\n"
               @"  disksift                  Open home interactively\n"
               @"  disksift [folder]         Open the specified folder\n"
               @"  disksift scan [folder]    Print direct items and recursive directory sizes\n"
               @"  disksift scan --json [folder]    Print a machine-readable JSON report\n"
               @"  disksift /                Open the Mac root (may take a while)\n"
               @"  disksift --help           Help\n"
               @"  disksift --version        Version\n"
               @"Navigation\n"
               @"  3 = open folder   i 3 = info   e 3 = private-space estimate\n"
               @"  t 3 = move to Trash   u = restore last moved item in this session\n"
               @"  b = back          r = refresh   n/p = next/previous page\n"
               @"  / text = search by name   f candidate|caution|protected = filter by label\n"
               @"/ or f clear = remove filter   q = quit\n"
               @"Red PROTECTED items cannot be moved with this tool. Green CANDIDATE labels\n"
               @"are estimates. Check contents before deleting. Allocated space is not a guarantee\n"
               @"of space reclaimed after removal. JSON includes direct items and recursive directory sizes.";
    }
    static NSDictionary<NSString *, NSString *> *translations;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        translations = @{
            @"Devam etmek için COP yazın: ": @"Type TRASH to continue: ",
            @"\n[3 aç | i 3 bilgi | s 3 çöp | / ara | f süz | g geri | y yenile | n/p sayfa | q çık] > ": @"\n[3 open | i info | e estimate | t trash | u undo | / search | f filter | b back | r refresh | n/p page | q quit] > ",
            @"Ev dizini dışı veya geçersiz yol": @"Outside the home directory or invalid path",
            @"Güvenli olmayan veya değişen içerik. Yeniden tarayın.": @"Unsafe or changed contents. Scan again.",
            @"Geçersiz öğe.": @"Invalid item.",
            @"Çöp Sepeti'ne taşınamadı.": @"Could not move to Trash.",
            @"Çöp Sepeti kaydı doğrulanamadı.": @"Trash record could not be verified.",
            @"Hedef klasör değişmiş veya bulunamıyor.": @"The destination folder has changed or is missing.",
            @"Çöp Sepeti öğesi değişmiş veya bulunamıyor.": @"The Trash item has changed or is missing.",
            @"Hedef zaten var veya doğrulanamadı.": @"The destination already exists or could not be verified.",
            @"Geri yükleme başarısız.": @"Restore failed.",

            @"\rTaranıyor… %llu öğe": @"\rScanning… %llu items",
            @"\r\033[2KTarama tamamlandı.\n": @"\r\033[2KScan complete.\n",
            @"Etiket aday, dikkat veya korumali olmalı.": @"Label must be candidate, caution, or protected.",
            @"KORUMALI": @"PROTECTED",
            @"ADAY": @"CANDIDATE",
            @"DIKKAT": @"CAUTION",
            @" [eksik]": @" [incomplete]",
            @" | Eksik okuma: %llu": @" | Incomplete reads: %llu",
            @"Eşleşen öğe %zu\n": @"Matching items %zu\n",
            @"Sayfa %zu/%zu\n": @"Page %zu/%zu\n",
            @"Neden: %s\n": @"Why: %s\n",
            @"Taranıyor… %llu öğe": @"Scanning… %llu items",
            @"Tarama tamamlandı.": @"Scan complete.",
            @"Taşıma engellendi: %s\n": @"Move blocked: %s\n",
            @"\nÇöp Sepeti'ne taşınacak: %s\n": @"\nMove to Trash: %s\n",
            @"İptal edildi.": @"Cancelled.",
            @"Taşınamadı: %s\n": @"Could not move: %s\n",
            @"Çöp Sepeti'ne taşındı. Alan, sepet boşaltılınca açılabilir.": @"Moved to Trash. Space may be freed when Trash is emptied.",
            @"Geçersiz seçenek. disksift --help\n": @"Invalid option. Run disksift --help\n",
            @"Klasör bulunamadı veya yol okunamadı.\n": @"Folder not found or path could not be read.\n",
            @"Tarama başarısız: %s\n": @"Scan failed: %s\n",
            @"\n[3 aç | i 3 bilgi | s 3 çöp | g geri | y yenile | n/p sayfa | q çık] > ": @"\n[3 open | i 3 info | s 3 trash | g back | y refresh | n/p page | q quit] > ",
            @"Geri dönülecek klasör yok.": @"No folder to go back to.",
            @"Komut anlaşılamadı.": @"Unknown command.",
            @"Geçerli bir öğe numarası yazın.": @"Enter a valid item number.",
            @"Yol değişmiş veya bağlantı içeriyor.": @"Path has changed or contains a link.",
            @"Yol doğrulanamadı. Yeniden tarayın.": @"Could not verify path. Scan again.",
            @"Dosya veya yol değişmiş. Yeniden tarayın.": @"File or path has changed. Scan again.",
            @"Toplam ölçülen alan %s  |  Birimde kullanılabilir %s\n": @"Total measured space %s  |  Available on volume %s\n",
            @"Toplam ölçülen alan %s\n": @"Total measured space %s\n",
            @"Ölçülen ayrılmış alan %s  |  Birimde kullanılabilir %s\n": @"Measured allocated space %s  |  Available on volume %s\n",
            @"Ölçülen ayrılmış alan %s\n": @"Measured allocated space %s\n",
            @"Gösterilmeyen öğeler: %llu | Bu öğelerin ölçülen ayrılmış alanı: %s\n": @"Omitted items: %llu | Their measured allocated space: %s\n",
            @"Ayrılmış alan ölçümüdür; silince geri kazanılacak alanla aynı olmayabilir.": @"This is allocated space; it may differ from space reclaimed after removal.",
            @"%llu doğrudan öğe": @"%llu direct items",
            @" | En büyük %zu gösteriliyor": @" | Showing the largest %zu",
            @"Gösterilecek öğe yok.\n": @"No items to display.\n",
            @"Codex çalışma ağaçları proje kopyaları ve yerel değişiklikler içerebilir.": @"Codex worktrees may contain project copies and local changes.",
            @"npm indirdiği paketleri veya geçici çalıştırma ortamlarını burada tutar.": @"npm stores downloaded packages or temporary execution environments here.",
            @"Uygulamalar burada geçici veya yeniden indirilebilir veriler tutabilir.": @"Applications may store temporary or downloadable data here.",
            @"Uygulama verileri ve ayarlar burada tutulabilir. Kişisel veriler de içerebilir.": @"Application data and settings may be stored here, including personal data.",
            @"Sanal disk veya konteyner verileri yer kaplıyor olabilir.": @"Virtual disks or container data may be using space.",
            @"JavaScript projesinin paketleri ve bağımlılıkları burada bulunur.": @"JavaScript project packages and dependencies are stored here.",
            @"Derleme veya çalışma sırasında üretilen çıktılar burada bulunabilir.": @"Build or runtime output may be stored here.",
            @"Arşiv veya disk görüntüsünün kendi boyutu yüksek olabilir.": @"The archive or disk image itself may be large.",
            @"Video, ses veya büyük görsel verileri yüksek alan kullanabilir.": @"Video, audio, or large images may use substantial space.",
            @"Boyut, klasörün okunabilen alt öğelerinin toplamını içerir. İçeri girmek için numarasını yazın.": @"Size includes readable items in the folder. Enter its number to open it.",
            @"Gösterilen alan dosyanın diskte ayırdığı bloklardan hesaplanır.": @"Displayed space is calculated from blocks allocated on disk.",
            @"Ayrılmış alan %s | Mantıksal boyut %s | Dosya/bağ %llu\n": @"Allocated space %s | Logical size %s | Files/links %llu\n",
            @"Okunamayan veya atlanan bölüm %llu\n": @"Unreadable or skipped sections %llu\n",
            @"Aday etiketi güvenli silme garantisi vermez. İçeriği kontrol edin.\n": @"The candidate label does not guarantee safe deletion. Check the contents.\n",
            @"<geçersiz dosya adı>": @"<invalid filename>",
            @"Ev dizini dışı veya ev dizininin tamamı": @"Outside the home directory or the entire home directory",
            @"Hassas dosya, uygulama veya sürüm kontrolü verisi": @"Sensitive file, application, or version control data",
            @"Standart kullanıcı klasörü": @"Standard user folder",
            @"Tarama eksik, içerik doğrulanamadı": @"Scan incomplete; contents could not be verified",
            @"İçerikte hassas veri var veya öğe sembolik bağlantı": @"Contains sensitive data or is a symbolic link",
            @"Önbellek veya yeniden üretilebilir çıktı adayı": @"Possible cache or reproducible output",
            @"İndirilen kişisel dosya": @"Personal download",
            @"Kişisel dosya veya proje verisi": @"Personal file or project data",
        };
    });
    return translations[text] ?: text;
}

const char *DSLocalizeUTF8(const char *text) {
    if (!text) return NULL;
    NSString *value = [NSString stringWithUTF8String:text];
    return value ? DSLocalize(value).UTF8String : text;
}
