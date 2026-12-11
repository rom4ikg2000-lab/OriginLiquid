// OLPreviewView.h
// Lock-screen-shaped preview: Metal canvas + decorative clock + mask overlay.
//
// The clock here is explicitly decorative and labelled as such: OriginLiquid
// does not replace the system clock.

#import <UIKit/UIKit.h>

@class OLProject;
@class OLConfiguration;
@class OLMaskEngine;
@class OLMetalView;

NS_ASSUME_NONNULL_BEGIN

@interface OLPreviewView : UIView

@property (nonatomic, strong, readonly) OLMetalView *metalView;
@property (nonatomic, strong, nullable) OLMaskEngine *maskEngine;

@property (nonatomic) BOOL showsClock;
@property (nonatomic) BOOL showsMaskOverlay;
@property (nonatomic) BOOL interactive;

@property (nonatomic, copy, nullable) void (^onStats)(double fps, double frameMs);

- (void)loadProject:(OLProject *)project config:(OLConfiguration *)config;
- (void)refreshParameters:(OLProject *)project config:(OLConfiguration *)config;
- (void)setEngineVisible:(BOOL)visible;
- (void)refreshMaskOverlay;
- (void)requestRedraw;

@end

NS_ASSUME_NONNULL_END
