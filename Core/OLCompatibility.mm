// OLCompatibility.mm

#import "OLCompatibility.h"
#import "OLConstants.h"
#import "OLLogger.h"
#import <objc/runtime.h>
#import <Metal/Metal.h>
#import <sys/sysctl.h>
#import <mach-o/arch.h>

@implementation OLCompatibility

+ (BOOL)classExists:(NSString *)className {
    if (className.length == 0) return NO;
    return objc_getClass(className.UTF8String) != NULL;
}

+ (BOOL)selector:(SEL)selector existsInClass:(NSString *)className {
    if (!selector || className.length == 0) return NO;
    Class cls = objc_getClass(className.UTF8String);
    if (!cls) return NO;
    return class_respondsToSelector(cls, selector);
}

+ (BOOL)selectorName:(NSString *)selectorName existsInClass:(NSString *)className {
    return [self selector:NSSelectorFromString(selectorName) existsInClass:className];
}

+ (BOOL)isSupportedOS {
    NSOperatingSystemVersion v = [[NSProcessInfo processInfo] operatingSystemVersion];
    return (v.majorVersion >= 16 && v.majorVersion <= 17);
}

+ (BOOL)isSupportedArchitecture {
    const NXArchInfo *info = NXGetLocalArchInfo();
    if (!info) return NO;
    return (info->cputype == CPU_TYPE_ARM64);
}

+ (NSString *)summary {
    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@"OriginLiquid %@\n", OL_VERSION_STRING];
    [s appendFormat:@"device: %@\n", OLDeviceIdentifier()];
    [s appendFormat:@"system: %@\n", OLSystemVersionString()];
    [s appendFormat:@"supported OS: %d\n", [self isSupportedOS]];
    [s appendFormat:@"arm64: %d\n", [self isSupportedArchitecture]];
    [s appendFormat:@"process: %@\n", OLIsSpringBoardProcess() ? @"SpringBoard" : @"app"];
    [s appendFormat:@"prefix: %@\n", OLJailbreakPrefix().length ? OLJailbreakPrefix() : @"(none)"];
    [s appendFormat:@"metal: %d\n", MTLCreateSystemDefaultDevice() != nil];

    // Report, never assume: these are the containers the lock screen adapter
    // looks for. "absent" simply means the adapter stays inactive.
    NSArray *candidates = @[@"CSCoverSheetViewController", @"CSWallpaperView",
                            @"PBUIWallpaperView", @"SBWallpaperEffectView",
                            @"PLWallpaperView", @"SBLockScreenManager"];
    for (NSString *c in candidates) {
        [s appendFormat:@"class %@: %@\n", c, [self classExists:c] ? @"present" : @"absent"];
    }
    return s;
}

@end
