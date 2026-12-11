// OLCompatibility.mm

#import "OLCompatibility.h"
#import "OLConstants.h"
#import "OLLogger.h"
#import <objc/runtime.h>
#import <Metal/Metal.h>
#import <dlfcn.h>
#import <sys/sysctl.h>
#import <mach-o/arch.h>

@implementation OLCompatibility

// Highest supported Apple GPU family, or 0 when unknown. The raw numeric values
// are used instead of the MTLGPUFamilyAppleN enum names so the file still
// compiles against SDKs that predate the newer members.
static NSInteger OLAppleGPUFamily(id<MTLDevice> device) {
    for (NSInteger f = 9; f >= 1; f--) {
        if ([device supportsFamily:(MTLGPUFamily)(1000 + f)]) return f;
    }
    return 0;
}

+ (id<MTLDevice>)defaultDeviceWithMethod:(NSString **)how {
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    if (device) {
        if (how) *how = @"MTLCreateSystemDefaultDevice";
        return device;
    }

    // MTLCopyAllDevices() is the documented fallback on macOS and is exported by
    // Metal on iOS as well, but the header guards it per-platform. Resolve it at
    // runtime so a platform where it is absent degrades instead of failing to
    // link.
    typedef CFArrayRef (*OLCopyAllDevicesFn)(void);
    OLCopyAllDevicesFn copyAll = (OLCopyAllDevicesFn)dlsym(RTLD_DEFAULT, "MTLCopyAllDevices");
    if (copyAll) {
        CFArrayRef cf = copyAll();
        NSArray *all = cf ? CFBridgingRelease(cf) : nil;
        if ([all isKindOfClass:[NSArray class]] && all.count > 0) {
            if (how) {
                *how = [NSString stringWithFormat:@"MTLCopyAllDevices (1 of %lu)",
                                                  (unsigned long)all.count];
            }
            return (id<MTLDevice>)all.firstObject;
        }
        if (how) *how = @"MTLCopyAllDevices (empty)";
        return nil;
    }

    if (how) *how = @"no device and no MTLCopyAllDevices symbol";
    return nil;
}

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

    // Report how the GPU was obtained, not just whether it was: on this device
    // the default entry point returned nil while the hardware was fine, and a
    // bare "metal: 0" would have hidden the fallback that actually worked.
    NSString *how = nil;
    id<MTLDevice> device = [self defaultDeviceWithMethod:&how];
    [s appendFormat:@"metal: %d (%@)\n", device != nil, how ?: @"?"];
    if (device) {
        [s appendFormat:@"gpu: %@\n", device.name ?: @"?"];
        [s appendFormat:@"gpu family: apple%ld\n", (long)OLAppleGPUFamily(device)];
        [s appendFormat:@"low power: %d\n", device.isLowPower];
    }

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
