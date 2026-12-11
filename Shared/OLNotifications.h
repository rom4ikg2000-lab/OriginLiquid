// OLNotifications.h
// Notification names shared by the tweak and the companion app.

#ifndef OL_NOTIFICATIONS_H
#define OL_NOTIFICATIONS_H

#import <Foundation/Foundation.h>

// Darwin notifications (cross-process, no SpringBoard respring required).
FOUNDATION_EXPORT NSString *const OLConfigChangedDarwinNotification;
FOUNDATION_EXPORT NSString *const OLThemeAppliedDarwinNotification;

// In-process notifications.
FOUNDATION_EXPORT NSString *const OLConfigurationDidReloadNotification;
FOUNDATION_EXPORT NSString *const OLThemeStoreDidChangeNotification;
FOUNDATION_EXPORT NSString *const OLEngineStateDidChangeNotification;

#endif // OL_NOTIFICATIONS_H
