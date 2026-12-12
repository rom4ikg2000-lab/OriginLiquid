// OLProjectStore.mm

#import "OLProjectStore.h"
#import "OLConstants.h"
#import "OLNotifications.h"
#import "OLZip.h"
#import "OLLogger.h"
#import <UIKit/UIKit.h>
#import <notify.h>

// Import limits: a theme is a wallpaper + mask + thumbnail, never a payload.
static const NSUInteger kMaxImportBytes = 64 * 1024 * 1024;
static const NSUInteger kMaxWallpaperBytes = 32 * 1024 * 1024;

@implementation OLProjectStore

+ (instancetype)sharedStore {
    static OLProjectStore *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [OLProjectStore new]; });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        OLEnsureDataDirectories();
    }
    return self;
}

- (NSString *)directoryForProject:(OLProject *)project {
    return [OLThemesDirectory() stringByAppendingPathComponent:project.identifier];
}

#pragma mark - Listing

- (NSArray<OLProject *> *)allProjects {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *dirs = [fm contentsOfDirectoryAtPath:OLThemesDirectory() error:nil];
    NSMutableArray<OLProject *> *out = [NSMutableArray array];

    for (NSString *dir in dirs) {
        NSString *manifestPath = [[OLThemesDirectory() stringByAppendingPathComponent:dir]
                                  stringByAppendingPathComponent:@"manifest.json"];
        NSData *data = [NSData dataWithContentsOfFile:manifestPath];
        if (!data) continue;
        NSDictionary *m = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![m isKindOfClass:[NSDictionary class]]) continue;

        OLProject *p = [[OLProject alloc] initWithManifest:m];
        if (p.identifier.length == 0) p.identifier = dir;
        NSString *base = [OLThemesDirectory() stringByAppendingPathComponent:p.identifier];

        NSString *wf = m[@"wallpaperFile"];
        if ([wf isKindOfClass:[NSString class]] && wf.length) {
            p.wallpaperPath = [base stringByAppendingPathComponent:wf.lastPathComponent];
        }
        NSString *mf = m[@"maskFile"];
        if ([mf isKindOfClass:[NSString class]] && mf.length) {
            p.maskPath = [base stringByAppendingPathComponent:mf.lastPathComponent];
        }
        NSString *tf = m[@"thumbnailFile"];
        if ([tf isKindOfClass:[NSString class]] && tf.length) {
            p.thumbnailPath = [base stringByAppendingPathComponent:tf.lastPathComponent];
        }
        [out addObject:p];
    }

    [out sortUsingComparator:^NSComparisonResult(OLProject *a, OLProject *b) {
        return [b.updatedAt compare:a.updatedAt];
    }];
    return out;
}

- (nullable OLProject *)projectWithIdentifier:(NSString *)identifier {
    for (OLProject *p in [self allProjects]) {
        if ([p.identifier isEqualToString:identifier]) return p;
    }
    return nil;
}

#pragma mark - CRUD

- (OLProject *)createProjectWithName:(NSString *)name {
    OLProject *p = [OLProject defaultProject];
    p.name = name.length ? name : @"New Theme";
    NSString *dir = [self directoryForProject:p];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                             withIntermediateDirectories:YES
                                              attributes:nil error:nil];
    [self saveProject:p error:nil];
    return p;
}

- (BOOL)saveProject:(OLProject *)project error:(NSError **)error {
    [project sanitize];
    NSString *dir = [self directoryForProject:project];
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:error]) {
        return NO;
    }

    project.updatedAt = [NSDate date];
    NSData *manifest = [NSJSONSerialization dataWithJSONObject:[project manifestDictionary]
                                                       options:NSJSONWritingPrettyPrinted
                                                         error:error];
    if (!manifest) return NO;

    NSString *manifestPath = [dir stringByAppendingPathComponent:@"manifest.json"];
    if (![manifest writeToFile:manifestPath options:NSDataWritingAtomic error:error]) {
        return NO;
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:OLThemeStoreDidChangeNotification
                                                        object:self];
    return YES;
}

- (BOOL)deleteProject:(OLProject *)project error:(NSError **)error {
    NSString *identifier = project.identifier ?: @"";
    // hasPrefix: is not a containment check: "Themes_evil" also has the
    // prefix "Themes". Require a single safe path component whose parent is
    // exactly the canonical Themes directory.
    BOOL safeIdentifier = identifier.length > 0 &&
        ![identifier isEqualToString:@"."] && ![identifier isEqualToString:@".."] &&
        [identifier rangeOfString:@"/"].location == NSNotFound &&
        [identifier rangeOfString:@"\\"].location == NSNotFound;
    NSString *themes = [OLThemesDirectory() stringByStandardizingPath];
    NSString *dir = [[self directoryForProject:project] stringByStandardizingPath];
    NSString *parent = [dir stringByDeletingLastPathComponent];
    if (!safeIdentifier || ![parent isEqualToString:themes]) {
        if (error) {
            *error = [NSError errorWithDomain:@"OLProjectStore" code:1
                                    userInfo:@{NSLocalizedDescriptionKey: @"refusing to delete outside Themes"}];
        }
        return NO;
    }
    BOOL ok = [[NSFileManager defaultManager] removeItemAtPath:dir error:error];
    if (ok) {
        [[NSNotificationCenter defaultCenter] postNotificationName:OLThemeStoreDidChangeNotification
                                                            object:self];
    }
    return ok;
}

- (nullable OLProject *)duplicateProject:(OLProject *)project error:(NSError **)error {
    OLProject *copy = [[OLProject alloc] initWithManifest:[project manifestDictionary]];
    copy.identifier = [[NSUUID UUID] UUIDString];
    copy.name = [NSString stringWithFormat:@"%@ Copy", project.name];
    copy.createdAt = [NSDate date];
    copy.updatedAt = copy.createdAt;

    NSString *srcDir = [self directoryForProject:project];
    NSString *dstDir = [self directoryForProject:copy];
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm createDirectoryAtPath:dstDir withIntermediateDirectories:YES attributes:nil error:error]) {
        return nil;
    }
    for (NSString *file in @[@"wallpaper.jpg", @"wallpaper.png", @"wallpaper.heic",
                             @"mask.png", @"thumbnail.jpg"]) {
        NSString *s = [srcDir stringByAppendingPathComponent:file];
        if (![fm fileExistsAtPath:s]) continue;
        NSString *d = [dstDir stringByAppendingPathComponent:file];
        if (![fm copyItemAtPath:s toPath:d error:error]) return nil;
    }
    copy.wallpaperPath = project.wallpaperPath.length
        ? [dstDir stringByAppendingPathComponent:project.wallpaperPath.lastPathComponent] : nil;
    copy.maskPath = project.maskPath ? [dstDir stringByAppendingPathComponent:project.maskPath.lastPathComponent] : nil;
    copy.thumbnailPath = project.thumbnailPath ? [dstDir stringByAppendingPathComponent:project.thumbnailPath.lastPathComponent] : nil;

    if (![self saveProject:copy error:error]) return nil;
    return copy;
}

#pragma mark - Active theme

- (NSString *)activeStatePath {
    return [OLStateDirectory() stringByAppendingPathComponent:@"active.json"];
}

- (nullable OLProject *)activeProject {
    NSData *data = [NSData dataWithContentsOfFile:[self activeStatePath]];
    if (!data) return nil;
    id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    // A truncated or hand-edited active.json can decode to an array. Sending
    // objectForKeyedSubscript: to an NSArray throws and would take down the
    // process that is trying to attach the layer.
    if (![root isKindOfClass:[NSDictionary class]]) return nil;
    NSDictionary *d = root;
    NSString *ident = d[@"identifier"];
    if (![ident isKindOfClass:[NSString class]]) return nil;
    OLProject *p = [self projectWithIdentifier:ident];
    // A theme that was deleted must not leave SpringBoard pointing at nothing.
    return p;
}

- (BOOL)setActiveProject:(nullable OLProject *)project error:(NSError **)error {
    OLEnsureDataDirectories();
    NSDictionary *d = @{ @"identifier": project.identifier ?: @"" };
    NSData *data = [NSJSONSerialization dataWithJSONObject:d options:0 error:error];
    if (!data) return NO;
    BOOL ok = [data writeToFile:[self activeStatePath] options:NSDataWritingAtomic error:error];
    if (ok) {
        notify_post(OLThemeAppliedDarwinNotification.UTF8String);
    }
    return ok;
}

#pragma mark - Import / Export

- (nullable NSData *)exportArchiveForProject:(OLProject *)project error:(NSError **)error {
    NSString *dir = [self directoryForProject:project];
    NSMutableDictionary<NSString *, NSData *> *entries = [NSMutableDictionary dictionary];

    NSData *manifest = [NSJSONSerialization dataWithJSONObject:[project manifestDictionary]
                                                       options:NSJSONWritingPrettyPrinted
                                                         error:error];
    if (!manifest) return nil;
    entries[@"manifest.json"] = manifest;

    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *files = @[@"wallpaper.jpg", @"wallpaper.png", @"wallpaper.heic", @"mask.png", @"thumbnail.jpg"];
    for (NSString *f in files) {
        NSString *path = [dir stringByAppendingPathComponent:f];
        NSData *data = [NSData dataWithContentsOfFile:path];
        if (data) entries[f] = data;
    }
    if (!entries[@"wallpaper.jpg"] && !entries[@"wallpaper.png"] && !entries[@"wallpaper.heic"]) {
        if (error) {
            *error = [NSError errorWithDomain:@"OLProjectStore" code:2
                                    userInfo:@{NSLocalizedDescriptionKey: @"theme has no wallpaper"}];
        }
        return nil;
    }
    (void)fm;
    return [OLZip archiveWithEntries:entries];
}

- (nullable OLProject *)importArchiveData:(NSData *)data error:(NSError **)error {
    if (data.length == 0 || data.length > kMaxImportBytes) {
        if (error) {
            *error = [NSError errorWithDomain:@"OLProjectStore" code:3
                                    userInfo:@{NSLocalizedDescriptionKey: @"archive size is invalid"}];
        }
        return nil;
    }

    NSDictionary<NSString *, NSData *> *entries =
        [OLZip unarchive:data maxTotalBytes:kMaxImportBytes error:error];
    if (!entries) return nil;

    NSData *manifestData = entries[@"manifest.json"];
    if (!manifestData) {
        if (error) {
            *error = [NSError errorWithDomain:@"OLProjectStore" code:4
                                    userInfo:@{NSLocalizedDescriptionKey: @"manifest.json missing"}];
        }
        return nil;
    }
    NSDictionary *m = [NSJSONSerialization JSONObjectWithData:manifestData options:0 error:error];
    if (![m isKindOfClass:[NSDictionary class]]) return nil;

    OLProject *p = [[OLProject alloc] initWithManifest:m];
    if (p.formatVersion > OL_PROJECT_FORMAT_VERSION) {
        if (error) {
            *error = [NSError errorWithDomain:@"OLProjectStore" code:5
                                    userInfo:@{NSLocalizedDescriptionKey:
                                                   @"theme was created by a newer OriginLiquid version"}];
        }
        return nil;
    }

    // New identity: importing the same theme twice must not overwrite it.
    p.identifier = [[NSUUID UUID] UUIDString];
    p.createdAt = [NSDate date];

    NSString *dir = [self directoryForProject:p];
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:error]) {
        return nil;
    }

    NSString *wallpaperName = nil;
    for (NSString *candidate in @[@"wallpaper.jpg", @"wallpaper.png", @"wallpaper.heic"]) {
        NSData *d = entries[candidate];
        if (!d) continue;
        if (d.length > kMaxWallpaperBytes) {
            if (error) {
                *error = [NSError errorWithDomain:@"OLProjectStore" code:6
                                        userInfo:@{NSLocalizedDescriptionKey: @"wallpaper too large"}];
            }
            return nil;
        }
        if (![d writeToFile:[dir stringByAppendingPathComponent:candidate] atomically:YES]) {
            return nil;
        }
        wallpaperName = candidate;
        break;
    }
    if (!wallpaperName) {
        if (error) {
            *error = [NSError errorWithDomain:@"OLProjectStore" code:7
                                    userInfo:@{NSLocalizedDescriptionKey: @"archive contains no wallpaper"}];
        }
        return nil;
    }
    p.wallpaperPath = [dir stringByAppendingPathComponent:wallpaperName];

    if (entries[@"mask.png"]) {
        NSString *maskPath = [dir stringByAppendingPathComponent:@"mask.png"];
        [entries[@"mask.png"] writeToFile:maskPath atomically:YES];
        p.maskPath = maskPath;
    }
    if (entries[@"thumbnail.jpg"]) {
        NSString *thumbPath = [dir stringByAppendingPathComponent:@"thumbnail.jpg"];
        [entries[@"thumbnail.jpg"] writeToFile:thumbPath atomically:YES];
        p.thumbnailPath = thumbPath;
    }

    // Verify the wallpaper actually decodes; a corrupt image must not reach
    // the renderer.
    UIImage *img = [UIImage imageWithContentsOfFile:p.wallpaperPath];
    if (!img) {
        [fm removeItemAtPath:dir error:nil];
        if (error) {
            *error = [NSError errorWithDomain:@"OLProjectStore" code:8
                                    userInfo:@{NSLocalizedDescriptionKey: @"wallpaper is not a decodable image"}];
        }
        return nil;
    }
    p.imageSize = img.size;

    if (![self saveProject:p error:error]) return nil;
    OLLogInfo(@"imported theme '%@'", p.name);
    return p;
}

@end
