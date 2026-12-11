// OLConfiguration.mm
// CFPreferences-backed settings. The PreferenceBundle, SpringBoard and the
// app all read and write the same domain, so "apply settings" is instantaneous
// and cannot disagree between processes.

#import "OLConfiguration.h"
#import "OLConstants.h"
#import "OLNotifications.h"
#import "OLLogger.h"
#import <CoreFoundation/CoreFoundation.h>
#import <notify.h>

static NSString *const kOLDomain = @"com.originliquid.tweak";

// Keys. These strings must match Root.plist in the PreferenceBundle exactly.
static NSString *const kKeyEnabled        = @"enabled";
static NSString *const kKeyLockScreen     = @"lockScreen";
static NSString *const kKeyHomeScreen     = @"homeScreen";
static NSString *const kKeyMotion         = @"motion";
static NSString *const kKeyTouch          = @"touch";
static NSString *const kKeyAdaptiveFPS    = @"adaptiveFPS";
static NSString *const kKeyIdleFreeze     = @"idleFreeze";
static NSString *const kKeyRespectLowPower= @"respectLowPower";
static NSString *const kKeyDebugLogging   = @"debugLogging";
static NSString *const kKeyExperimental   = @"experimentalLockScreen";
static NSString *const kKeyProfile        = @"profile";
static NSString *const kKeySensitivity    = @"motionSensitivity";
static NSString *const kKeyIntensity      = @"effectIntensity";
static NSString *const kKeyRefraction     = @"refraction";
static NSString *const kKeyDamping        = @"damping";

#pragma mark - CFPreferences helpers

static CFPropertyListRef OLCopyValue(NSString *key) {
    return CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                     (__bridge CFStringRef)kOLDomain);
}

static BOOL OLReadBool(NSString *key, BOOL fallback, BOOL *wasWrongType) {
    CFPropertyListRef v = OLCopyValue(key);
    if (!v) return fallback;
    BOOL result = fallback;
    CFTypeID t = CFGetTypeID(v);
    if (t == CFBooleanGetTypeID()) {
        result = CFBooleanGetValue((CFBooleanRef)v);
    } else if (t == CFNumberGetTypeID()) {
        int i = 0;
        CFNumberGetValue((CFNumberRef)v, kCFNumberIntType, &i);
        result = (i != 0);
    } else if (wasWrongType) {
        *wasWrongType = YES;
    }
    CFRelease(v);
    return result;
}

static float OLReadFloat(NSString *key, float fallback, float lo, float hi,
                         BOOL *wasWrongType) {
    CFPropertyListRef v = OLCopyValue(key);
    if (!v) return fallback;
    float result = fallback;
    if (CFGetTypeID(v) == CFNumberGetTypeID()) {
        double d = 0;
        CFNumberGetValue((CFNumberRef)v, kCFNumberDoubleType, &d);
        result = (float)d;
        if (!isfinite(result)) result = fallback;
        if (result < lo) result = lo;
        if (result > hi) result = hi;
    } else if (wasWrongType) {
        *wasWrongType = YES;
    }
    CFRelease(v);
    return result;
}

static NSInteger OLReadInt(NSString *key, NSInteger fallback, NSInteger lo,
                           NSInteger hi, BOOL *wasWrongType) {
    CFPropertyListRef v = OLCopyValue(key);
    if (!v) return fallback;
    NSInteger result = fallback;
    if (CFGetTypeID(v) == CFNumberGetTypeID()) {
        long long n = 0;
        CFNumberGetValue((CFNumberRef)v, kCFNumberLongLongType, &n);
        result = (NSInteger)n;
        if (result < lo) result = lo;
        if (result > hi) result = hi;
    } else if (wasWrongType) {
        *wasWrongType = YES;
    }
    CFRelease(v);
    return result;
}

static void OLWriteBool(NSString *key, BOOL value) {
    // kCFBooleanTrue/False are immortal singletons; no ownership transfer.
    CFPreferencesSetAppValue((__bridge CFStringRef)key,
                             (value ? kCFBooleanTrue : kCFBooleanFalse),
                             (__bridge CFStringRef)kOLDomain);
}

static void OLWriteFloat(NSString *key, float value) {
    CFNumberRef n = CFNumberCreate(kCFAllocatorDefault, kCFNumberFloatType, &value);
    if (!n) return;
    CFPreferencesSetAppValue((__bridge CFStringRef)key, n, (__bridge CFStringRef)kOLDomain);
    CFRelease(n);
}

static void OLWriteInt(NSString *key, NSInteger value) {
    long long v = (long long)value;
    CFNumberRef n = CFNumberCreate(kCFAllocatorDefault, kCFNumberLongLongType, &v);
    if (!n) return;
    CFPreferencesSetAppValue((__bridge CFStringRef)key, n, (__bridge CFStringRef)kOLDomain);
    CFRelease(n);
}

#pragma mark -

@implementation OLConfiguration {
    NSLock *_lock;
}

+ (NSString *)preferencesDomain {
    return kOLDomain;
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
    _homeScreenEnabled = NO;              // not implemented -> always off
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

#pragma mark - Load / store

- (void)reload {
    // Themes, logs and state live in /var/mobile/Library/OriginLiquid; the
    // settings themselves live in CFPreferences.
    BOOL dirsOK = OLEnsureDataDirectories();
    BOOL wrongType = NO;

    [_lock lock];
    _enabled = OLReadBool(kKeyEnabled, YES, &wrongType);
    _lockScreenEnabled = OLReadBool(kKeyLockScreen, YES, &wrongType);
    _homeScreenEnabled = OLReadBool(kKeyHomeScreen, NO, &wrongType);
    _motionEnabled = OLReadBool(kKeyMotion, YES, &wrongType);
    _touchEnabled = OLReadBool(kKeyTouch, YES, &wrongType);
    _adaptiveFPSEnabled = OLReadBool(kKeyAdaptiveFPS, YES, &wrongType);
    _idleFreezeEnabled = OLReadBool(kKeyIdleFreeze, YES, &wrongType);
    _respectLowPowerMode = OLReadBool(kKeyRespectLowPower, YES, &wrongType);
    _debugLogging = OLReadBool(kKeyDebugLogging, NO, &wrongType);
    _experimentalLockScreenIntegration = OLReadBool(kKeyExperimental, NO, &wrongType);

    _profile = (OLPerformanceProfile)OLReadInt(kKeyProfile, OLPerformanceProfileBalanced, 0, 3, &wrongType);
    _motionSensitivity = OLReadFloat(kKeySensitivity, 1.0f, 0.2f, 3.0f, &wrongType);
    _effectIntensity = OLReadFloat(kKeyIntensity, 0.92f, 0.0f, 1.0f, &wrongType);
    _refractionStrength = OLReadFloat(kKeyRefraction, 1.0f, 0.0f, 2.0f, &wrongType);
    _physicsDamping = OLReadFloat(kKeyDamping, 1.0f, 0.2f, 2.0f, &wrongType);
    [_lock unlock];

    _lastLoadWasCorrupt = wrongType;
    _lastLoadError = wrongType ? @"some preference keys had an unexpected type (defaults used for them)" : @"";
    if (wrongType) {
        OLLogWarn(@"configuration: %@", _lastLoadError);
    }
    if (!dirsOK) {
        OLLogError(@"data directory is not writable; themes and logs unavailable");
    }
    OLLogSetEnabled(_debugLogging);
}

- (BOOL)save {
    [_lock lock];
    BOOL enabled = _enabled;
    BOOL lockScreen = _lockScreenEnabled;
    BOOL homeScreen = _homeScreenEnabled;
    BOOL motion = _motionEnabled;
    BOOL touch = _touchEnabled;
    BOOL adaptive = _adaptiveFPSEnabled;
    BOOL idle = _idleFreezeEnabled;
    BOOL lowPower = _respectLowPowerMode;
    BOOL debug = _debugLogging;
    BOOL experimental = _experimentalLockScreenIntegration;
    NSInteger profile = _profile;
    float sensitivity = _motionSensitivity;
    float intensity = _effectIntensity;
    float refraction = _refractionStrength;
    float damping = _physicsDamping;
    [_lock unlock];

    OLWriteBool(kKeyEnabled, enabled);
    OLWriteBool(kKeyLockScreen, lockScreen);
    OLWriteBool(kKeyHomeScreen, homeScreen);
    OLWriteBool(kKeyMotion, motion);
    OLWriteBool(kKeyTouch, touch);
    OLWriteBool(kKeyAdaptiveFPS, adaptive);
    OLWriteBool(kKeyIdleFreeze, idle);
    OLWriteBool(kKeyRespectLowPower, lowPower);
    OLWriteBool(kKeyDebugLogging, debug);
    OLWriteBool(kKeyExperimental, experimental);
    OLWriteInt(kKeyProfile, profile);
    OLWriteFloat(kKeySensitivity, sensitivity);
    OLWriteFloat(kKeyIntensity, intensity);
    OLWriteFloat(kKeyRefraction, refraction);
    OLWriteFloat(kKeyDamping, damping);

    Boolean synced = CFPreferencesAppSynchronize((__bridge CFStringRef)kOLDomain);
    if (!synced) {
        OLLogError(@"CFPreferencesAppSynchronize failed");
    }
    return synced;
}

- (void)postChangeNotification {
    notify_post(OLConfigChangedDarwinNotification.UTF8String);
    [[NSNotificationCenter defaultCenter] postNotificationName:OLConfigurationDidReloadNotification
                                                        object:self];
}

@end
