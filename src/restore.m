#import "restore.h"
#import "common.h"
#include <sys/stat.h>
#include <errno.h>

@implementation DSRestoreRecord {
    NSURL *_trashURL;
    dev_t _device;
    ino_t _inode;
    BOOL _valid;
}
- (instancetype)initWithOriginalPath:(NSString *)path trashURL:(NSURL *)url {
    self = [super init];
    if (self) {
        _originalPath = [path copy];
        _trashURL = [url copy];
        struct stat st;
        _valid = url.isFileURL && !lstat(url.fileSystemRepresentation, &st);
        if (_valid) { _device = st.st_dev; _inode = st.st_ino; }
    }
    return self;
}
- (BOOL)restore:(NSString **)errorMessage {
    if (!_valid) { *errorMessage = @"Çöp Sepeti kaydı doğrulanamadı."; return NO; }
    NSString *parent = _originalPath.stringByDeletingLastPathComponent;
    if (![canonicalPath(parent) isEqualToString:parent]) {
        *errorMessage = @"Hedef klasör değişmiş veya bulunamıyor."; return NO;
    }
    struct stat st;
    if (lstat(_trashURL.fileSystemRepresentation, &st) || st.st_dev != _device || st.st_ino != _inode) {
        *errorMessage = @"Çöp Sepeti öğesi değişmiş veya bulunamıyor."; return NO;
    }
    if (!lstat(_originalPath.fileSystemRepresentation, &st) || errno != ENOENT) {
        *errorMessage = @"Hedef zaten var veya doğrulanamadı."; return NO;
    }
    NSError *error = nil;
    BOOL ok = [[NSFileManager defaultManager] moveItemAtURL:_trashURL
                                                    toURL:[NSURL fileURLWithPath:_originalPath]
                                                    error:&error];
    if (ok) _valid = NO;
    else *errorMessage = error.localizedDescription ?: @"Geri yükleme başarısız.";
    return ok;
}
@end
