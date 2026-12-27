#import "ui.h"
#import "trash.h"
#import "restore.h"
#import "reclaim.h"
#import "localization.h"
#import "navigation.h"
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/statvfs.h>

static int writeJSONReport(NSString *path, Listing *listing) {
    NSMutableArray *items = [NSMutableArray arrayWithCapacity:listing->count];
    uint64_t returnedBytes = 0;
    for (size_t i = 0; i < listing->count; i++) {
        Entry *entry = &listing->items[i];
        NSString *itemPath = entryPath(path, entry);
        NSString *reason = nil;
        int kind = classify(itemPath, entry->usage, &reason);
        NSString *label = kind == 2 ? @"protected" : kind == 1 ? @"candidate" : @"caution";
        returnedBytes += entry->usage.bytes;
        [items addObject:@{
            @"name": nameString(entry->name),
            @"path": itemPath,
            @"type": S_ISDIR(entry->st.st_mode) ? @"directory" : S_ISREG(entry->st.st_mode) ? @"file" : S_ISLNK(entry->st.st_mode) ? @"symlink" : @"other",
            @"allocated_bytes": @(entry->usage.bytes),
            @"logical_bytes": @(entry->usage.logical),
            @"file_count": @(entry->usage.files),
            @"incomplete_sections": @(entry->usage.skipped),
            @"scan_complete": @(!(entry->usage.flags & INCOMPLETE)),
            @"classification": label,
            @"classification_reason": DSLocalize(reason) ?: @""
        }];
    }
    struct statvfs volume;
    NSNumber *available = nil;
    if (!statvfs(path.fileSystemRepresentation, &volume))
        available = @((uint64_t)volume.f_bavail * volume.f_frsize);
    NSMutableDictionary *report = [@{
        @"schema_version": @1,
        @"path": path,
        @"scope": @"direct_children_with_recursive_directory_sizes",
        @"total_direct_items": @(listing->totalItems),
        @"returned_items": @(listing->count),
        @"omitted_items": @(listing->totalItems - listing->count),
        @"measured_allocated_bytes": @(listing->totalBytes),
        @"omitted_allocated_bytes": @(listing->totalBytes >= returnedBytes ? listing->totalBytes - returnedBytes : 0),
        @"incomplete_sections": @(listing->skipped),
        @"scan_complete": @(listing->skipped == 0),
        @"size_semantics": @"allocated filesystem blocks; recursive for directories; does not guarantee reclaimable space",
        @"items": items
    } mutableCopy];
    if (available) report[@"volume_available_bytes"] = available;
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:report options:NSJSONWritingPrettyPrinted error:&error];
    if (!data) {
        fprintf(stderr, "Could not encode JSON report: %s\n", error.localizedDescription.UTF8String ?: "unknown error");
        return 1;
    }
    fwrite(data.bytes, 1, data.length, stdout);
    putchar('\n');
    return ferror(stdout) ? 1 : 0;
}

static BOOL confirmAndTrash(NSString *path, Entry *entry, NSMutableArray<DSRestoreRecord *> *undo) {
    NSString *reason = nil;
    if (classify(path, entry->usage, &reason) == 2) {
        printf(DSLocalizeUTF8("Taşıma engellendi: %s\n"), DSLocalize(reason).UTF8String); return NO;
    }
    showInfo(path, entry);
    printf(DSLocalizeUTF8("\nÇöp Sepeti'ne taşınacak: %s\n"), displayString(path).UTF8String);
    printf("%s", DSLocalizeUTF8("Devam etmek için COP yazın: ")); fflush(stdout);
    char *answer = readLine();
    BOOL confirmed = answer && (!strcmp(answer, "COP") || !strcmp(answer, "TRASH"));
    free(answer);
    if (!confirmed) { puts(DSLocalizeUTF8("İptal edildi.")); return NO; }
    NSURL *trashURL = nil;
    if (!trashEntry(path, entry, &trashURL, &reason)) {
        printf(DSLocalizeUTF8("Taşınamadı: %s\n"), DSLocalize(reason).UTF8String); return NO;
    }
    if (trashURL) [undo addObject:[[DSRestoreRecord alloc] initWithOriginalPath:path trashURL:trashURL]];
    puts(DSLocalizeUTF8("Çöp Sepeti'ne taşındı. Alan, sepet boşaltılınca açılabilir."));
    return YES;
}

static NSIndexSet *matchingEntries(NSString *path, Listing *listing, NSString *query, int filter) {
    NSMutableIndexSet *matches = [NSMutableIndexSet indexSet];
    for (size_t i = 0; i < listing->count; i++) {
        Entry *e = &listing->items[i];
        if (query.length && [nameString(e->name) rangeOfString:query options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location == NSNotFound) continue;
        if (filter >= 0 && classify(entryPath(path, e), e->usage, NULL) != filter) continue;
        [matches addIndex:i];
    }
    return matches;
}

static void displayCurrent(NSString *path, Listing *listing, size_t page, NSString *query, int filter) {
    if (query.length || filter >= 0)
        showFilteredListing(path, listing, matchingEntries(path, listing, query, filter), page);
    else showListing(path, listing, page, 0);
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        initPolicy();
        initUI();
        if (argc > 1 && (!strcmp(argv[1], "--help") || !strcmp(argv[1], "-h"))) { help(); return 0; }
        if (argc > 1 && !strcmp(argv[1], "--version")) { puts(DSLocalizeUTF8("disksift 0.2.0-dev")); return 0; }
        int scanOnly = argc > 1 && !strcmp(argv[1], "scan");
        int arg = scanOnly ? 2 : 1;
        BOOL jsonOutput = NO;
        const char *pathArg = NULL;
        if (scanOnly) {
            for (int i = arg; i < argc; i++) {
                if (!strcmp(argv[i], "--json")) jsonOutput = YES;
                else if (argv[i][0] == '-' || pathArg) {
                    fprintf(stderr, "%s", DSLocalizeUTF8("Geçersiz seçenek. disksift --help\n")); return 2;
                } else pathArg = argv[i];
            }
        } else {
            if (argc > arg+1 || (argc > arg && argv[arg][0] == '-')) {
                fprintf(stderr, "%s", DSLocalizeUTF8("Geçersiz seçenek. disksift --help\n")); return 2;
            }
            if (argc > arg) pathArg = argv[arg];
        }
        NSString *input = pathArg ? [[NSFileManager defaultManager] stringWithFileSystemRepresentation:pathArg length:strlen(pathArg)] : homePath;
        if ([input isEqualToString:@"~"]) input = homePath;
        else if ([input hasPrefix:@"~/"]) input = [homePath stringByAppendingPathComponent:[input substringFromIndex:2]];
        NSString *path = input ? canonicalPath(input) : nil;
        if (!path) { fprintf(stderr, "%s", DSLocalizeUTF8("Klasör bulunamadı veya yol okunamadı.\n")); return 1; }
        int interactive = !scanOnly && isatty(STDIN_FILENO) && isatty(STDOUT_FILENO);
        NSMutableArray<NSString *> *history = [NSMutableArray array];
        NSMutableArray<DSRestoreRecord *> *undo = [NSMutableArray array];
        Listing listing = {0}; size_t page = 0;
        NSString *query = @""; int filter = -1;
        NSUInteger selection = 0;
        int error = scanDirectory(path, &listing);
        if (error) {
            fprintf(stderr, DSLocalizeUTF8("Tarama başarısız: %s\n"), strerror(error)); freeListing(&listing); return 1;
        }
        setSelectedItem(interactive && listing.count ? 0 : NSNotFound);
        if (jsonOutput) {
            int result = writeJSONReport(path, &listing);
            freeListing(&listing);
            return result;
        }
        showListing(path, &listing, page, !interactive);
        if (!interactive) { freeListing(&listing); return 0; }
        for (;;) {
            @autoreleasepool {
                printf("%s", DSLocalizeUTF8("\n[3 aç | i 3 bilgi | s 3 çöp | / ara | f süz | g geri | y yenile | n/p sayfa | q çık] > "));
                fflush(stdout);
                char *line = readNavigationCommand(); if (!line) break;
                NSString *key = [NSString stringWithUTF8String:line];
                NSIndexSet *visible = matchingEntries(path, &listing, query, filter);
                if ([key isEqualToString:@"UP"] || [key isEqualToString:@"DOWN"]) {
                    if (visible.count) {
                        if ([key isEqualToString:@"UP"] && selection) selection--;
                        if ([key isEqualToString:@"DOWN"] && selection + 1 < visible.count) selection++;
                        if (selection >= visible.count) selection = visible.count - 1;
                        NSUInteger index = visible.firstIndex;
                        for (NSUInteger n = 0; n < selection; n++) index = [visible indexGreaterThanIndex:index];
                        setSelectedItem(index);
                        page = selection / DS_PAGE_SIZE;
                        displayCurrent(path, &listing, page, query, filter);
                    }
                    free(line); continue;
                }
                if (!*line && visible.count) {
                    NSUInteger index = visible.firstIndex;
                    if (selection >= visible.count) selection = 0;
                    for (NSUInteger n = 0; n < selection; n++) index = [visible indexGreaterThanIndex:index];
                    free(line);
                    NSString *number = [NSString stringWithFormat:@"%lu", (unsigned long)index + 1];
                    line = strdup(number.UTF8String);
                    if (!line) break;
                }
                NSString *command = [[[NSString alloc] initWithUTF8String:line] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                free(line);
                if (!command) continue;
                if ([command isEqualToString:@"q"] || [command isEqualToString:@"cik"]) break;
                if ([command isEqualToString:@"u"]) {
                    DSRestoreRecord *record = undo.lastObject;
                    if (!record) { puts(DSLocalizeUTF8("No items to restore in this session.")); continue; }
                    NSString *reason = nil;
                    if ([record restore:&reason]) {
                        [undo removeLastObject];
                        printf(DSLocalizeUTF8("Restored %s\n"), displayString(record.originalPath).UTF8String);
                        Listing refreshed = {0};
                        if (!scanDirectory(path, &refreshed)) {
                            freeListing(&listing); listing = refreshed;
                            page = 0; selection = 0;
                            setSelectedItem(matchingEntries(path, &listing, query, filter).firstIndex);
                            displayCurrent(path, &listing, page, query, filter);
                        } else freeListing(&refreshed);
                    } else printf(DSLocalizeUTF8("Restore failed: %s\n"), DSLocalize(reason).UTF8String);
                    continue;
                }
                if ([command isEqualToString:@"n"] || [command isEqualToString:@"p"]) {
                    size_t visible = (query.length || filter >= 0) ? matchingEntries(path, &listing, query, filter).count : listing.count;
                    size_t pages = (visible+DS_PAGE_SIZE-1)/DS_PAGE_SIZE;
                    if ([command isEqualToString:@"n"] && page+1 < pages) page++;
                    if ([command isEqualToString:@"p"] && page) page--;
                    if (visible) {
                        selection = page * DS_PAGE_SIZE;
                        NSIndexSet *indices = matchingEntries(path, &listing, query, filter);
                        NSUInteger index = indices.firstIndex;
                        for (NSUInteger n = 0; n < selection; n++) index = [indices indexGreaterThanIndex:index];
                        setSelectedItem(index);
                    }
                    displayCurrent(path, &listing, page, query, filter); continue;
                }
                if ([command isEqualToString:@"/"] || [command hasPrefix:@"/ "]) {
                    query = command.length > 1 ? [[command substringFromIndex:2] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] : @"";
                    page = 0; selection = 0; setSelectedItem(matchingEntries(path, &listing, query, filter).firstIndex); displayCurrent(path, &listing, page, query, filter); continue;
                }
                if ([command isEqualToString:@"f"] || [command hasPrefix:@"f "]) {
                    NSString *value = command.length > 1 ? [[command substringFromIndex:2] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].lowercaseString : @"";
                    if (!value.length || [value isEqualToString:@"temizle"] || [value isEqualToString:@"clear"]) filter = -1;
                    else if ([value isEqualToString:@"aday"] || [value isEqualToString:@"candidate"]) filter = 1;
                    else if ([value isEqualToString:@"dikkat"] || [value isEqualToString:@"caution"]) filter = 0;
                    else if ([value isEqualToString:@"korumali"] || [value isEqualToString:@"korumalı"] || [value isEqualToString:@"protected"]) filter = 2;
                    else { puts(DSLocalizeUTF8("Etiket aday, dikkat veya korumali olmalı.")); continue; }
                    page = 0; selection = 0; setSelectedItem(matchingEntries(path, &listing, query, filter).firstIndex); displayCurrent(path, &listing, page, query, filter); continue;
                }
                NSString *next = nil;
                if ([command isEqualToString:@"g"] || [command isEqualToString:@"geri"] || [command isEqualToString:@"b"]) {
                    if (!history.count) { puts(DSLocalizeUTF8("Geri dönülecek klasör yok.")); continue; }
                    next = history.lastObject; [history removeLastObject];
                } else if ([command isEqualToString:@"y"] || [command isEqualToString:@"yenile"] || [command isEqualToString:@"r"]) {
                    next = path;
                } else {
                    NSArray *tokens = [command componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                    NSMutableArray *words = [NSMutableArray array];
                    for (NSString *t in tokens) if (t.length) [words addObject:t];
                    if (words.count < 1 || words.count > 2) { puts(DSLocalizeUTF8("Komut anlaşılamadı.")); continue; }
                    NSString *verb = words.count == 2 ? words[0] : @"";
                    NSString *number = words.lastObject;
                    NSScanner *scanner = [NSScanner scannerWithString:number]; NSInteger idx = 0;
                    if (![scanner scanInteger:&idx] || !scanner.isAtEnd || idx < 1 || (NSUInteger)idx > listing.count) {
                        puts(DSLocalizeUTF8("Geçerli bir öğe numarası yazın.")); continue;
                    }
                    Entry *e = &listing.items[idx-1]; NSString *target = entryPath(path,e);
                    if ([verb isEqualToString:@"i"]) { showInfo(target,e); continue; }
                    if ([verb isEqualToString:@"e"]) {
                        ReclaimEstimate estimate;
                        if (!estimateReclaimable(target, &estimate)) { puts(DSLocalizeUTF8("Could not estimate private space.")); continue; }
                        printf(DSLocalizeUTF8("Estimated private file space %s\n"), formatBytes(estimate.privateBytes).UTF8String);
                        printf(DSLocalizeUTF8("Unavailable files %llu | Hard-linked files skipped %llu | Skipped sections %llu\n"),
                            (unsigned long long)estimate.unavailableFiles, (unsigned long long)estimate.hardLinkedFiles,
                            (unsigned long long)estimate.skippedDirectories);
                        puts(DSLocalizeUTF8("This estimate excludes directory metadata and may differ from space actually freed."));
                        continue;
                    }
                    if ([verb isEqualToString:@"s"] || [verb isEqualToString:@"t"]) {
                        if (!confirmAndTrash(target,e,undo)) continue;
                        freeListing(&listing); page = 0; selection = 0; setSelectedItem(NSNotFound);
                        error = scanDirectory(path, &listing);
                        if (error) { fprintf(stderr, DSLocalizeUTF8("Tarama başarısız: %s\n"), strerror(error)); break; }
                        setSelectedItem(matchingEntries(path, &listing, query, filter).firstIndex);
                        displayCurrent(path,&listing,page,query,filter); continue;
                    }
                    if (verb.length) { puts(DSLocalizeUTF8("Komut anlaşılamadı.")); continue; }
                    if (!S_ISDIR(e->st.st_mode)) { showInfo(target,e); continue; }
                    next = canonicalPath(target);
                    if (!next || ![next isEqualToString:target]) { puts(DSLocalizeUTF8("Yol değişmiş veya bağlantı içeriyor.")); continue; }
                    [history addObject:path];
                }
                Listing fresh = {0};
                error = scanDirectory(next, &fresh);
                if (error) {
                    fprintf(stderr, DSLocalizeUTF8("Tarama başarısız: %s\n"), strerror(error));
                    freeListing(&fresh); continue;
                }
                freeListing(&listing); listing = fresh;
                if (![path isEqualToString:next]) { query = @""; filter = -1; }
                path = next; page = 0; selection = 0; setSelectedItem(matchingEntries(path, &listing, query, filter).firstIndex);
                displayCurrent(path,&listing,page,query,filter);
            }
        }
        freeListing(&listing);
    }
    return 0;
}
