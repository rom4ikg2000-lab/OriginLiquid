// OLLogger.h
// Minimal logging: os_log in debug builds, an in-memory ring buffer for the
// diagnostics screen, and an optional rotating file in Logs/ when debug
// logging is enabled in the settings. No telemetry, ever.

#ifndef OL_LOGGER_H
#define OL_LOGGER_H

#import <Foundation/Foundation.h>

// C linkage: these are called from both .m and .mm translation units, so the
// symbols must not be C++-mangled.
#ifdef __cplusplus
extern "C" {
#endif

void OLLogSetEnabled(BOOL enabled);
BOOL OLLogIsEnabled(void);

void OLLogInfo(NSString *fmt, ...) NS_FORMAT_FUNCTION(1, 2);
void OLLogWarn(NSString *fmt, ...) NS_FORMAT_FUNCTION(1, 2);
void OLLogError(NSString *fmt, ...) NS_FORMAT_FUNCTION(1, 2);

// Most recent N lines (newest last) for the diagnostics export.
NSArray<NSString *> *OLLogRecentLines(void);
NSString *OLLogExportText(void);
void OLLogClear(void);

#ifdef __cplusplus
}
#endif

#endif // OL_LOGGER_H
