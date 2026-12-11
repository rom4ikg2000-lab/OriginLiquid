// OLSafeMode.mm

#import "OLSafeMode.h"
#import "OLConstants.h"
#import "OLLogger.h"

static const NSInteger kFailureThreshold = 2;
// A marker older than this is treated as stale (e.g. the user restored a
// backup, or the clock changed) rather than as a crash.
static const NSTimeInterval kStaleInterval = 180.0;

@implementation OLSafeMode

+ (instancetype)shared {
    static OLSafeMode *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [OLSafeMode new]; });
    return shared;
}

- (NSString *)markerPath {
    return [OLStateDirectory() stringByAppendingPathComponent:@"init.marker"];
}

- (NSString *)failurePath {
    return [OLStateDirectory() stringByAppendingPathComponent:@"failures.txt"];
}

- (NSDictionary *)readMarker {
    NSData *data = [NSData dataWithContentsOfFile:[self markerPath]];
    if (!data) return nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [obj isKindOfClass:[NSDictionary class]] ? obj : nil;
}

- (void)writeMarker:(NSString *)stage {
    OLEnsureDataDirectories();
    NSDictionary *d = @{ @"stage": stage ?: @"begin",
                         @"timestamp": @([[NSDate date] timeIntervalSince1970]) };
    NSData *data = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
    [data writeToFile:[self markerPath] options:NSDataWritingAtomic error:nil];
}

- (NSInteger)consecutiveFailures {
    NSString *s = [NSString stringWithContentsOfFile:[self failurePath]
                                            encoding:NSUTF8StringEncoding
                                               error:nil];
    return s ? s.integerValue : 0;
}

- (void)setConsecutiveFailures:(NSInteger)value {
    OLEnsureDataDirectories();
    NSString *s = [NSString stringWithFormat:@"%ld", (long)MAX(value, 0)];
    [s writeToFile:[self failurePath] atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

- (void)markInitializationBegin {
    NSDictionary *prev = [self readMarker];
    if (prev) {
        NSString *stage = prev[@"stage"];
        NSTimeInterval ts = [prev[@"timestamp"] doubleValue];
        NSTimeInterval age = [[NSDate date] timeIntervalSince1970] - ts;
        if ([stage isEqualToString:@"begin"] && age < kStaleInterval) {
            // Previous initialisation started and never finished.
            NSInteger failures = [self consecutiveFailures] + 1;
            [self setConsecutiveFailures:failures];
            OLLogWarn(@"interrupted initialisation detected (%ld in a row)", (long)failures);
        }
    }
    [self writeMarker:@"begin"];
}

- (void)markInitializationOK {
    [self writeMarker:@"ok"];
    [self setConsecutiveFailures:0];
}

- (BOOL)isSafeModeActive {
    if ([self consecutiveFailures] >= kFailureThreshold) {
        return YES;
    }
    return NO;
}

- (void)clearSafeMode {
    [self setConsecutiveFailures:0];
    [self writeMarker:@"ok"];
    OLLogInfo(@"safe mode cleared");
}

@end
