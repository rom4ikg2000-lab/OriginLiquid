// OLConfiguration.mm

#import "OLConfiguration.h"
#import "OLConstants.h"
#import "OLNotifications.h"
#import "OLLogger.h"
#import <notify.h>

static NSString *const kVersionKey = @"formatVersion";

@implementation OLConfiguration {
    NSLock *_lock;
}

+ (instancetype)sharedConfiguration {
    static OLConfiguration *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[OLConfiguration alloc] init];
        [shared resetToDefaults];
        [shared reload];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _lock = [NSLock new];
        [self resetToDefaults];
    }
    return self;
}

- (void)resetToDefaults {
    [_lock lock];
    _enabled = YES;
    _lockScreenEnabled = YES;
    _homeScreenEnabled = NO;              // not implemented yet -> off
    _motionEnabled = YES;
    _touchEnabled = YES;
    _adaptiveFPSEnabled = YES;
    _idleFreezeEnabled = YES;
    _respectLowPowerMode = YES;
    _debugLogging = NO;
    _experimentalLockScreenIntegration = NO;  // opt-in only
    _profile = OLPerformanceProfileBalanced;
    _motionSensitivity = 1.0f;
    _effectIntensity = 0.92f;
    _refractionStrength = 1.0f;
    _physicsDamping = 1.0f;
    [_lock unlock];
}

#pragma mark - Persistence

- (NSDictionary *)dictionaryRepresentation {
    [_lock lock];
    NSDictionary *d = @{
        kVersionKey: @(OL_PROJECT_FORMAT_VERSION),
        @"enabled": @(_enabled),
        @"lockScreen": @(_lockScreenEnabled),
        @"homeScreen": @(_homeScreenEnabled),
        @"motion": @(_motionEnabled),
        @"touch": @(_touchEnabled),
        @"adaptiveFPS": @(_adaptiveFPSEnabled),
        @"idleFreeze": @(_idleFreezeEnabled),
        @"respectLowPower": @(_respectLowPowerMode),
        @"debugLogging": @(_debugLogging),
        @"experimentalLockScreen": @(_experimentalLockScreenIntegration),
        @"profile": @(_profile),
        @"motionSensitivity": @(_motionSensitivity),
        @"effectIntensity": @(_effectIntensity),
        @"refraction": @(_refractionStrength),
        @"damping": @(_physicsDamping),
    };
    [_lock unlock];
    return d;
}

- (BOOL)reload {
    _lastLoadWasCorrupt = NO;
    _lastLoadError = @"";

    if (!OLEnsureDataDirectories()) {
        _lastLoadError = @"data directory is not writable";
        OLLogError(@"config: %@", _lastLoadError);
        return NO;
    }

    NSData *data = [NSData dataWithContentsOfFile:OLConfigurationPath()];
    if (!data) {
        // First run: write defaults so both processes agree from the start.
        [self save];
        return NO;
    }

    NSError *jsonError = nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError];
    if (![obj isKindOfClass:[NSDictionary class]]) {
        [self quarantineCorruptFile];
        _lastLoadWasCorrupt = YES;
        _lastLoadError = jsonError.localizedDescription ?: @"root is not an object";
        OLLogWarn(@"config corrupt (%@), using defaults", _lastLoadError);
        [self resetToDefaults];
        [self save];
        return NO;
    }

    NSDictionary *d = (NSDictionary *)obj;
    NSInteger version = [d[kVersionKey] integerValue];
    if (version <= 0 || version > OL_PROJECT_FORMAT_VERSION) {
        [self quarantineCorruptFile];
        _lastLoadWasCorrupt = YES;
        _lastLoadError = [NSString stringWithFormat:@"unsupported format version %ld", (long)version];
        OLLogWarn(@"config: %@", _lastLoadError);
        [self resetToDefaults];
        [self save];
        return NO;
    }

    [_lock lock];
    _enabled = [self boolValue:d[@"enabled"] fallback:_enabled];
    _lockScreenEnabled = [self boolValue:d[@"lockScreen"] fallback:_lockScreenEnabled];
    _homeScreenEnabled = [self boolValue:d[@"homeScreen"] fallback:_homeScreenEnabled];
    _motionEnabled = [self boolValue:d[@"motion"] fallback:_motionEnabled];
    _touchEnabled = [self boolValue:d[@"touch"] fallback:_touchEnabled];
    _adaptiveFPSEnabled = [self boolValue:d[@"adaptiveFPS"] fallback:_adaptiveFPSEnabled];
    _idleFreezeEnabled = [self boolValue:d[@"idleFreeze"] fallback:_idleFreezeEnabled];
    _respectLowPowerMode = [self boolValue:d[@"respectLowPower"] fallback:_respectLowPowerMode];
    _debugLogging = [self boolValue:d[@"debugLogging"] fallback:_debugLogging];
    _experimentalLockScreenIntegration =
        [self boolValue:d[@"experimentalLockScreen"] fallback:_experimentalLockScreenIntegration];

    NSInteger p = [d[@"profile"] integerValue];
    _profile = (p >= 0 && p <= 3) ? (OLPerformanceProfile)p : OLPerformanceProfileBalanced;
    _motionSensitivity = [self clamped:[d[@"motionSensitivity"] floatValue] lo:0.2f hi:3.0f def:1.0f];
    _effectIntensity = [self clamped:[d[@"effectIntensity"] floatValue] lo:0.0f hi:1.0f def:0.92f];
    _refractionStrength = [self clamped:[d[@"refraction"] floatValue] lo:0.0f hi:2.0f def:1.0f];
    _physicsDamping = [self clamped:[d[@"damping"] floatValue] lo:0.2f hi:2.0f def:1.0f];
    [_lock unlock];

    OLLogSetEnabled(_debugLogging);
    return YES;
}

- (void)quarantineCorruptFile {
    NSString *path = OLConfigurationPath();
    NSString *bad = [path stringByAppendingString:@".corrupt"];
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:bad error:nil];
    [fm moveItemAtPath:path toPath:bad error:nil];
}

- (BOOL)save {
    NSDictionary *d = [self dictionaryRepresentation];
    NSError *err = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:d
                                                   options:NSJSONWritingPrettyPrinted
                                                     error:&err];
    if (!data) {
        OLLogError(@"config encode failed: %@", err.localizedDescription);
        return NO;
    }
    // Atomic write: temp file + rename, so a crash mid-write cannot leave a
    // half-written configuration behind.
    BOOL ok = [data writeToFile:OLConfigurationPath() options:NSDataWritingAtomic error:&err];
    if (!ok) {
        OLLogError(@"config write failed: %@", err.localizedDescription);
    }
    return ok;
}

- (void)postChangeNotification {
    notify_post(OLConfigChangedDarwinNotification.UTF8String);
    [[NSNotificationCenter defaultCenter] postNotificationName:OLConfigurationDidReloadNotification
                                                        object:self];
}

#pragma mark - Helpers

- (BOOL)boolValue:(id)v fallback:(BOOL)fb {
    if ([v isKindOfClass:[NSNumber class]]) return [v boolValue];
    return fb;
}

- (float)clamped:(float)v lo:(float)lo hi:(float)hi def:(float)def {
    if (!isfinite(v)) return def;
    return v < lo ? lo : (v > hi ? hi : v);
}

@end
