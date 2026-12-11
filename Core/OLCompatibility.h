// OLCompatibility.h
// Runtime compatibility probes. Nothing here assumes a private class exists:
// every private symbol is looked up at runtime and every hook is guarded.

#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

NS_ASSUME_NONNULL_BEGIN

@interface OLCompatibility : NSObject

+ (BOOL)classExists:(NSString *)className;
+ (BOOL)selector:(SEL)selector existsInClass:(NSString *)className;
+ (BOOL)selectorName:(NSString *)selectorName existsInClass:(NSString *)className;

// Supported: iOS 16 and 17 on arm64. Everything else is reported but the
// engine refuses to start (better a static wallpaper than a respring loop).
+ (BOOL)isSupportedOS;
+ (BOOL)isSupportedArchitecture;

// The one place the engine asks for a GPU. MTLCreateSystemDefaultDevice() can
// return nil inside a jailbreak-injected process even when the hardware is
// fine, so this falls back to MTLCopyAllDevices(). `how` reports which path
// was taken, for the log and the diagnostics screen.
+ (nullable id<MTLDevice>)defaultDeviceWithMethod:(NSString *_Nullable *_Nullable)how;

// Logs one full GPU environment probe per process: uid, bundle path, whether
// Metal.framework dlopens, whether MTLCopyAllDevices exists, and what the
// device lookup returns. Called once at SpringBoard start and once at app
// launch, so a single log file shows whether the GPU is reachable in both
// processes - which is what tells a broken app apart from a broken driver.
+ (void)logGPUProbeOnce:(NSString *)context;

// Human readable summary for the diagnostics screen.
+ (NSString *)summary;

@end

NS_ASSUME_NONNULL_END
