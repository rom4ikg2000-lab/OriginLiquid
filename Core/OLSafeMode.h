// OLSafeMode.h
// Crash guard. A marker file records "begin" before the engine initialises
// and "ok" after it succeeds. Two consecutive interrupted initialisations put
// the tweak into safe mode (engine stays off) instead of risking a respring
// loop. A normal respring or shutdown writes "ok", so it never trips falsely.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OLSafeMode : NSObject

+ (instancetype)shared;

// Call first thing during injection.
- (void)markInitializationBegin;

// Call once the engine is up (or deliberately disabled).
- (void)markInitializationOK;

// YES when the previous run(s) crashed during initialisation.
- (BOOL)isSafeModeActive;
- (void)clearSafeMode;

// Diagnostics.
- (NSInteger)consecutiveFailures;

@end

NS_ASSUME_NONNULL_END
