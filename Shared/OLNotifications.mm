// OLNotifications.mm
// Single definition point for every notification name used across processes.

#import "OLNotifications.h"

// Darwin (cross-process).
NSString *const OLConfigChangedDarwinNotification = @"com.originliquid.config.changed";
NSString *const OLThemeAppliedDarwinNotification  = @"com.originliquid.theme.applied";

// In-process.
NSString *const OLConfigurationDidReloadNotification = @"com.originliquid.config.reloaded";
NSString *const OLThemeStoreDidChangeNotification    = @"com.originliquid.themes.changed";
NSString *const OLEngineStateDidChangeNotification   = @"com.originliquid.engine.state";
