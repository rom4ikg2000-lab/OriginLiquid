// OLShaderLibrary.h
// Compiles the embedded MSL source once and caches the library.

#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

NS_ASSUME_NONNULL_BEGIN

@interface OLShaderLibrary : NSObject

// Returns nil and fills `error` when the Metal compiler rejects the source.
// Compilation happens exactly once per process; calling this repeatedly is cheap.
+ (nullable id<MTLLibrary>)sharedLibraryForDevice:(id<MTLDevice>)device
                                            error:(NSError **)error;

// Diagnostics.
+ (NSString *)lastCompileLog;
+ (NSTimeInterval)lastCompileDuration;
+ (BOOL)didCompile;

@end

NS_ASSUME_NONNULL_END
