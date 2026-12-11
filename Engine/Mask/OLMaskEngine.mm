// OLMaskEngine.mm

#import "OLMaskEngine.h"
#import "OLLogger.h"
#import <UIKit/UIKit.h>
#import <ImageIO/ImageIO.h>
#import <math.h>

static const NSUInteger kMaxMaskSide = 768;

@implementation OLMaskEngine {
    uint8_t *_buffer;
    NSUInteger _w, _h;
    BOOL _dirty;
    BOOL _hasContent;
    id<MTLTexture> _texture;
    CGSize _imageSize;
}

- (instancetype)initWithImageSize:(CGSize)imageSize {
    self = [super init];
    if (!self) return nil;

    _imageSize = (imageSize.width > 0 && imageSize.height > 0) ? imageSize : CGSizeMake(1125, 2436);
    CGFloat aspect = _imageSize.width / MAX(_imageSize.height, 1.0);

    if (aspect >= 1.0) {
        _w = kMaxMaskSide;
        _h = (NSUInteger)MAX(64.0, round(kMaxMaskSide / aspect));
    } else {
        _h = kMaxMaskSide;
        _w = (NSUInteger)MAX(64.0, round(kMaxMaskSide * aspect));
    }

    _buffer = (uint8_t *)calloc(_w * _h, 1);
    if (!_buffer) return nil;
    _dirty = YES;
    _hasContent = NO;
    return self;
}

- (void)dealloc {
    if (_buffer) free(_buffer);
    _buffer = NULL;
}

- (NSUInteger)pixelWidth { return _w; }
- (NSUInteger)pixelHeight { return _h; }
- (CGSize)imageSize { return _imageSize; }
- (BOOL)hasContent { return _hasContent; }
- (BOOL)isDirty { return _dirty; }

#pragma mark - Bulk operations

- (void)clear {
    memset(_buffer, 0, _w * _h);
    _dirty = YES;
    _hasContent = NO;
}

- (void)invert {
    for (NSUInteger i = 0; i < _w * _h; i++) {
        _buffer[i] = (uint8_t)(255 - _buffer[i]);
    }
    _dirty = YES;
    _hasContent = YES;
}

- (void)featherWithAmount:(float)amount {
    float a = amount;
    if (a < 0.0f) a = 0.0f;
    if (a > 1.0f) a = 1.0f;
    if (a <= 0.001f) return;

    // Separable box blur, two passes: cheap and adequate for a soft edge.
    NSUInteger radius = (NSUInteger)MAX(1.0, a * 0.035 * (double)_w);
    uint8_t *tmp = (uint8_t *)calloc(_w * _h, 1);
    if (!tmp) return;

    for (int pass = 0; pass < 2; pass++) {
        // Horizontal
        for (NSUInteger y = 0; y < _h; y++) {
            uint32_t sum = 0;
            NSUInteger count = 0;
            const uint8_t *row = _buffer + y * _w;
            uint8_t *dst = tmp + y * _w;
            for (NSUInteger x = 0; x <= radius && x < _w; x++) {
                sum += row[x];
                count++;
            }
            for (NSUInteger x = 0; x < _w; x++) {
                dst[x] = (uint8_t)(sum / MAX(count, 1));
                NSUInteger out = x > radius ? x - radius : 0;
                NSUInteger in = x + radius + 1;
                if (x >= radius) { sum -= row[out]; count--; }
                if (in < _w) { sum += row[in]; count++; }
            }
        }
        // Vertical
        for (NSUInteger x = 0; x < _w; x++) {
            uint32_t sum = 0;
            NSUInteger count = 0;
            for (NSUInteger y = 0; y <= radius && y < _h; y++) {
                sum += tmp[y * _w + x];
                count++;
            }
            for (NSUInteger y = 0; y < _h; y++) {
                _buffer[y * _w + x] = (uint8_t)(sum / MAX(count, 1));
                NSUInteger out = y > radius ? y - radius : 0;
                NSUInteger in = y + radius + 1;
                if (y >= radius) { sum -= tmp[out * _w + x]; count--; }
                if (in < _h) { sum += tmp[in * _w + x]; count++; }
            }
        }
    }
    free(tmp);
    _dirty = YES;
    _hasContent = YES;
}

#pragma mark - Painting

- (void)stampAtPoint:(CGPoint)p radius:(float)radius hardness:(float)hardness
             opacity:(float)opacity erase:(BOOL)erase {
    if (!_buffer) return;

    CGFloat rPx = MAX(1.0, radius * (CGFloat)_w);
    CGFloat cx = p.x * (CGFloat)_w;
    CGFloat cy = p.y * (CGFloat)_h;

    NSInteger x0 = (NSInteger)floor(cx - rPx);
    NSInteger x1 = (NSInteger)ceil(cx + rPx);
    NSInteger y0 = (NSInteger)floor(cy - rPx);
    NSInteger y1 = (NSInteger)ceil(cy + rPx);

    if (x1 < 0 || y1 < 0 || x0 >= (NSInteger)_w || y0 >= (NSInteger)_h) return;
    x0 = MAX(x0, 0); y0 = MAX(y0, 0);
    x1 = MIN(x1, (NSInteger)_w - 1); y1 = MIN(y1, (NSInteger)_h - 1);

    const float hard = MIN(MAX(hardness, 0.0f), 0.99f);
    const float inner = rPx * hard;
    const float flow = MIN(MAX(opacity, 0.02f), 1.0f);
    const float invR = 1.0f / (float)rPx;

    for (NSInteger y = y0; y <= y1; y++) {
        for (NSInteger x = x0; x <= x1; x++) {
            float dx = (float)x + 0.5f - (float)cx;
            float dy = (float)y + 0.5f - (float)cy;
            float d = sqrtf(dx * dx + dy * dy);
            if (d > rPx) continue;

            float a;
            if (d <= inner) {
                a = 1.0f;
            } else {
                // Smooth falloff from the hard core to the brush edge.
                float t = (d - inner) * invR / MAX(1.0f - hard, 0.001f);
                a = 1.0f - t;
                a = a * a * (3.0f - 2.0f * a); // smoothstep
            }
            a *= flow;

            uint8_t *px = _buffer + y * _w + x;
            if (erase) {
                float v = (float)*px * (1.0f - a);
                *px = (uint8_t)MAX(0.0f, v);
            } else {
                float v = (float)*px + (255.0f - (float)*px) * a;
                *px = (uint8_t)MIN(255.0f, v);
            }
        }
    }

    _dirty = YES;
    if (!erase) _hasContent = YES;
}

- (void)strokeFrom:(CGPoint)from to:(CGPoint)to radius:(float)radius
          hardness:(float)hardness opacity:(float)opacity erase:(BOOL)erase {
    // Interpolate so fast finger movement cannot leave gaps between stamps.
    CGFloat dx = (to.x - from.x) * (CGFloat)_w;
    CGFloat dy = (to.y - from.y) * (CGFloat)_h;
    CGFloat dist = sqrt(dx * dx + dy * dy);
    CGFloat rPx = MAX(1.0, radius * (CGFloat)_w);
    CGFloat spacing = MAX(1.0, rPx * 0.22);
    NSInteger steps = (NSInteger)ceil(dist / spacing);
    if (steps < 1) steps = 1;
    if (steps > 512) steps = 512;

    for (NSInteger i = 0; i <= steps; i++) {
        CGFloat t = (CGFloat)i / (CGFloat)steps;
        CGPoint p = CGPointMake(from.x + (to.x - from.x) * t,
                                from.y + (to.y - from.y) * t);
        [self stampAtPoint:p radius:radius hardness:hardness opacity:opacity erase:erase];
    }
}

#pragma mark - Analysis

- (CGRect)contentBoundingBox {
    if (!_buffer) return CGRectNull;

    NSInteger minX = (NSInteger)_w, minY = (NSInteger)_h, maxX = -1, maxY = -1;
    const uint8_t threshold = 8;

    for (NSUInteger y = 0; y < _h; y++) {
        const uint8_t *row = _buffer + y * _w;
        for (NSUInteger x = 0; x < _w; x++) {
            if (row[x] > threshold) {
                if ((NSInteger)x < minX) minX = (NSInteger)x;
                if ((NSInteger)x > maxX) maxX = (NSInteger)x;
                if ((NSInteger)y < minY) minY = (NSInteger)y;
                if ((NSInteger)y > maxY) maxY = (NSInteger)y;
            }
        }
    }
    if (maxX < 0 || maxY < 0) return CGRectNull;

    return CGRectMake((CGFloat)minX / (CGFloat)_w,
                      (CGFloat)minY / (CGFloat)_h,
                      (CGFloat)(maxX - minX + 1) / (CGFloat)_w,
                      (CGFloat)(maxY - minY + 1) / (CGFloat)_h);
}

#pragma mark - Images

- (CGImageRef)createMaskImage CF_RETURNS_RETAINED {
    if (!_buffer) return NULL;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, _buffer, _w * _h, NULL);
    if (!provider) { CGColorSpaceRelease(cs); return NULL; }
    CGImageRef img = CGImageCreate(_w, _h, 8, 8, _w, cs,
                                   (CGBitmapInfo)kCGImageAlphaNone,
                                   provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(cs);
    return img;
}

- (CGImageRef)createOverlayImageWithColor:(UIColor *)color
                                     alpha:(CGFloat)alpha CF_RETURNS_RETAINED {
    if (!_buffer) return NULL;

    size_t bytesPerRow = _w * 4;
    uint8_t *rgba = (uint8_t *)calloc(_w * _h * 4, 1);
    if (!rgba) return NULL;

    CGFloat r = 1.0, g = 0.0, b = 0.0, a = 1.0;
    [color getRed:&r green:&g blue:&b alpha:&a];

    for (NSUInteger i = 0; i < _w * _h; i++) {
        uint8_t m = _buffer[i];
        if (m == 0) continue;
        rgba[i * 4 + 0] = (uint8_t)(r * 255.0);
        rgba[i * 4 + 1] = (uint8_t)(g * 255.0);
        rgba[i * 4 + 2] = (uint8_t)(b * 255.0);
        rgba[i * 4 + 3] = (uint8_t)((CGFloat)m * alpha);
    }

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(rgba, _w, _h, 8, bytesPerRow, cs,
                                             kCGImageAlphaPremultipliedLast);
    CGImageRef img = ctx ? CGBitmapContextCreateImage(ctx) : NULL;
    if (ctx) CGContextRelease(ctx);
    CGColorSpaceRelease(cs);
    free(rgba);
    return img;
}

#pragma mark - GPU

- (nullable id<MTLTexture>)textureForDevice:(id<MTLDevice>)device {
    if (!device || !_buffer) return nil;

    if (!_texture || _texture.width != _w || _texture.height != _h) {
        MTLTextureDescriptor *desc =
            [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR8Unorm
                                                               width:_w
                                                              height:_h
                                                           mipmapped:NO];
        desc.usage = MTLTextureUsageShaderRead;
        desc.storageMode = MTLStorageModeShared;
        _texture = [device newTextureWithDescriptor:desc];
        _dirty = YES;
    }
    if (_texture && _dirty) {
        [_texture replaceRegion:MTLRegionMake2D(0, 0, _w, _h)
                    mipmapLevel:0
                      withBytes:_buffer
                    bytesPerRow:_w];
        _dirty = NO;
    }
    return _texture;
}

#pragma mark - Persistence

- (BOOL)loadFromPNGAtPath:(NSString *)path {
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) return NO;
    CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!src) return NO;
    CGImageRef img = CGImageSourceCreateImageAtIndex(src, 0, NULL);
    CFRelease(src);
    if (!img) return NO;

    size_t iw = CGImageGetWidth(img);
    size_t ih = CGImageGetHeight(img);
    if (iw == 0 || ih == 0) { CGImageRelease(img); return NO; }

    // Decode into our own buffer size (the PNG may come from another device).
    uint8_t *tmp = (uint8_t *)calloc(iw * ih, 1);
    if (!tmp) { CGImageRelease(img); return NO; }
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
    CGContextRef ctx = CGBitmapContextCreate(tmp, iw, ih, 8, iw, cs, (CGBitmapInfo)kCGImageAlphaNone);
    if (ctx) {
        CGContextDrawImage(ctx, CGRectMake(0, 0, iw, ih), img);
        CGContextRelease(ctx);
    }
    CGColorSpaceRelease(cs);
    CGImageRelease(img);

    if (!ctx) { free(tmp); return NO; }

    // Nearest-neighbour resample into the canonical mask size. A mask is a
    // soft region, so slight aliasing is invisible after feathering.
    for (NSUInteger y = 0; y < _h; y++) {
        NSUInteger sy = (NSUInteger)((double)y * (double)ih / (double)_h);
        if (sy >= ih) sy = ih - 1;
        for (NSUInteger x = 0; x < _w; x++) {
            NSUInteger sx = (NSUInteger)((double)x * (double)iw / (double)_w);
            if (sx >= iw) sx = iw - 1;
            _buffer[y * _w + x] = tmp[sy * iw + sx];
        }
    }
    free(tmp);

    _dirty = YES;
    _hasContent = [self contentBoundingBox].size.width > 0;
    return YES;
}

- (BOOL)savePNGToPath:(NSString *)path {
    CGImageRef img = [self createMaskImage];
    if (!img) return NO;

    NSURL *url = [NSURL fileURLWithPath:path];
    CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)url,
                                                                 CFSTR("public.png"), 1, NULL);
    if (!dest) { CGImageRelease(img); return NO; }
    CGImageDestinationAddImage(dest, img, NULL);
    BOOL ok = CGImageDestinationFinalize(dest);
    CFRelease(dest);
    CGImageRelease(img);
    return ok;
}

- (NSData *)rawBytes {
    return [NSData dataWithBytes:_buffer length:_w * _h];
}

@end
