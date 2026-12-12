// OLMetalRenderer.h
// Owns the Metal objects: device-independent pipeline, wallpaper texture,
// mask texture and the single uniform payload. Stateless with respect to
// physics — the caller supplies OLUniforms each frame.

#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <UIKit/UIKit.h>
#import "OLUniforms.h"

NS_ASSUME_NONNULL_BEGIN

@interface OLMetalRenderer : NSObject

- (nullable instancetype)initWithDevice:(id<MTLDevice>)device
                            pixelFormat:(MTLPixelFormat)pixelFormat
                                  error:(NSError **)error NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly) BOOL ready;
@property (nonatomic, readonly) CGSize imageSize;
@property (nonatomic, readonly) NSUInteger estimatedTextureBytes;

// NO until a wallpaper image was decoded and uploaded successfully. The
// caller uses this to avoid attaching an opaque layer with no real content.
@property (nonatomic, readonly) BOOL hasWallpaper;

// Decodes, downsizes to a sane GPU budget and uploads the wallpaper.
// Returns NO if the image cannot be decoded; the previous texture is kept.
- (BOOL)setWallpaperImage:(nullable UIImage *)image error:(NSError **)error;

// Grayscale mask; nil means "no mask" (full-image effect).
- (void)setMaskTexture:(nullable id<MTLTexture>)mask;

// Uploads the uniform payload and encodes one full-screen pass.
- (void)renderWithUniforms:(const OLUniforms *)uniforms
                  drawable:(id<CAMetalDrawable>)drawable;

// Diagnostics.
- (NSString *)pipelineDescription;

@end

NS_ASSUME_NONNULL_END
