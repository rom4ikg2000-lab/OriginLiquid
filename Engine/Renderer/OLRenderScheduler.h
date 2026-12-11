// OLRenderScheduler.h
// Thin CADisplayLink wrapper: variable frame rate, clean start/stop.
// The display link is the only thing that keeps the GPU awake, so it is
// stopped completely whenever the engine is not rendering.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OLRenderScheduler : NSObject

- (instancetype)initWithTarget:(id)target selector:(SEL)selector NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic) NSInteger preferredFPS;   // 15 / 20 / 30 / 60
@property (nonatomic, readonly) BOOL running;
@property (nonatomic, readonly) NSTimeInterval lastTimestamp;

- (void)start;
- (void)stop;

@end

NS_ASSUME_NONNULL_END
