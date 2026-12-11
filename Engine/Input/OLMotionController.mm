// OLMotionController.mm

#import "OLMotionController.h"
#import "OLLogger.h"
#import <CoreMotion/CoreMotion.h>

@implementation OLMotionController {
    CMMotionManager *_manager;
    NSInteger _rateHz;
    BOOL _running;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _manager = [CMMotionManager new];
        _rateHz = 30;
    }
    return self;
}

- (BOOL)running { return _running; }
- (NSInteger)rateHz { return _rateHz; }

- (BOOL)startWithRateHz:(NSInteger)hz error:(NSError **)error {
    if (_running) {
        [self setRateHz:hz];
        return YES;
    }
    if (!_manager.deviceMotionAvailable) {
        if (error) {
            *error = [NSError errorWithDomain:@"OriginLiquid.Motion" code:1
                                    userInfo:@{NSLocalizedDescriptionKey: @"Device motion is unavailable"}];
        }
        return NO;
    }

    _rateHz = MAX(1, hz);
    _manager.deviceMotionUpdateInterval = 1.0 / (double)_rateHz;

    __weak __typeof__(self) weakSelf = self;
    [_manager startDeviceMotionUpdatesToQueue:[NSOperationQueue mainQueue]
                                  withHandler:^(CMDeviceMotion *motion, NSError *err) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self || !motion) return;

        // Gravity is already a smoothed gravity estimate from CoreMotion, but
        // it still carries sensor noise; OLInputFilter removes the rest.
        float gx = (float)motion.gravity.x;
        float gy = (float)motion.gravity.y;

        // Shake detection from user acceleration magnitude.
        CMAcceleration ua = motion.userAcceleration;
        float mag = sqrtf((float)(ua.x * ua.x + ua.y * ua.y + ua.z * ua.z));
        float shake = 0.0f;
        if (mag > 1.6f) {
            shake = MIN((mag - 1.6f) * 0.9f, 2.0f);
        }

        if (self.onSample) self.onSample(gx, gy, shake);
    }];

    _running = YES;
    OLLogInfo(@"motion started at %ld Hz", (long)_rateHz);
    return YES;
}

- (void)setRateHz:(NSInteger)hz {
    NSInteger clamped = MAX(1, MIN(hz, 100));
    if (clamped == _rateHz) return;
    _rateHz = clamped;
    if (_running) {
        _manager.deviceMotionUpdateInterval = 1.0 / (double)_rateHz;
    }
}

- (void)stop {
    if (!_running) return;
    [_manager stopDeviceMotionUpdates];
    _running = NO;
    OLLogInfo(@"motion stopped");
}

- (void)dealloc {
    [_manager stopDeviceMotionUpdates];
}

@end
