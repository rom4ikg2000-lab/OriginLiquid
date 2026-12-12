// OLConstants.h
// Project-wide constants, versioning and rootless-aware path resolution.

#ifndef OL_CONSTANTS_H
#define OL_CONSTANTS_H

#import <Foundation/Foundation.h>

#define OL_VERSION_STRING      @"0.2.11"   // keep in sync with `control` (checked by build.sh)
#define OL_BUNDLE_ID           @"com.originliquid.tweak"
#define OL_APP_BUNDLE_ID       @"com.originliquid.editor"
#define OL_PROJECT_FORMAT_VERSION 1

// Rootless install prefix. Never hardcode /var/jb elsewhere: this function
// probes the real location at runtime, because the prefix differs between
// palera1n rootless (/var/jb), dopamine (/var/jb) and a non-rootless install.
FOUNDATION_EXPORT NSString *OLJailbreakPrefix(void);

// Installed, read-only resources: <prefix>/Library/OriginLiquid
FOUNDATION_EXPORT NSString *OLResourceRoot(void);

// Writable user data: /var/mobile/Library/OriginLiquid
// (accessible from both SpringBoard and the unsandboxed companion app)
FOUNDATION_EXPORT NSString *OLDataRoot(void);

FOUNDATION_EXPORT NSString *OLThemesDirectory(void);
FOUNDATION_EXPORT NSString *OLCacheDirectory(void);
FOUNDATION_EXPORT NSString *OLLogsDirectory(void);
FOUNDATION_EXPORT NSString *OLStateDirectory(void);
FOUNDATION_EXPORT NSString *OLConfigurationPath(void);

// Creates the data directory tree if missing. Returns NO only if the tree is
// unusable, in which case the engine must stay disabled rather than write
// into a random location.
FOUNDATION_EXPORT BOOL OLEnsureDataDirectories(void);

// True when running inside SpringBoard rather than the companion app.
FOUNDATION_EXPORT BOOL OLIsSpringBoardProcess(void);

FOUNDATION_EXPORT NSString *OLDeviceIdentifier(void);
FOUNDATION_EXPORT NSString *OLSystemVersionString(void);

#endif // OL_CONSTANTS_H
