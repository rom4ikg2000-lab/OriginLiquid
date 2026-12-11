// OLLogger.mm

#import "OLLogger.h"
#import "OLConstants.h"
#import <os/log.h>
#import <stdarg.h>

static BOOL gEnabled = NO;
static NSMutableArray<NSString *> *gRing = nil;
static dispatch_queue_t gQueue = nil;
static const NSUInteger kRingLimit = 400;

static void OLLogInitIfNeeded(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gRing = [NSMutableArray arrayWithCapacity:kRingLimit];
        gQueue = dispatch_queue_create("com.originliquid.logger", DISPATCH_QUEUE_SERIAL);
    });
}

// SpringBoard and the companion app write to the same log file, so every line
// has to say which process produced it. Without this tag a "no Metal device"
// line is unattributable, which is exactly the dead end hit on the first
// device run of 0.2.0.
static NSString *OLLogProcessTag(void) {
    static NSString *tag = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSProcessInfo *pi = [NSProcessInfo processInfo];
        tag = [NSString stringWithFormat:@"%@:%d", pi.processName ?: @"?",
                                         (int)pi.processIdentifier];
    });
    return tag;
}

void OLLogSetEnabled(BOOL enabled) {
    OLLogInitIfNeeded();
    gEnabled = enabled;
}

BOOL OLLogIsEnabled(void) {
    return gEnabled;
}

static void OLLogV(NSString *level, NSString *fmt, va_list args) {
    OLLogInitIfNeeded();
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:args];
    NSString *line = [NSString stringWithFormat:@"%@ [%@] [%@] %@",
                      [NSDate date].description, OLLogProcessTag(), level, msg];

    dispatch_async(gQueue, ^{
        if (gRing.count >= kRingLimit) {
            [gRing removeObjectsInRange:NSMakeRange(0, gRing.count - kRingLimit + 1)];
        }
        [gRing addObject:line];
    });

    if (gEnabled) {
        os_log_with_type(OS_LOG_DEFAULT, OS_LOG_TYPE_DEFAULT, "OriginLiquid: %{public}@", msg);
        // Append to a size-capped log file so a long session cannot fill storage.
        dispatch_async(gQueue, ^{
            NSString *path = [OLLogsDirectory() stringByAppendingPathComponent:@"originliquid.log"];
            NSFileManager *fm = [NSFileManager defaultManager];
            NSDictionary *attrs = [fm attributesOfItemAtPath:path error:nil];
            if (attrs && [attrs fileSize] > 512 * 1024) {
                [fm removeItemAtPath:path error:nil];
            }
            NSData *data = [[line stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
            if (![fm fileExistsAtPath:path]) {
                [data writeToFile:path atomically:YES];
            } else {
                NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
                [fh seekToEndOfFile];
                [fh writeData:data];
                [fh closeFile];
            }
        });
    }
}

void OLLogInfo(NSString *fmt, ...) {
    va_list a; va_start(a, fmt); OLLogV(@"INFO", fmt, a); va_end(a);
}

void OLLogWarn(NSString *fmt, ...) {
    va_list a; va_start(a, fmt); OLLogV(@"WARN", fmt, a); va_end(a);
}

void OLLogError(NSString *fmt, ...) {
    va_list a; va_start(a, fmt); OLLogV(@"ERROR", fmt, a); va_end(a);
}

NSArray<NSString *> *OLLogRecentLines(void) {
    OLLogInitIfNeeded();
    __block NSArray<NSString *> *copy = nil;
    dispatch_sync(gQueue, ^{
        copy = [gRing copy];
    });
    return copy ?: @[];
}

NSString *OLLogExportText(void) {
    NSMutableString *out = [NSMutableString string];
    [out appendFormat:@"OriginLiquid %@\n", OL_VERSION_STRING];
    [out appendFormat:@"device: %@\n", OLDeviceIdentifier()];
    [out appendFormat:@"system: %@\n", OLSystemVersionString()];
    [out appendFormat:@"springboard: %d\n\n", OLIsSpringBoardProcess()];
    for (NSString *l in OLLogRecentLines()) {
        [out appendString:l];
        [out appendString:@"\n"];
    }
    return out;
}

void OLLogClear(void) {
    OLLogInitIfNeeded();
    dispatch_async(gQueue, ^{
        [gRing removeAllObjects];
    });
}
