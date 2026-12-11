// OLMaskEngine.h
// Single-channel (grayscale) effect mask with brush painting.
//
// The mask is stored in *image* UV space so it stays glued to the photo when
// the preview is resized or the crop changes (spec §11). Values:
//   0   = no effect
//   255 = full effect
//
// All coordinates accepted by this class are normalized (0..1) in image space.

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>

NS_ASSUME_NONNULL_BEGIN

@interface OLMaskEngine : NSObject

// The mask resolution is derived from the image aspect ratio, capped so that
// a mask never costs more than ~1 MB of RAM.
- (instancetype)initWithImageSize:(CGSize)imageSize;

@property (nonatomic, readonly) NSUInteger pixelWidth;
@property (nonatomic, readonly) NSUInteger pixelHeight;
@property (nonatomic, readonly) CGSize imageSize;

@property (nonatomic, readonly) BOOL hasContent;
@property (nonatomic, readonly) BOOL isDirty;   // needs re-upload to the GPU

- (void)clear;
- (void)invert;
- (void)featherWithAmount:(float)amount;   // 0..1

// Painting. `radius` is normalized against the image width.
- (void)stampAtPoint:(CGPoint)p radius:(float)radius hardness:(float)hardness
             opacity:(float)opacity erase:(BOOL)erase;
- (void)strokeFrom:(CGPoint)from to:(CGPoint)to radius:(float)radius
          hardness:(float)hardness opacity:(float)opacity erase:(BOOL)erase;

// Bounding box of the non-zero region in normalized image coordinates.
// Returns CGRectNull when the mask is empty.
- (CGRect)contentBoundingBox;

- (CGImageRef _Nullable)createMaskImage CF_RETURNS_RETAINED;
- (CGImageRef _Nullable)createOverlayImageWithColor:(UIColor *)color
                                              alpha:(CGFloat)alpha CF_RETURNS_RETAINED;

// Uploads (or re-uploads when dirty) a r8Unorm texture.
- (nullable id<MTLTexture>)textureForDevice:(id<MTLDevice>)device;

- (BOOL)loadFromPNGAtPath:(NSString *)path;
- (BOOL)savePNGToPath:(NSString *)path;

// Copies raw bytes for unit testing / diagnostics.
- (NSData *)rawBytes;

@end

NS_ASSUME_NONNULL_END
