// OLShaderLibrary.mm
// Runtime Metal compilation (build path B, see Docs/BUILD.md).
//
// The development environment for this build has no Apple Metal compiler, so
// .metallib cannot be produced here. Instead the shader sources are embedded
// as string literals (Scripts/embed_shaders.py) and compiled on the device
// once, during engine initialisation. The result is cached for the process
// lifetime; nothing is compiled during animation.
//
// Failure reporting note (0.2.7):
// Metal returns the *whole* diagnostic list in one string, warnings first. The
// 0.2.6 device log only showed the leading "unused variable 'aspect'" warning
// and hid the real error underneath it, which cost a build-install cycle. This
// file now expands every `program_source:LINE:COL` reference into numbered
// source context and persists the report, so one device run yields the answer.

#import "OLShaderLibrary.h"
#import "OLShaderSource.h"
#import "OLLogger.h"
#import "OLConstants.h"

static id<MTLLibrary> gLibrary = nil;
static NSString *gCompileLog = @"";
static NSTimeInterval gCompileDuration = 0.0;
static BOOL gDidCompile = NO;

@implementation OLShaderLibrary

// Expands Metal's diagnostics into something actionable: each diagnostic line
// keeps its text, and every referenced line number gets +/-2 lines of source
// with a marker on the offending line.
+ (NSString *)diagnosticTextForError:(NSError *)error source:(NSString *)source {
    NSString *desc = error.localizedDescription ?: @"unknown Metal compile error";
    NSArray<NSString *> *srcLines = [source componentsSeparatedByString:@"\n"];

    NSRegularExpression *re =
        [NSRegularExpression regularExpressionWithPattern:@"program_source:(\\d+):(\\d+)"
                                                  options:0
                                                    error:NULL];
    NSArray<NSTextCheckingResult *> *matches =
        [re matchesInString:desc options:0 range:NSMakeRange(0, desc.length)];
    if (matches.count == 0) {
        return desc;
    }

    NSMutableString *out = [NSMutableString stringWithString:desc];
    NSMutableIndexSet *done = [NSMutableIndexSet indexSet];

    // Cap the number of expanded blocks: a catastrophically broken source can
    // reference hundreds of lines and would flood the log.
    NSUInteger expanded = 0;
    for (NSTextCheckingResult *m in matches) {
        if (expanded >= 12) {
            [out appendFormat:@"\n  ... %lu more diagnostic location(s) not expanded",
             (unsigned long)(matches.count - expanded)];
            break;
        }
        NSInteger line = [[desc substringWithRange:[m rangeAtIndex:1]] integerValue];
        if (line <= 0 || line > (NSInteger)srcLines.count) continue;
        if ([done containsIndex:(NSUInteger)line]) continue;
        [done addIndex:(NSUInteger)line];
        expanded++;

        NSInteger lo = MAX(1, line - 2);
        NSInteger hi = MIN((NSInteger)srcLines.count, line + 2);
        [out appendFormat:@"\n  --- source around line %ld ---", (long)line];
        for (NSInteger i = lo; i <= hi; i++) {
            NSString *mark = (i == line) ? @" >>>" : @"    ";
            [out appendFormat:@"\n  %@ %4ld | %@", mark, (long)i, srcLines[(NSUInteger)(i - 1)]];
        }
    }
    return out;
}

// Keeps the report after the process exits, so it can be read over SSH even if
// the log ring has wrapped or the process crashed shortly after.
+ (void)persistDiagnostic:(NSString *)text {
    NSString *dir = OLLogsDirectory();
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *path = [dir stringByAppendingPathComponent:@"shader-compile.log"];
    NSString *body = [NSString stringWithFormat:@"%@ [%@] shader compile report\n%@\n",
                      [NSDate date].description, OLDeviceIdentifier(), text];
    [body writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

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
        gCompileLog = [self diagnosticTextForError:compileError source:source];
        OLLogError(@"shader compile FAILED (%.1f ms, %lu source lines):\n%@",
                   gCompileDuration * 1000.0,
                   (unsigned long)[source componentsSeparatedByString:@"\n"].count,
                   gCompileLog);
        [self persistDiagnostic:gCompileLog];
        if (error) *error = compileError;
        return nil;
    }

    // A usable library can still arrive alongside a diagnostics object that
    // carries warnings only. That is a success, not a failure — do not discard
    // a working pipeline because Metal felt talkative.
    if (compileError) {
        gCompileLog = [self diagnosticTextForError:compileError source:source];
        OLLogWarn(@"shader compiled with diagnostics (%.1f ms):\n%@",
                  gCompileDuration * 1000.0, gCompileLog);
        [self persistDiagnostic:gCompileLog];
    } else {
        gCompileLog = @"";
    }

    OLLogInfo(@"shader library compiled in %.1f ms", gCompileDuration * 1000.0);
    return gLibrary;
}

+ (NSString *)lastCompileLog { return gCompileLog; }
+ (NSTimeInterval)lastCompileDuration { return gCompileDuration; }
+ (BOOL)didCompile { return gDidCompile; }

@end
