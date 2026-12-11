// OLConstants.mm

#import "OLConstants.h"
#import <sys/utsname.h>
#import <unistd.h>

// Darwin notification names live in OLNotifications.mm — they are shared with
// the companion app and must have exactly one definition.

static NSString *gPrefix = nil;

NSString *OLJailbreakPrefix(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        // Ordered by likelihood; the first existing candidate wins.
        NSArray<NSString *> *candidates = @[
            @"/var/jb",
            @"/var/LIB",
            @"/opt/jailbreak",
        ];
        for (NSString *c in candidates) {
            BOOL isDir = NO;
            if ([fm fileExistsAtPath:c isDirectory:&isDir] && isDir) {
                gPrefix = c;
                return;
            }
        }
        gPrefix = @""; // non-rootless fallback
    });
    return gPrefix;
}

NSString *OLResourceRoot(void) {
    static NSString *path = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *p = [OLJailbreakPrefix() stringByAppendingPathComponent:@"Library/OriginLiquid"];
        NSFileManager *fm = [NSFileManager defaultManager];
        if ([fm fileExistsAtPath:p]) {
            path = p;
        } else {
            // Fall back to the bundle that contains the running binary.
            path = [[NSBundle mainBundle] resourcePath] ?: @"/var/mobile/Library/OriginLiquid";
        }
    });
    return path;
}

NSString *OLDataRoot(void) {
    return @"/var/mobile/Library/OriginLiquid";
}

NSString *OLThemesDirectory(void) { return [OLDataRoot() stringByAppendingPathComponent:@"Themes"]; }
NSString *OLCacheDirectory(void)  { return [OLDataRoot() stringByAppendingPathComponent:@"Cache"]; }
NSString *OLLogsDirectory(void)   { return [OLDataRoot() stringByAppendingPathComponent:@"Logs"]; }
NSString *OLStateDirectory(void)  { return [OLDataRoot() stringByAppendingPathComponent:@"State"]; }
NSString *OLConfigurationPath(void) {
    return [OLDataRoot() stringByAppendingPathComponent:@"configuration.json"];
}

BOOL OLEnsureDataDirectories(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *dirs = @[OLDataRoot(), OLThemesDirectory(), OLCacheDirectory(),
                                  OLLogsDirectory(), OLStateDirectory()];
    for (NSString *d in dirs) {
        BOOL isDir = NO;
        if ([fm fileExistsAtPath:d isDirectory:&isDir]) {
            if (!isDir) return NO;
            continue;
        }
        NSError *err = nil;
        if (![fm createDirectoryAtPath:d withIntermediateDirectories:YES
                            attributes:nil error:&err]) {
            return NO;
        }
    }
    return YES;
}

BOOL OLIsSpringBoardProcess(void) {
    static BOOL isSB = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *exe = [[NSProcessInfo processInfo] processName];
        isSB = [exe isEqualToString:@"SpringBoard"];
    });
    return isSB;
}

NSString *OLDeviceIdentifier(void) {
    static NSString *ident = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        struct utsname u;
        if (uname(&u) == 0) {
            ident = [NSString stringWithUTF8String:u.machine] ?: @"unknown";
        } else {
            ident = @"unknown";
        }
    });
    return ident;
}

NSString *OLSystemVersionString(void) {
    return [[NSProcessInfo processInfo] operatingSystemVersionString] ?: @"unknown";
}
