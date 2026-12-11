// OLCompatibility.h
// Runtime compatibility probes. Nothing here assumes a private class exists:
// every private symbol is looked up at runtime and every hook is guarded.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OLCompatibility : NSObject

+ (BOOL)classExists:(NSString *)className;
+ (BOOL)selector:(SEL)selector existsInClass:(NSString *)className;
+ (BOOL)selectorName:(NSString *)selectorName existsInClass:(NSString *)className;

// Supported: iOS 16 and 17 on arm64. Everything else is reported but the
// engine refuses to start (better a static wallpaper than a respring loop).
+ (BOOL)isSupportedOS;
+ (BOOL)isSupportedArchitecture;

// Human readable summary for the diagnostics screen.
+ (NSString *)summary;

@end

NS_ASSUME_NONNULL_END
