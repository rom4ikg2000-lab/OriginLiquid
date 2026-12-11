// OLShaderLibrary.mm
// Runtime Metal compilation (build path B, see Docs/BUILD.md).
//
// The development environment for this build has no Apple Metal compiler, so
// .metallib cannot be produced here. Instead the shader sources are embedded
// as string literals (Scripts/embed_shaders.py) and compiled on the device
// once, during engine initialisation. The result is cached for the process
// lifetime; nothing is compiled during animation.

#import "OLShaderLibrary.h"
#import "OLShaderSource.h"
#import "OLLogger.h"

static id<MTLLibrary> gLibrary = nil;
static NSString *gCompileLog = @"";
static NSTimeInterval gCompileDuration = 0.0;
static BOOL gDidCompile = NO;

@implementation OLShaderLibrary

+ (nullable id<MTLLibrary>)sharedLibraryForDevice:(id<MTLDevice>)device
                                            error:(NSError **)error {
    if (gLibrary) return gLibrary;
    if (!device) {
        if (error) {
            *error = [NSError errorWithDomain:@"OriginLiquid"
                                         code:-1
                                     userInfo:@{NSLocalizedDescriptionKey:
                                                    @"Metal device is nil"}];
        }
        return nil;
    }

    MTLCompileOptions *opts = [MTLCompileOptions new];
    opts.languageVersion = MTLLanguageVersion2_4;
    opts.fastMathEnabled = YES;

    NSError *compileError = nil;
    NSDate *start = [NSDate date];
    NSString *source = [NSString stringWithUTF8String:kOLShaderLibrarySource];
    if (source.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"OriginLiquid"
                                         code:-2
                                     userInfo:@{NSLocalizedDescriptionKey:
                                                    @"Embedded shader source is empty"}];
        }
        return nil;
    }

    gLibrary = [device newLibraryWithSource:source options:opts error:&compileError];
    gCompileDuration = -[start timeIntervalSinceNow];
    gDidCompile = YES;

    if (!gLibrary) {
        gCompileLog = compileError.localizedDescription ?: @"unknown Metal compile error";
        OLLogError(@"shader compile failed (%.1f ms): %@", gCompileDuration * 1000.0, gCompileLog);
        if (error) *error = compileError;
        return nil;
    }

    OLLogInfo(@"shader library compiled in %.1f ms", gCompileDuration * 1000.0);
    return gLibrary;
}

+ (NSString *)lastCompileLog { return gCompileLog; }
+ (NSTimeInterval)lastCompileDuration { return gCompileDuration; }
+ (BOOL)didCompile { return gDidCompile; }

@end
