// OLLifecycle.h
// Lock / screen state observation using public Darwin notifications only.
//
// No private SpringBoard class is hooked to obtain this information, which is
// what makes the lifecycle handling safe on any jailbroken iOS 16 install.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OLLifecycle : NSObject

// Called on the main queue.
@property (nonatomic, copy, nullable) void (^onLockStateChange)(BOOL locked);
@property (nonatomic, copy, nullable) void (^onBlankStateChange)(BOOL blanked);

- (void)start;
- (void)stop;

@property (nonatomic, readonly) BOOL isLocked;
@property (nonatomic, readonly) BOOL isBlanked;

@end

NS_ASSUME_NONNULL_END
