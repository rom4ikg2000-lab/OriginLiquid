// OLPreviewView.m

#import "OLPreviewView.h"
#import "OLMetalView.h"
#import "OLMaskEngine.h"
#import "OLProject.h"
#import "OLConfiguration.h"
#import "OLUI.h"
#import "OLL10n.h"
#import <math.h>

@implementation OLPreviewView {
    UILabel *_clockLabel;
    UILabel *_previewTag;
    UIImageView *_maskOverlay;
    UIImageView *_fallbackView;   // CPU preview when Metal is unavailable
    NSTimer *_clockTimer;
    BOOL _visible;
    BOOL _usingCPUFallback;
}


- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;

    self.backgroundColor = [UIColor blackColor];
    self.clipsToBounds = YES;
    self.layer.cornerRadius = 22.0;
    self.layer.cornerCurve = kCACornerCurveContinuous;

    _metalView = [[OLMetalView alloc] initWithFrame:self.bounds];
    _metalView.translatesAutoresizingMaskIntoConstraints = NO;
    _metalView.layer.cornerRadius = 22.0;
    _metalView.layer.cornerCurve = kCACornerCurveContinuous;
    _metalView.clipsToBounds = YES;
    [self addSubview:_metalView];

    _maskOverlay = [UIImageView new];
    _maskOverlay.contentMode = UIViewContentModeScaleAspectFill;
    _maskOverlay.alpha = 0.45;
    _maskOverlay.hidden = YES;
    _maskOverlay.userInteractionEnabled = NO;
    _maskOverlay.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_maskOverlay];

    // Metal returns nil inside the companion app on this jailbreak. Show a
    // real CoreGraphics render of the project instead of an opaque black
    // rectangle; it sits above the Metal canvas and below the mask/clock.
    _fallbackView = [UIImageView new];
    _fallbackView.contentMode = UIViewContentModeScaleAspectFill;
    _fallbackView.clipsToBounds = YES;
    _fallbackView.hidden = YES;
    _fallbackView.userInteractionEnabled = NO;
    _fallbackView.translatesAutoresizingMaskIntoConstraints = NO;
    [self insertSubview:_fallbackView aboveSubview:_metalView];

    _clockLabel = [OLUI labelWithText:@"" size:78 weight:UIFontWeightHeavy];
    _clockLabel.textColor = [UIColor colorWithRed:1.0 green:0.94 blue:0.80 alpha:1.0];
    _clockLabel.font = [UIFont fontWithName:@"HelveticaNeue-CondensedBold" size:86]
        ?: [UIFont systemFontOfSize:86 weight:UIFontWeightHeavy];
    _clockLabel.adjustsFontSizeToFitWidth = YES;
    _clockLabel.minimumScaleFactor = 0.4;
    _clockLabel.textAlignment = NSTextAlignmentCenter;
    _clockLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _clockLabel.userInteractionEnabled = NO;
    [self addSubview:_clockLabel];

    _previewTag = [OLUI labelWithText:OLL(@"editor.preview_label") size:9 weight:UIFontWeightSemibold];
    _previewTag.textColor = [UIColor colorWithWhite:1.0 alpha:0.35];
    _previewTag.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_previewTag];

    [NSLayoutConstraint activateConstraints:@[
        [_metalView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_metalView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_metalView.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_metalView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],

        [_fallbackView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_fallbackView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_fallbackView.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_fallbackView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],

        [_maskOverlay.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_maskOverlay.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_maskOverlay.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_maskOverlay.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],

        [_clockLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:24],
        [_clockLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-24],
        [_clockLabel.topAnchor constraintEqualToAnchor:self.topAnchor constant:52],

        [_previewTag.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
        [_previewTag.topAnchor constraintEqualToAnchor:self.topAnchor constant:14],
    ]];

    [self updateClock];
    return self;
}

- (void)dealloc {
    [_clockTimer invalidate];
}

- (void)setShowsClock:(BOOL)showsClock {
    _showsClock = showsClock;
    _clockLabel.hidden = !showsClock;
    _previewTag.hidden = !showsClock;
    if (showsClock) {
        [self startClockTimer];
    } else {
        [_clockTimer invalidate];
        _clockTimer = nil;
    }
}

- (void)startClockTimer {
    [_clockTimer invalidate];
    // A repeating NSTimer retains its target. With target:self this view could
    // never deallocate. The block-based form captures self weakly instead.
    __weak __typeof__(self) weakSelf = self;
    _clockTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                  repeats:YES
                                                    block:^(NSTimer *timer) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) {
            [timer invalidate];
            return;
        }
        [self updateClock];
    }];
}

- (void)updateClock {
    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"HH:mm";
    _clockLabel.text = [f stringFromDate:[NSDate date]];
}

- (void)setInteractive:(BOOL)interactive {
    _interactive = interactive;
    _metalView.interactive = interactive;
    _metalView.userInteractionEnabled = interactive;
}

// A real (if simplified) CPU render of the wallpaper with a static droplet
// lens. It is not the GPU pipeline and is labelled as CPU preview in the UI;
// its job is to keep the editor usable when Metal is unavailable in the app
// process instead of showing an opaque black rectangle.
- (nullable UIImage *)cpuPreviewForProject:(OLProject *)project {
    NSString *path = project.wallpaperPath;
    UIImage *source = path.length ? [UIImage imageWithContentsOfFile:path] : nil;
    CGImageRef cg = source.CGImage;
    if (!cg) return nil;

    const size_t sw = CGImageGetWidth(cg);
    const size_t sh = CGImageGetHeight(cg);
    if (!sw || !sh || sw > 8192 || sh > 8192) return nil;

    CGFloat targetW = MAX(1.0, self.bounds.size.width);
    CGFloat targetH = MAX(1.0, self.bounds.size.height);
    CGFloat cap = 500.0 / MAX(targetW, targetH);
    if (cap < 1.0) { targetW *= cap; targetH *= cap; }
    const size_t w = (size_t)lround(targetW);
    const size_t h = (size_t)lround(targetH);
    if (!w || !h || w * h > 600000) return nil;

    uint8_t *src = (uint8_t *)calloc(sw * sh * 4, 1);
    uint8_t *dst = (uint8_t *)calloc(w * h * 4, 1);
    if (!src || !dst) { free(src); free(dst); return nil; }

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef sctx = CGBitmapContextCreate(src, sw, sh, 8, sw * 4, cs,
        (CGBitmapInfo)(kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little));
    if (!sctx) { CGColorSpaceRelease(cs); free(src); free(dst); return nil; }
    CGContextDrawImage(sctx, CGRectMake(0, 0, (CGFloat)sw, (CGFloat)sh), cg);
    CGContextRelease(sctx);

    // Aspect-fill mapping, same convention as OLGeometry's view->image map.
    CGFloat scale = MAX((CGFloat)w / (CGFloat)sw, (CGFloat)h / (CGFloat)sh);
    CGFloat dw = (CGFloat)sw * scale;
    CGFloat dh = (CGFloat)sh * scale;
    CGFloat ox = ((CGFloat)w - dw) * 0.5f;
    CGFloat oy = ((CGFloat)h - dh) * 0.5f;

    const float aspect = (float)w / (float)h;
    const float intensity = MAX(0.0f, MIN(1.0f, project.intensity));
    const float refraction = MAX(0.0f, MIN(2.0f, project.refraction));
    const float bulge = MIN(0.15f + 0.55f * project.amplitude, 0.85f);
    const float radius = 0.20f;

    for (size_t y = 0; y < h; y++) {
        const float v = ((float)y + 0.5f) / (float)h;
        for (size_t x = 0; x < w; x++) {
            const float u = ((float)x + 0.5f) / (float)w;
            float iu = (((float)x + 0.5f) - ox) / dw;
            float iv = (((float)y + 0.5f) - oy) / dh;

            const float dx = (u - 0.5f) * aspect;
            const float dy = v - 0.42f;
            const float t = sqrtf(dx * dx + dy * dy) / radius;
            if (t < 1.0f && intensity > 0.01f) {
                const float magnify = 1.0f - 0.17f * bulge * intensity;
                iu = 0.5f + (iu - 0.5f) * magnify;
                iv = 0.42f + (iv - 0.42f) * magnify;
                const float height = sqrtf(MAX(0.0f, 1.0f - t * t));
                iu += dx * height * refraction * 0.02f;
                iv += dy * height * refraction * 0.02f;
            }

            const size_t sx = (size_t)MIN(MAX(0.0f, MIN(1.0f, iu)) * (float)(sw - 1), (float)(sw - 1));
            const size_t sy = (size_t)MIN(MAX(0.0f, MIN(1.0f, iv)) * (float)(sh - 1), (float)(sh - 1));
            memcpy(dst + (y * w + x) * 4, src + (sy * sw + sx) * 4, 4);
        }
    }
    free(src);

    CGContextRef dctx = CGBitmapContextCreate(dst, w, h, 8, w * 4, cs,
        (CGBitmapInfo)(kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little));
    CGColorSpaceRelease(cs);
    if (!dctx) { free(dst); return nil; }
    CGImageRef out = CGBitmapContextCreateImage(dctx);
    CGContextRelease(dctx);
    free(dst);
    if (!out) return nil;
    UIImage *image = [UIImage imageWithCGImage:out];
    CGImageRelease(out);
    return image;
}

- (void)updateFallbackForProject:(OLProject *)project {
    BOOL gpuOK = [_metalView hasRenderableContent];
    _usingCPUFallback = !gpuOK;
    _fallbackView.hidden = gpuOK;
    if (!gpuOK) {
        UIImage *image = [self cpuPreviewForProject:project];
        _fallbackView.image = image;
        if (!image) _fallbackView.hidden = YES;
    } else {
        _fallbackView.image = nil;
    }
    _previewTag.text = _usingCPUFallback
        ? [OLL(@"editor.preview_label") stringByAppendingString:@" · CPU"]
        : OLL(@"editor.preview_label");
}

- (void)loadProject:(OLProject *)project config:(OLConfiguration *)config {
    [_metalView applyProject:project config:config];
    [self updateFallbackForProject:project];
}

- (void)refreshParameters:(OLProject *)project config:(OLConfiguration *)config {
    [_metalView applyLiveParameters:project config:config];
    if (_usingCPUFallback) [self updateFallbackForProject:project];
}

- (void)setEngineVisible:(BOOL)visible {
    _visible = visible;
    [_metalView setEngineVisible:visible];
}

- (void)requestRedraw {
    [_metalView requestRedraw];
}

- (void)setMaskEngine:(OLMaskEngine *)maskEngine {
    _maskEngine = maskEngine;
    [_metalView setMaskEngine:maskEngine];
    [self refreshMaskOverlay];
}

- (void)refreshMaskOverlay {
    if (!_maskOverlay) return;
    if (!_maskEngine || !_maskEngine.hasContent) {
        _maskOverlay.image = nil;
        return;
    }
    CGImageRef overlay = [_maskEngine createOverlayImageWithColor:[UIColor redColor] alpha:0.55];
    if (overlay) {
        _maskOverlay.image = [UIImage imageWithCGImage:overlay];
        CGImageRelease(overlay);
    }
}

- (void)setShowsMaskOverlay:(BOOL)showsMaskOverlay {
    _showsMaskOverlay = showsMaskOverlay;
    _maskOverlay.hidden = !showsMaskOverlay;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    // Keep the mask overlay aligned with the aspect-fill crop of the renderer.
    _maskOverlay.contentMode = UIViewContentModeScaleAspectFill;
}

@end
