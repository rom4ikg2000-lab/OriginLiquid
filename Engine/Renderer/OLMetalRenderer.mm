// OLMetalRenderer.mm

#import "OLMetalRenderer.h"
#import "OLShaderLibrary.h"
#import "OLLogger.h"
#import <MetalKit/MetalKit.h>

// GPU budget: a wallpaper larger than this is downscaled. The display is
// 1125x2436 on the target device, so there is no visual gain beyond ~2436 px
// on the long edge, and memory stays well under the 50 MB goal.
static const CGFloat kMaxWallpaperSide = 2436.0;

@implementation OLMetalRenderer {
    id<MTLDevice> _device;
    id<MTLCommandQueue> _queue;
    id<MTLRenderPipelineState> _pipeline;
    id<MTLTexture> _wallpaper;
    id<MTLTexture> _mask;
    id<MTLTexture> _placeholder;      // dark fallback for a missing wallpaper
    id<MTLTexture> _maskPlaceholder;  // white: "no mask" must mean full effect
    MTLPixelFormat _pixelFormat;
    CGSize _imageSize;
    BOOL _ready;
}

- (nullable instancetype)initWithDevice:(id<MTLDevice>)device
                            pixelFormat:(MTLPixelFormat)pixelFormat
                                  error:(NSError **)error {
    self = [super init];
    if (!self) return nil;

    if (!device) {
        if (error) *error = [self errorWithCode:1 message:@"Metal is unavailable on this device"];
        return nil;
    }
    _device = device;
    _pixelFormat = pixelFormat;

    _queue = [device newCommandQueue];
    if (!_queue) {
        if (error) *error = [self errorWithCode:2 message:@"Could not create a Metal command queue"];
        return nil;
    }

    NSError *libError = nil;
    id<MTLLibrary> library = [OLShaderLibrary sharedLibraryForDevice:device error:&libError];
    if (!library) {
        if (error) *error = libError ?: [self errorWithCode:3 message:@"Shader compilation failed"];
        return nil;
    }

    id<MTLFunction> vertexFn = [library newFunctionWithName:@"ol_vertex"];
    id<MTLFunction> fragmentFn = [library newFunctionWithName:@"ol_fragment"];
    if (!vertexFn || !fragmentFn) {
        if (error) *error = [self errorWithCode:4 message:@"Shader entry points are missing"];
        return nil;
    }

    MTLRenderPipelineDescriptor *desc = [MTLRenderPipelineDescriptor new];
    desc.vertexFunction = vertexFn;
    desc.fragmentFunction = fragmentFn;
    desc.colorAttachments[0].pixelFormat = pixelFormat;
    desc.colorAttachments[0].blendingEnabled = NO;

    NSError *pipeError = nil;
    _pipeline = [device newRenderPipelineStateWithDescriptor:desc error:&pipeError];
    if (!_pipeline) {
        if (error) *error = pipeError ?: [self errorWithCode:5 message:@"Render pipeline creation failed"];
        return nil;
    }

    // 1x1 fallbacks so the shader always has a valid binding. The mask one
    // MUST be white: the public contract of setMaskTexture: is that nil means
    // "no mask" / full-image effect. Using the dark wallpaper fallback here
    // silently reduced coverage to ~7% and made the effect invisible.
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                                                width:1 height:1 mipmapped:NO];
    d.usage = MTLTextureUsageShaderRead;
    _placeholder = [device newTextureWithDescriptor:d];
    _maskPlaceholder = [device newTextureWithDescriptor:d];
    uint8_t dark[4] = { 18, 18, 20, 255 };
    uint8_t white[4] = { 255, 255, 255, 255 };
    if (_placeholder) {
        [_placeholder replaceRegion:MTLRegionMake2D(0, 0, 1, 1)
                        mipmapLevel:0
                          withBytes:dark
                        bytesPerRow:4];
    }
    if (_maskPlaceholder) {
        [_maskPlaceholder replaceRegion:MTLRegionMake2D(0, 0, 1, 1)
                            mipmapLevel:0
                              withBytes:white
                            bytesPerRow:4];
    }

    _ready = YES;
    OLLogInfo(@"renderer ready (pixelFormat=%lu, gpu=%@)",
              (unsigned long)pixelFormat, device.name);
    return self;
}

- (BOOL)ready { return _ready; }
- (CGSize)imageSize { return _imageSize; }

- (NSUInteger)estimatedTextureBytes {
    NSUInteger total = 0;
    if (_wallpaper) total += _wallpaper.width * _wallpaper.height * 4;
    if (_mask) total += _mask.width * _mask.height;
    return total;
}

- (NSString *)pipelineDescription {
    return [NSString stringWithFormat:@"pipeline=%dx%d srgb=%d",
            (int)_imageSize.width, (int)_imageSize.height,
            (int)(_pixelFormat == MTLPixelFormatBGRA8Unorm_sRGB)];
}

#pragma mark - Textures

// Always redraw, even when no downscale is needed. UIImage.CGImage ignores
// EXIF orientation, and a camera photo often carries it; drawing through
// UIKit normalises orientation and the colour space before the raw upload.
- (nullable UIImage *)downscaledImage:(UIImage *)image {
    CGSize size = image.size;
    if (size.width <= 0 || size.height <= 0) return nil;
    CGFloat longest = MAX(size.width, size.height);
    CGSize target = size;
    if (longest > kMaxWallpaperSide) {
        CGFloat scale = kMaxWallpaperSide / longest;
        target = CGSizeMake(floor(size.width * scale), floor(size.height * scale));
    }
    if (target.width < 1.0 || target.height < 1.0) return nil;

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = YES;
    fmt.scale = 1.0;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:target format:fmt];
    if (!renderer) return nil;
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [image drawInRect:CGRectMake(0, 0, target.width, target.height)];
    }];
}

// Decode + upload by hand, the same way OLMaskEngine uploads its mask.
//
// MTKTextureLoader's newTextureWithCGImage: is not usable here: on 0.2.7 the
// device reported "Image decoding failed" in SpringBoard even though UIImage
// produced a CGImage and the JPEG was readable. That failure happens inside
// ImageIO, which MTKTextureLoader calls internally; it is not a Metal limit.
// Drawing into our own BGRA8 bitmap and calling replaceRegion: removes that
// whole layer of indirection and gives deterministic behaviour.
- (nullable id<MTLTexture>)textureFromCGImage:(CGImageRef)cg error:(NSError **)error {
    size_t w = CGImageGetWidth(cg);
    size_t h = CGImageGetHeight(cg);
    if (w == 0 || h == 0 || w > 16384 || h > 16384) {
        if (error) {
            *error = [self errorWithCode:7
                                 message:[NSString stringWithFormat:
                                          @"Implausible wallpaper dimensions %zux%zu", w, h]];
        }
        return nil;
    }

    MTLTextureDescriptor *desc =
        [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm_sRGB
                                                          width:w height:h mipmapped:NO];
    desc.usage = MTLTextureUsageShaderRead;
    desc.storageMode = MTLStorageModeShared;
    id<MTLTexture> tex = [_device newTextureWithDescriptor:desc];
    if (!tex) {
        if (error) *error = [self errorWithCode:8 message:@"Could not allocate wallpaper texture"];
        return nil;
    }

    const size_t bytesPerRow = w * 4;
    void *buffer = calloc(h, bytesPerRow);
    if (!buffer) {
        if (error) *error = [self errorWithCode:9 message:@"Could not allocate wallpaper bitmap"];
        return nil;
    }

    // Premultiplied-first + byte-order-32-little lays the bytes out as B,G,R,A,
    // which is exactly MTLPixelFormatBGRA8Unorm_sRGB.
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(buffer, w, h, 8, bytesPerRow, cs,
        (CGBitmapInfo)(kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little));
    CGColorSpaceRelease(cs);
    if (!ctx) {
        free(buffer);
        if (error) *error = [self errorWithCode:10 message:@"Could not create wallpaper bitmap context"];
        return nil;
    }

    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, CGRectMake(0, 0, (CGFloat)w, (CGFloat)h), cg);
    CGContextRelease(ctx);

    [tex replaceRegion:MTLRegionMake2D(0, 0, w, h)
           mipmapLevel:0
             withBytes:buffer
           bytesPerRow:bytesPerRow];
    free(buffer);
    return tex;
}

- (BOOL)setWallpaperImage:(nullable UIImage *)image error:(NSError **)error {
    if (!image) {
        _wallpaper = nil;
        _imageSize = CGSizeZero;
        return YES;
    }

    UIImage *prepared = [self downscaledImage:image] ?: image;
    CGImageRef cg = prepared.CGImage;
    if (!cg) {
        if (error) *error = [self errorWithCode:6 message:@"Wallpaper has no decodable bitmap"];
        return NO;
    }

    NSError *uploadError = nil;
    id<MTLTexture> tex = [self textureFromCGImage:cg error:&uploadError];
    if (!tex) {
        OLLogError(@"wallpaper upload failed: %@", uploadError.localizedDescription);
        if (error) *error = uploadError;
        return NO;
    }
    _wallpaper = tex;
    _imageSize = CGSizeMake(tex.width, tex.height);
    OLLogInfo(@"wallpaper uploaded %lux%lu (%.1f MB)", (unsigned long)tex.width,
              (unsigned long)tex.height, (double)(tex.width * tex.height * 4) / 1048576.0);
    return YES;
}

- (BOOL)hasWallpaper { return _wallpaper != nil; }

- (void)setMaskTexture:(nullable id<MTLTexture>)mask {
    _mask = mask;
}

#pragma mark - Draw

- (void)renderWithUniforms:(const OLUniforms *)uniforms
                  drawable:(id<CAMetalDrawable>)drawable {
    if (!_ready || !drawable || !uniforms || !_pipeline) return;

    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = drawable.texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0.0, 0.0, 0.0, 1.0);

    id<MTLCommandBuffer> cb = [_queue commandBuffer];
    if (!cb) return;

    id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:pass];
    if (!enc) return;

    [enc setRenderPipelineState:_pipeline];
    [enc setFragmentBytes:uniforms length:sizeof(OLUniforms) atIndex:0];
    [enc setFragmentTexture:(_wallpaper ?: _placeholder) atIndex:0];
    [enc setFragmentTexture:(_mask ?: _maskPlaceholder) atIndex:1];
    [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [enc endEncoding];

    [cb presentDrawable:drawable];
    [cb commit];
}

#pragma mark - Helpers

- (NSError *)errorWithCode:(NSInteger)code message:(NSString *)message {
    return [NSError errorWithDomain:@"OriginLiquid.Renderer"
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

@end
