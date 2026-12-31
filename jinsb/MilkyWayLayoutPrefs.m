#import <Foundation/Foundation.h>
#include <sys/stat.h>

static BOOL sameScalePreferencesFile(const struct stat *previous, const struct stat *current) {
    return previous->st_dev == current->st_dev && previous->st_ino == current->st_ino &&
        previous->st_size == current->st_size &&
        previous->st_mtimespec.tv_sec == current->st_mtimespec.tv_sec &&
        previous->st_mtimespec.tv_nsec == current->st_mtimespec.tv_nsec &&
        previous->st_ctimespec.tv_sec == current->st_ctimespec.tv_sec &&
        previous->st_ctimespec.tv_nsec == current->st_ctimespec.tv_nsec;
}

// MilkyWay lays out its window on each resize update. Parse scale settings only after the file changes.
NSDictionary *jinsb_mw_scale_preferences(NSString *path) {
    static NSObject *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSObject new]; });
    static NSString *cachedPath;
    static NSDictionary *cachedPreferences;
    static struct stat cachedFile;

    @synchronized (lock) {
        struct stat currentFile;
        if (!path.length || stat(path.fileSystemRepresentation, &currentFile) != 0) {
            cachedPath = nil;
            cachedPreferences = nil;
            return nil;
        }
        if (cachedPreferences && [cachedPath isEqualToString:path] && sameScalePreferencesFile(&cachedFile, &currentFile)) {
            return cachedPreferences;
        }

        NSURL *url = [NSURL fileURLWithPath:path];
        cachedPreferences = [[NSDictionary alloc] initWithContentsOfURL:url error:NULL];
        cachedPath = [path copy];
        cachedFile = currentFile;
        return cachedPreferences;
    }
}
