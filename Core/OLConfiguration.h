// OLConfiguration.h
// Persistent settings with atomic writes, versioning and corruption recovery.
// Shared by SpringBoard and the companion app through /var/mobile/Library.

#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, OLPerformanceProfile) {
    OLPerformanceProfileBattery = 0,   // 15 fps, minimal quality
    OLPerformanceProfileBalanced = 1,  // default for iPhone X
    OLPerformanceProfilePerformance = 2,
    OLPerformanceProfileMaximum = 3,   // experimental
};

NS_ASSUME_NONNULL_BEGIN

@interface OLConfiguration : NSObject

+ (instancetype)sharedConfiguration;

// Reads configuration.json. Returns NO when the file was missing or corrupt
// (defaults are then in effect). Never throws.
- (BOOL)reload;
- (BOOL)save;
- (void)resetToDefaults;

// Notifies other processes (SpringBoard <-> app) that settings changed.
- (void)postChangeNotification;

@property (nonatomic) BOOL enabled;
@property (nonatomic) BOOL lockScreenEnabled;
@property (nonatomic) BOOL homeScreenEnabled;
@property (nonatomic) BOOL motionEnabled;
@property (nonatomic) BOOL touchEnabled;
@property (nonatomic) BOOL adaptiveFPSEnabled;
@property (nonatomic) BOOL idleFreezeEnabled;
@property (nonatomic) BOOL respectLowPowerMode;
@property (nonatomic) BOOL debugLogging;

// The lock-screen layer is opt-in: it depends on runtime discovery of a
// private wallpaper container, so it must never activate on its own.
@property (nonatomic) BOOL experimentalLockScreenIntegration;

@property (nonatomic) OLPerformanceProfile profile;
@property (nonatomic) float motionSensitivity;   // 0.2 .. 3.0
@property (nonatomic) float effectIntensity;     // 0.0 .. 1.0
@property (nonatomic) float refractionStrength;  // 0.0 .. 2.0
@property (nonatomic) float physicsDamping;      // 0.2 .. 2.0

// Diagnostics from the last load.
@property (nonatomic, readonly) BOOL lastLoadWasCorrupt;
@property (nonatomic, readonly, copy) NSString *lastLoadError;

@end

NS_ASSUME_NONNULL_END
