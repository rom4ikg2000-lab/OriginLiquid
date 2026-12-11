// OLMotionController.h
// CoreMotion input with an adaptive sampling rate. Stops completely when the
// engine is suspended — a running gyro is the fastest way to drain a battery.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OLMotionController : NSObject

// gx/gy: gravity vector xy normalized to roughly -1..1.
// shake: > 0 when a strong user acceleration was detected this sample.
@property (nonatomic, copy, nullable) void (^onSample)(float gx, float gy, float shake);

- (BOOL)startWithRateHz:(NSInteger)hz error:(NSError **)error;
- (void)setRateHz:(NSInteger)hz;
- (void)stop;

@property (nonatomic, readonly) BOOL running;
@property (nonatomic, readonly) NSInteger rateHz;

@end

NS_ASSUME_NONNULL_END
