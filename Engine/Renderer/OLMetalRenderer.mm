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
    id<MTLTexture> _placeholder;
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

    // 1x1 neutral texture used before a wallpaper is assigned, so the shader
    // always has a valid binding.
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                                                width:1 height:1 mipmapped:NO];
    d.usage = MTLTextureUsageShaderRead;
    _placeholder = [device newTextureWithDescriptor:d];
    uint8_t px[4] = { 18, 18, 20, 255 };
    if (_placeholder) {
        [_placeholder replaceRegion:MTLRegionMake2D(0, 0, 1, 1)
                        mipmapLevel:0
                          withBytes:px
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

- (nullable UIImage *)downscaledImage:(UIImage *)image {
    CGSize size = image.size;
    if (size.width <= 0 || size.height <= 0) return nil;
    CGFloat longest = MAX(size.width, size.height);
    if (longest <= kMaxWallpaperSide) return image;

    CGFloat scale = kMaxWallpaperSide / longest;
    CGSize target = CGSizeMake(floor(size.width * scale), floor(size.height * scale));

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = YES;
    fmt.scale = 1.0;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:target format:fmt];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [image drawInRect:CGRectMake(0, 0, target.width, target.height)];
    }];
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

    MTKTextureLoader *loader = [[MTKTextureLoader alloc] initWithDevice:_device];
    NSDictionary *options = @{
        MTKTextureLoaderOptionSRGB: @YES,
        MTKTextureLoaderOptionTextureUsage: @(MTLTextureUsageShaderRead),
        MTKTextureLoaderOptionTextureStorageMode: @(MTLStorageModeShared),
        MTKTextureLoaderOptionGenerateMipmaps: @NO,
    };
    NSError *loadError = nil;
    id<MTLTexture> tex = [loader newTextureWithCGImage:cg options:options error:&loadError];
    if (!tex) {
        OLLogError(@"wallpaper upload failed: %@", loadError.localizedDescription);
        if (error) *error = loadError;
        return NO;
    }
    _wallpaper = tex;
    _imageSize = CGSizeMake(tex.width, tex.height);
    OLLogInfo(@"wallpaper uploaded %lux%lu (%.1f MB)", (unsigned long)tex.width,
              (unsigned long)tex.height, (double)(tex.width * tex.height * 4) / 1048576.0);
    return YES;
}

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
    [enc setFragmentTexture:(_mask ?: _placeholder) atIndex:1];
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
