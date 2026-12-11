// OLCompatibility.mm

#import "OLCompatibility.h"
#import "OLConstants.h"
#import "OLLogger.h"
#import <objc/runtime.h>
#import <Metal/Metal.h>
#import <dlfcn.h>
#import <IOKit/IOKitLib.h>
#import <unistd.h>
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

// Code-signing flags of the current process, read through csops(). This is the
// one property that still differs between SpringBoard (which gets a GPU) and
// the companion app (which does not) now that both are proven unsandboxed.
// Resolved with dlsym because csops is not declared in the public SDK headers.
static uint32_t OLCodeSignFlags(void) {
    typedef int (*OLCsopsFn)(pid_t, unsigned int, void *, size_t);
    static OLCsopsFn csopsFn = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        csopsFn = (OLCsopsFn)dlsym(RTLD_DEFAULT, "csops");
    });
    if (!csopsFn) return 0;

    uint32_t flags = 0;
    if (csopsFn(getpid(), 0 /* CS_OPS_STATUS */, &flags, sizeof(flags)) != 0) return 0;
    return flags;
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

// Walks IOKit for the GPU driver service and reports what this process can see.
//
// The first version matched only "IOAccelerator" and returned 0 in SpringBoard
// as well - where Metal demonstrably works - because IOServiceMatching compares
// class names exactly and does not match subclasses. On iOS the concrete driver
// class is AGXAccelerator, so every plausible name is tried and each count is
// logged. A name that returns 0 everywhere is noise; a name that returns >0 in
// one process and 0 in another is the answer.
static void OLProbeIOAccelerator(NSString *context) {
    static const char *kNames[] = {"AGXAccelerator", "IOAccelerator", "IOGPU", "IOGPUDevice"};

    for (size_t i = 0; i < sizeof(kNames) / sizeof(kNames[0]); i++) {
        io_iterator_t iterator = 0;
        CFMutableDictionaryRef match = IOServiceMatching(kNames[i]);
        if (!match) {
            OLLogInfo(@"io probe (%@): %s -> no such class", context, kNames[i]);
            continue;
        }

        // MACH_PORT_NULL rather than kIOMainPortDefault: the latter only exists
        // in newer SDKs, and 0 is the same value on every iOS version we target.
        kern_return_t kr = IOServiceGetMatchingServices(MACH_PORT_NULL, match, &iterator);
        if (kr != KERN_SUCCESS) {
            OLLogError(@"io probe (%@): %s kr=0x%x", context, kNames[i], kr);
            continue;
        }

        int count = 0;
        io_object_t first = 0;
        io_object_t service = 0;
        while ((service = IOIteratorNext(iterator)) != 0) {
            if (first == 0) first = service;
            else IOObjectRelease(service);
            count++;
        }
        IOObjectRelease(iterator);

        OLLogInfo(@"io probe (%@): %s -> %d service(s)", context, kNames[i], count);

        if (first == 0) continue;

        io_name_t className = {0};
        if (IOObjectGetClass(first, className) == KERN_SUCCESS) {
            OLLogInfo(@"io probe (%@): %s first class %s", context, kNames[i], className);
        }

        // Type 0 is not the user client type Metal uses, so a failure here is
        // not proof of anything by itself - but the error code separates "not
        // permitted" from "no such type", and that distinction is the point.
        io_connect_t connection = 0;
        kern_return_t openKR = IOServiceOpen(first, mach_task_self(), 0, &connection);
        OLLogInfo(@"io probe (%@): %s IOServiceOpen(type 0) kr=0x%x%s", context, kNames[i],
                  openKR, openKR == KERN_SUCCESS ? " (opened)" : "");
        if (openKR == KERN_SUCCESS) IOServiceClose(connection);

        IOObjectRelease(first);
    }
}

+ (void)logGPUProbeOnce:(NSString *)context {
    static NSMutableSet<NSString *> *seen = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ seen = [NSMutableSet set]; });

    @synchronized (seen) {
        if ([seen containsObject:context]) return;
        [seen addObject:context];
    }

    OLLogInfo(@"gpu probe (%@): uid=%d bundle=%@", context, (int)getuid(),
              [NSBundle mainBundle].bundlePath ?: @"?");

    void *handle = dlopen("/System/Library/Frameworks/Metal.framework/Metal", RTLD_NOW);
    if (handle) {
        OLLogInfo(@"gpu probe (%@): dlopen Metal ok", context);
        dlclose(handle);
    } else {
        const char *err = dlerror();
        OLLogError(@"gpu probe (%@): dlopen Metal failed: %s", context, err ? err : "?");
    }

    void *copyAll = dlsym(RTLD_DEFAULT, "MTLCopyAllDevices");
    OLLogInfo(@"gpu probe (%@): MTLCopyAllDevices %@", context, copyAll ? @"present" : @"absent");

    // Whether the process is actually sandboxed. A containerised app reports a
    // container id and cannot list /var/mobile/Library/Preferences; an
    // unsandboxed one lists it. This is the difference that decides whether the
    // GPU's IOKit user client is reachable.
    const char *containerID = getenv("APP_SANDBOX_CONTAINER_ID");
    const char *home = getenv("HOME");
    OLLogInfo(@"gpu probe (%@): HOME=%s container=%s", context,
              home ? home : "?", containerID ? containerID : "(none)");
    NSArray *prefs = [[NSFileManager defaultManager]
                         contentsOfDirectoryAtPath:@"/var/mobile/Library/Preferences"
                                             error:NULL];
    OLLogInfo(@"gpu probe (%@): /var/mobile/Library/Preferences -> %@", context,
              prefs ? [NSString stringWithFormat:@"%lu entries (readable)",
                                                 (unsigned long)prefs.count]
                    : @"DENIED (sandboxed)");

    // Signature status. 0x1 CS_VALID, 0x04000000 CS_PLATFORM_BINARY,
    // 0x20000000 CS_SIGNED, 0x10000000 CS_DEBUGGED, 0x00000100 CS_HARD.
    uint32_t cs = OLCodeSignFlags();
    OLLogInfo(@"gpu probe (%@): codesign 0x%08x valid=%d platform=%d signed=%d hard=%d",
              context, cs, !!(cs & 0x00000001), !!(cs & 0x04000000),
              !!(cs & 0x20000000), !!(cs & 0x00000100));
    OLLogInfo(@"gpu probe (%@): MTLCreateSystemDefaultDevice -> %p", context,
              dlsym(RTLD_DEFAULT, "MTLCreateSystemDefaultDevice"));

    OLProbeIOAccelerator(context);

    NSString *how = nil;
    id<MTLDevice> device = [self defaultDeviceWithMethod:&how];
    if (device) {
        OLLogInfo(@"gpu probe (%@): device ok via %@ - %@ (apple%ld)", context, how,
                  device.name ?: @"?", (long)OLAppleGPUFamily(device));
        return;
    }

    OLLogError(@"gpu probe (%@): device nil (%@)", context, how ?: @"?");

    // A nil device at launch can be a race with the GPU service rather than a
    // permanent failure. Re-probe twice, asynchronously, so the log answers
    // "broken forever" versus "late" without blocking anyone.
    for (NSNumber *delay in @[@1.0, @3.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            NSString *lateHow = nil;
            id<MTLDevice> late = [OLCompatibility defaultDeviceWithMethod:&lateHow];
            if (late) {
                OLLogInfo(@"gpu probe (%@) +%.0fs: device ok via %@ - %@ (apple%ld)",
                          context, delay.doubleValue, lateHow, late.name ?: @"?",
                          (long)OLAppleGPUFamily(late));
            } else {
                OLLogError(@"gpu probe (%@) +%.0fs: still nil (%@)",
                           context, delay.doubleValue, lateHow ?: @"?");
            }
        });
    }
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
    OLProbeIOAccelerator(@"summary");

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
