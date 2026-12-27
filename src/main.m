#import "ui.h"
#import "trash.h"
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static BOOL confirmAndTrash(NSString *path, Entry *entry) {
    NSString *reason = nil;
    if (classify(path, entry->usage, &reason) == 2) {
        printf("Taşıma engellendi: %s\n", reason.UTF8String); return NO;
    }
    printf("\nÇöp Sepeti'ne taşınacak: %s\n", displayString(path).UTF8String);
    printf("Devam etmek için COP yazın: "); fflush(stdout);
    char *answer = readLine();
    BOOL confirmed = answer && !strcmp(answer, "COP");
    free(answer);
    if (!confirmed) { puts("İptal edildi."); return NO; }
    if (!trashEntry(path, entry, &reason)) {
        printf("Taşınamadı: %s\n", reason.UTF8String); return NO;
    }
    puts("Çöp Sepeti'ne taşındı. Alan, sepet boşaltılınca açılabilir.");
    return YES;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        initPolicy();
        initUI();
        if (argc > 1 && (!strcmp(argv[1], "--help") || !strcmp(argv[1], "-h"))) { help(); return 0; }
        if (argc > 1 && !strcmp(argv[1], "--version")) { puts("disksift 0.1.0"); return 0; }
        int scanOnly = argc > 1 && !strcmp(argv[1], "scan");
        int arg = scanOnly ? 2 : 1;
        if (argc > arg+1 || (argc > arg && argv[arg][0] == '-')) {
            fprintf(stderr, "Geçersiz seçenek. disksift --help\n"); return 2;
        }
        NSString *input = argc > arg ? [[NSFileManager defaultManager] stringWithFileSystemRepresentation:argv[arg] length:strlen(argv[arg])] : homePath;
        if ([input isEqualToString:@"~"]) input = homePath;
        else if ([input hasPrefix:@"~/"]) input = [homePath stringByAppendingPathComponent:[input substringFromIndex:2]];
        NSString *path = input ? canonicalPath(input) : nil;
        if (!path) { fprintf(stderr, "Klasör bulunamadı veya yol okunamadı.\n"); return 1; }
        int interactive = !scanOnly && isatty(STDIN_FILENO) && isatty(STDOUT_FILENO);
        NSMutableArray<NSString *> *history = [NSMutableArray array];
        Listing listing = {0}; size_t page = 0;
        int error = scanDirectory(path, &listing);
        if (error) {
            fprintf(stderr, "Tarama başarısız: %s\n", strerror(error)); freeListing(&listing); return 1;
        }
        showListing(path, &listing, page, !interactive);
        if (!interactive) { freeListing(&listing); return 0; }
        for (;;) {
            @autoreleasepool {
                printf("\n[3 aç | i 3 bilgi | s 3 çöp | g geri | y yenile | n/p sayfa | q çık] > ");
                fflush(stdout);
                char *line = readLine(); if (!line) break;
                NSString *command = [[[NSString alloc] initWithUTF8String:line] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                free(line);
                if (!command) continue;
                if ([command isEqualToString:@"q"] || [command isEqualToString:@"cik"]) break;
                if ([command isEqualToString:@"n"] || [command isEqualToString:@"p"]) {
                    size_t pages = (listing.count+DS_PAGE_SIZE-1)/DS_PAGE_SIZE;
                    if ([command isEqualToString:@"n"] && page+1 < pages) page++;
                    if ([command isEqualToString:@"p"] && page) page--;
                    showListing(path, &listing, page, 0); continue;
                }
                NSString *next = nil;
                if ([command isEqualToString:@"g"] || [command isEqualToString:@"geri"]) {
                    if (!history.count) { puts("Geri dönülecek klasör yok."); continue; }
                    next = history.lastObject; [history removeLastObject];
                } else if ([command isEqualToString:@"y"] || [command isEqualToString:@"yenile"]) {
                    next = path;
                } else {
                    NSArray *tokens = [command componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                    NSMutableArray *words = [NSMutableArray array];
                    for (NSString *t in tokens) if (t.length) [words addObject:t];
                    if (words.count < 1 || words.count > 2) { puts("Komut anlaşılamadı."); continue; }
                    NSString *verb = words.count == 2 ? words[0] : @"";
                    NSString *number = words.lastObject;
                    NSScanner *scanner = [NSScanner scannerWithString:number]; NSInteger idx = 0;
                    if (![scanner scanInteger:&idx] || !scanner.isAtEnd || idx < 1 || (NSUInteger)idx > listing.count) {
                        puts("Geçerli bir öğe numarası yazın."); continue;
                    }
                    Entry *e = &listing.items[idx-1]; NSString *target = entryPath(path,e);
                    if ([verb isEqualToString:@"i"]) { showInfo(target,e); continue; }
                    if ([verb isEqualToString:@"s"]) {
                        if (!confirmAndTrash(target,e)) continue;
                        freeListing(&listing); page = 0;
                        error = scanDirectory(path, &listing);
                        if (error) { fprintf(stderr, "Tarama başarısız: %s\n", strerror(error)); break; }
                        showListing(path,&listing,page,0); continue;
                    }
                    if (verb.length) { puts("Komut anlaşılamadı."); continue; }
                    if (!S_ISDIR(e->st.st_mode)) { showInfo(target,e); continue; }
                    next = canonicalPath(target);
                    if (!next || ![next isEqualToString:target]) { puts("Yol değişmiş veya bağlantı içeriyor."); continue; }
                    [history addObject:path];
                }
                Listing fresh = {0};
                error = scanDirectory(next, &fresh);
                if (error) {
                    fprintf(stderr, "Tarama başarısız: %s\n", strerror(error));
                    freeListing(&fresh); continue;
                }
                freeListing(&listing); listing = fresh; path = next; page = 0;
                showListing(path,&listing,page,0);
            }
        }
        freeListing(&listing);
    }
    return 0;
}
