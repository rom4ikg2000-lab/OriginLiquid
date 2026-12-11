// OLPerformance.h
// Adaptive frame rate, thermal and power policy, and frame statistics.
// These are policy objects only — they never touch Metal directly.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, OLQualityTier) {
    OLQualityTierBattery = 0,
    OLQualityTierBalanced,
    OLQualityTierPerformance,
    OLQualityTierMaximum,
};

#pragma mark - Adaptive FPS

@interface OLAdaptiveFPS : NSObject

@property (nonatomic) OLQualityTier tier;
@property (nonatomic) BOOL lowPowerMode;
@property (nonatomic) NSProcessInfoThermalState thermalState;

// Frame rate for the current situation.
// energy is the physics energy metric (0 when at rest).
- (NSInteger)targetFPSForEnergy:(float)energy active:(BOOL)active;

// CoreMotion update rate in Hz.
- (NSInteger)motionRateHzForEnergy:(float)energy active:(BOOL)active;

// Internal render scale (dynamic resolution) for the given situation.
- (CGFloat)renderScaleForEnergy:(float)energy;

// True when the engine should stop issuing frames entirely.
- (BOOL)shouldFreezeAtEnergy:(float)energy idle:(BOOL)idle;

@end

#pragma mark - Thermal

@interface OLThermalController : NSObject

@property (nonatomic, readonly) NSProcessInfoThermalState state;
@property (nonatomic, readonly) BOOL isCritical;

// Called on the main thread whenever the thermal state changes.
@property (nonatomic, copy, nullable) void (^onChange)(NSProcessInfoThermalState state);

- (void)startObserving;
- (void)stopObserving;

@end

#pragma mark - Power

@interface OLPowerController : NSObject

@property (nonatomic, readonly) BOOL lowPowerModeEnabled;
@property (nonatomic, copy, nullable) void (^onChange)(BOOL enabled);

- (void)startObserving;
- (void)stopObserving;

@end

#pragma mark - Monitor

@interface OLPerformanceMonitor : NSObject

- (void)recordFrameWithCPUTime:(NSTimeInterval)cpuTime;
- (void)recordDroppedFrame;

@property (nonatomic, readonly) double averageFPS;
@property (nonatomic, readonly) double averageFrameTimeMs;
@property (nonatomic, readonly) double lastFrameTimeMs;
@property (nonatomic, readonly) NSUInteger frameCount;
@property (nonatomic, readonly) NSUInteger droppedFrames;

- (void)reset;

@end

NS_ASSUME_NONNULL_END
