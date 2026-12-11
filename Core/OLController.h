// OLController.h
// SpringBoard-side orchestrator: configuration, lifecycle, attach/detach of
// the lock screen layer. All work happens on the main queue.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OLController : NSObject

+ (instancetype)sharedController;

// Entry point, called once from the tweak constructor.
- (void)start;

// Re-reads configuration.json and re-applies it without a respring.
- (void)reloadConfiguration;

// Detaches the layer and stops everything.
- (void)teardown;

@property (nonatomic, readonly) BOOL layerAttached;
@property (nonatomic, copy, readonly) NSString *statusLine;

@end

NS_ASSUME_NONNULL_END
