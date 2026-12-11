// OLConfiguration.h
// Persistent settings shared by Settings.app (PreferenceBundle), SpringBoard
// and the companion app.
//
// Storage is the CFPreferences domain "com.originliquid.tweak" — exactly the
// domain the PreferenceBundle writes through PSSpecifier. One store, three
// processes, no synchronisation layer and no second source of truth.
//
// The previous JSON file was replaced after the first device test: a
// PreferenceBundle cannot write JSON without custom cell code, and two stores
// would have drifted apart.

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

// Domain shared with the PreferenceBundle (Root.plist "defaults" key).
+ (NSString *)preferencesDomain;

// Re-reads every key from CFPreferences. Missing keys fall back to defaults;
// a wrong type only affects that single key.
- (void)reload;

// Writes every key back. The Settings pane writes directly, the app uses this.
- (BOOL)save;

- (void)resetToDefaults;

// Tells other processes to re-read (SpringBoard <-> app).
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
