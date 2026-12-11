// OLPerformance.mm

#import "OLPerformance.h"
#import "OLLogger.h"

#pragma mark - Adaptive FPS

@implementation OLAdaptiveFPS

- (instancetype)init {
    self = [super init];
    if (self) {
        _tier = OLQualityTierBalanced;
        _lowPowerMode = NO;
        _thermalState = NSProcessInfoThermalStateNominal;
    }
    return self;
}

- (NSInteger)baseFPS {
    switch (_tier) {
        case OLQualityTierBattery:     return 15;
        case OLQualityTierBalanced:    return 30;
        case OLQualityTierPerformance: return 60;
        case OLQualityTierMaximum:     return 60;
    }
    return 30;
}

- (NSInteger)targetFPSForEnergy:(float)energy active:(BOOL)active {
    NSInteger base = [self baseFPS];

    // Low power mode and thermal pressure always win over the profile.
    if (_lowPowerMode) base = MIN(base, 20);
    switch (_thermalState) {
        case NSProcessInfoThermalStateFair:    base = MIN(base, 30); break;
        case NSProcessInfoThermalStateSerious: base = MIN(base, 20); break;
        case NSProcessInfoThermalStateCritical: return 0;
        default: break;
    }

    if (!active) {
        // Settling: 15 fps is plenty to watch the liquid come to rest.
        return MIN(base, 15);
    }
    if (energy > 0.02f) return base;      // strong motion
    if (energy > 0.004f) return MIN(base, 30);
    return MIN(base, 30);
}

- (NSInteger)motionRateHzForEnergy:(float)energy active:(BOOL)active {
    NSInteger base;
    switch (_tier) {
        case OLQualityTierBattery:     base = 15; break;
        case OLQualityTierBalanced:    base = 30; break;
        case OLQualityTierPerformance: base = 60; break;
        case OLQualityTierMaximum:     base = 60; break;
    }
    if (_lowPowerMode) base = MIN(base, 15);
    if (_thermalState == NSProcessInfoThermalStateSerious ||
        _thermalState == NSProcessInfoThermalStateCritical) base = MIN(base, 10);
    // Idle monitoring is deliberately slow: this is the single biggest lever
    // on standby battery drain.
    if (!active && energy < 0.002f) return 12;
    return base;
}

- (CGFloat)renderScaleForEnergy:(float)energy {
    switch (_tier) {
        case OLQualityTierBattery:     return 0.55;
        case OLQualityTierBalanced:    return 0.75;
        case OLQualityTierPerformance: return 0.9;
        case OLQualityTierMaximum:     return 1.0;
    }
    return 0.75;
}

- (BOOL)shouldFreezeAtEnergy:(float)energy idle:(BOOL)idle {
    if (_thermalState == NSProcessInfoThermalStateCritical) return YES;
    return idle && energy <= 0.0001f;
}

@end

#pragma mark - Thermal

@implementation OLThermalController {
    NSProcessInfoThermalState _state;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _state = [NSProcessInfo processInfo].thermalState;
    }
    return self;
}

- (NSProcessInfoThermalState)state {
    return [NSProcessInfo processInfo].thermalState;
}

- (BOOL)isCritical {
    return [NSProcessInfo processInfo].thermalState == NSProcessInfoThermalStateCritical;
}

- (void)startObserving {
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(thermalChanged:)
                                                 name:NSProcessInfoThermalStateDidChangeNotification
                                               object:nil];
}

- (void)stopObserving {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)thermalChanged:(NSNotification *)note {
    NSProcessInfoThermalState s = [NSProcessInfo processInfo].thermalState;
    _state = s;
    OLLogWarn(@"thermal state -> %ld", (long)s);
    if (_onChange) _onChange(s);
}

@end

#pragma mark - Power

@implementation OLPowerController

- (BOOL)lowPowerModeEnabled {
    return [NSProcessInfo processInfo].isLowPowerModeEnabled;
}

- (void)startObserving {
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(powerChanged:)
                                                 name:NSProcessInfoPowerStateDidChangeNotification
                                               object:nil];
}

- (void)stopObserving {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)powerChanged:(NSNotification *)note {
    BOOL low = [NSProcessInfo processInfo].isLowPowerModeEnabled;
    OLLogInfo(@"low power mode -> %d", low);
    if (_onChange) _onChange(low);
}

@end

#pragma mark - Monitor

@implementation OLPerformanceMonitor {
    double _emaFrameMs;
    double _emaFPS;
    double _lastFrameTimeMs;
    NSTimeInterval _lastTimestamp;
    NSUInteger _frameCount;
    NSUInteger _droppedFrames;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _emaFrameMs = 0.0;
        _emaFPS = 0.0;
        _lastTimestamp = 0.0;
    }
    return self;
}

- (void)recordFrameWithCPUTime:(NSTimeInterval)cpuTime {
    _frameCount++;
    _lastFrameTimeMs = cpuTime * 1000.0;

    // Exponential moving average: stable readout without storing history.
    const double alpha = 0.08;
    if (_emaFrameMs <= 0.0) {
        _emaFrameMs = _lastFrameTimeMs;
    } else {
        _emaFrameMs = _emaFrameMs * (1.0 - alpha) + _lastFrameTimeMs * alpha;
    }

    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (_lastTimestamp > 0.0) {
        double instant = 1.0 / MAX(now - _lastTimestamp, 0.0001);
        _emaFPS = (_emaFPS <= 0.0) ? instant : (_emaFPS * 0.92 + instant * 0.08);
    }
    _lastTimestamp = now;
}

- (void)recordDroppedFrame {
    _droppedFrames++;
}

- (double)averageFPS { return _emaFPS; }
- (double)averageFrameTimeMs { return _emaFrameMs; }
- (double)lastFrameTimeMs { return _lastFrameTimeMs; }
- (NSUInteger)frameCount { return _frameCount; }
- (NSUInteger)droppedFrames { return _droppedFrames; }

- (void)reset {
    _emaFrameMs = 0.0;
    _emaFPS = 0.0;
    _lastTimestamp = 0.0;
    _frameCount = 0;
    _droppedFrames = 0;
}

@end
