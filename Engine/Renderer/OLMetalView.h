// OLMetalView.h
// The renderer host: owns the CAMetalLayer, the display link, the physics
// engine, the motion controller and the performance policy.
//
// Used both by the companion app (interactive preview) and by SpringBoard
// (lock screen layer, where interaction is disabled so system gestures are
// never intercepted).

#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import "OLUniforms.h"

@class OLProject;
@class OLConfiguration;
@class OLMaskEngine;
@class OLMetalRenderer;

NS_ASSUME_NONNULL_BEGIN

@interface OLMetalView : UIView

@property (nonatomic, strong, readonly, nullable) OLMetalRenderer *renderer;

// YES only in the companion app: allows touch ripples.
@property (nonatomic) BOOL interactive;
@property (nonatomic) BOOL motionEnabled;

// Forces a redraw on the next tick even if the physics is at rest.
- (void)requestRedraw;

// Diagnostics / UI hooks.
@property (nonatomic, copy, nullable) void (^onFrameStats)(double fps, double frameMs);
@property (nonatomic, copy, nullable) void (^onEngineStateChange)(NSString *stateName);

// Creates the Metal device and pipeline. Safe to call repeatedly.
- (BOOL)setupIfNeeded:(NSError **)error;

// Full (re)load: wallpaper + parameters + mask.
- (void)applyProject:(OLProject *)project config:(OLConfiguration *)config;

// NO when no wallpaper bitmap was decoded. The lock-screen integration must
// check this before inserting the layer: it is opaque, so a missing texture
// would cover the real wallpaper with a dark placeholder.
- (BOOL)hasRenderableContent;

// Cheap parameter refresh for slider edits (no texture reload).
- (void)applyLiveParameters:(OLProject *)project config:(OLConfiguration *)config;

- (void)setMaskEngine:(nullable OLMaskEngine *)engine;

// Starts/stops the whole engine (link + sensors + rendering).
- (void)setEngineVisible:(BOOL)visible;
- (void)shutdownEngine;

// Editor interaction.
- (void)pokeAtNormalizedPoint:(CGPoint)point;

// Diagnostics.
@property (nonatomic, readonly) NSInteger currentFPS;
@property (nonatomic, readonly) double frameTimeMs;
@property (nonatomic, readonly) NSInteger activeRipples;
@property (nonatomic, readonly) NSString *engineStateName;
@property (nonatomic, readonly) NSUInteger textureMemoryBytes;

@end

NS_ASSUME_NONNULL_END
