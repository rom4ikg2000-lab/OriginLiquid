// OLMetalView.mm
// Engine host. This is where the state machine, adaptive FPS, idle freeze and
// sensor lifecycle actually meet.

#import "OLMetalView.h"
#import "OLMetalRenderer.h"
#import "OLRenderScheduler.h"
#import "OLMotionController.h"
#import "OLMaskEngine.h"
#import "OLPerformance.h"
#import "OLProject.h"
#import "OLConfiguration.h"
#import "OLConstants.h"
#import "OLLogger.h"
#import "OLCompatibility.h"

#include "OLPhysicsEngine.h"
#include "OLGeometry.h"
#include "OLStateMachine.h"
#include "OLInputFilter.h"

using namespace ol;


@interface OLMetalView ()
- (void)tick:(CADisplayLink *)link;
- (void)freezeForReason:(StateReason)reason state:(EngineState)target;
- (void)renderFrameWithDelta:(float)dt;
- (void)buildUniforms:(OLUniforms *)u delta:(float)dt;
- (void)updateDrawableSize;
- (void)startMotionIfNeeded;
- (void)updatePolicyForEnergy:(float)energy active:(BOOL)active;
- (void)notifyState;
- (void)handleMotionSampleX:(float)gx y:(float)gy shake:(float)shake;
@end

@implementation OLMetalView {
    CAMetalLayer *_metalLayer;
    id<MTLDevice> _device;
    OLMetalRenderer *_renderer;

    OLRenderScheduler *_scheduler;
    OLMotionController *_motion;
    OLAdaptiveFPS *_adaptive;
    OLThermalController *_thermal;
    OLPowerController *_power;
    OLPerformanceMonitor *_monitor;

    PhysicsEngine _physics;
    InputFilter _filter;
    StateMachine _state;

    OLProject *_project;
    OLConfiguration *_config;
    OLMaskEngine *_maskEngine;

    NSTimeInterval _lastTick;
    BOOL _needsFrame;
    BOOL _visible;
    BOOL _ready;
    BOOL _renderScaleDirty;
    NSTimeInterval _lastPolicyUpdate;
    NSInteger _appliedMotionRate;
    CGRect _maskBBox;
    BOOL _hasDrawnOnce;
    CGSize _lastDrawableSize;
    float _lastTiltX;
    float _lastTiltY;
}

+ (Class)layerClass {
    return [CAMetalLayer class];
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        [self commonInit];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    self = [super initWithCoder:coder];
    if (self) {
        [self commonInit];
    }
    return self;
}

- (void)commonInit {
    self.opaque = YES;
    self.backgroundColor = [UIColor blackColor];
    self.userInteractionEnabled = NO;   // enabled explicitly in the editor
    self.clipsToBounds = YES;

    _metalLayer = (CAMetalLayer *)self.layer;
    _metalLayer.opaque = YES;
    _metalLayer.framebufferOnly = YES;
    _metalLayer.presentsWithTransaction = NO;
    _metalLayer.allowsNextDrawableTimeout = NO;

    _scheduler = [[OLRenderScheduler alloc] initWithTarget:self selector:@selector(tick:)];
    _scheduler.preferredFPS = 30;
    _motion = [OLMotionController new];
    _adaptive = [OLAdaptiveFPS new];
    _thermal = [OLThermalController new];
    _power = [OLPowerController new];
    _monitor = [OLPerformanceMonitor new];

    _maskBBox = CGRectNull;
    _appliedMotionRate = 0;
    _state.setState(EngineState::Disabled, StateReason::ConfigDisabled);

    __weak __typeof__(self) weakSelf = self;
    _thermal.onChange = ^(NSProcessInfoThermalState s) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        self->_adaptive.thermalState = s;
        if (s == NSProcessInfoThermalStateCritical) {
            // Critical: stop animating entirely rather than cook the device.
            [self freezeForReason:StateReason::ThermalCritical state:EngineState::ThermalLimited];
        } else {
            [self requestRedraw];
        }
    };
    _power.onChange = ^(BOOL low) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        self->_adaptive.lowPowerMode = low;
        [self requestRedraw];
    };
    _motion.onSample = ^(float gx, float gy, float shake) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        [self handleMotionSampleX:gx y:gy shake:shake];
    };
}

- (void)dealloc {
    [_scheduler stop];
    [_motion stop];
    [_thermal stopObserving];
    [_power stopObserving];
}

#pragma mark - Setup

- (BOOL)setupIfNeeded:(NSError **)error {
    if (_ready) return YES;

    NSString *how = nil;
    _device = [OLCompatibility defaultDeviceWithMethod:&how];
    if (!_device) {
        _state.setState(EngineState::Error, StateReason::MetalFailure);
        if (error) {
            *error = [NSError errorWithDomain:@"OriginLiquid" code:100
                                    userInfo:@{NSLocalizedDescriptionKey:
                                        [NSString stringWithFormat:@"no Metal device (%@)", how ?: @"?"]}];
        }
        OLLogError(@"no Metal device: %@", how ?: @"?");
        return NO;
    }
    OLLogInfo(@"Metal device ready: %@ via %@", _device.name ?: @"?", how ?: @"?");

    // sRGB everywhere: sampling and writing are converted by the hardware, so
    // the lighting maths happens in linear space.
    MTLPixelFormat fmt = MTLPixelFormatBGRA8Unorm_sRGB;
    _metalLayer.pixelFormat = fmt;

    NSError *rendererError = nil;
    _renderer = [[OLMetalRenderer alloc] initWithDevice:_device pixelFormat:fmt error:&rendererError];
    if (!_renderer) {
        _state.setState(EngineState::Error, StateReason::MetalFailure);
        if (error) *error = rendererError;
        OLLogError(@"renderer init failed: %@", rendererError.localizedDescription);
        return NO;
    }

    [_thermal startObserving];
    [_power startObserving];
    _adaptive.thermalState = _thermal.state;
    _adaptive.lowPowerMode = _power.lowPowerModeEnabled;

    _state.setState(EngineState::Initializing, StateReason::None);
    _state.setState(EngineState::VisibleIdle, StateReason::None);
    _ready = YES;
    [self notifyState];

    [self updateDrawableSize];
    return YES;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateDrawableSize];
}

- (void)updateDrawableSize {
    if (!_metalLayer) return;
    CGFloat scale = self.window.screen.scale > 0 ? self.window.screen.scale : 3.0;
    CGFloat renderScale = [_adaptive renderScaleForEnergy:_physics.energy()];
    CGSize px = CGSizeMake(MAX(1.0, self.bounds.size.width * scale * renderScale),
                           MAX(1.0, self.bounds.size.height * scale * renderScale));
    if (CGSizeEqualToSize(px, _lastDrawableSize)) return;
    _lastDrawableSize = px;
    _metalLayer.drawableSize = px;
    _renderScaleDirty = NO;
    [self requestRedraw];
}

#pragma mark - Project

- (void)applyProject:(OLProject *)project config:(OLConfiguration *)config {
    _project = project ?: [OLProject defaultProject];
    _config = config ?: [OLConfiguration sharedConfiguration];
    [_project sanitize];

    if (!_ready && ![self setupIfNeeded:nil]) return;

    UIImage *image = nil;
    if (_project.wallpaperPath.length) {
        image = [UIImage imageWithContentsOfFile:_project.wallpaperPath];
        if (!image) {
            OLLogWarn(@"wallpaper missing: %@", _project.wallpaperPath);
        }
    }
    if (image) {
        NSError *err = nil;
        if (![_renderer setWallpaperImage:image error:&err]) {
            OLLogError(@"wallpaper load failed: %@", err.localizedDescription);
        }
    }

    [self applyLiveParameters:_project config:_config];
    [self requestRedraw];
}

- (BOOL)hasRenderableContent {
    return _renderer != nil && _renderer.hasWallpaper;
}

- (void)applyLiveParameters:(OLProject *)project config:(OLConfiguration *)config {
    _project = project ?: _project ?: [OLProject defaultProject];
    _config = config ?: _config ?: [OLConfiguration sharedConfiguration];
    [_project sanitize];

    Params p;
    p.stiffness = 55.0f;
    p.damping = 7.5f * _config.physicsDamping;
    p.maxDisplacement = _project.maxDisplacement;
    p.dropletMaxBulge = MIN(0.15f + 0.55f * _project.amplitude, 0.85f);
    p.rippleAmplitude = 0.008f + 0.030f * _project.amplitude;
    p.rippleLifetime = 1.9f;
    p.viscosity = _project.viscosity;
    p.elasticity = _project.elasticity;
    _physics.setParams(p);

    _adaptive.tier = (OLQualityTier)_config.profile;
    _adaptive.lowPowerMode = _config.respectLowPowerMode && _power.lowPowerModeEnabled;
    _motionEnabled = _config.motionEnabled;
    _interactive = _config.touchEnabled && !OLIsSpringBoardProcess();

    [self requestRedraw];
}

- (void)setMaskEngine:(OLMaskEngine *)engine {
    _maskEngine = engine;
    _maskBBox = engine ? [engine contentBoundingBox] : CGRectNull;
    [self requestRedraw];
}

- (void)requestRedraw {
    _needsFrame = YES;
    if (_visible && _ready && !_scheduler.running) {
        [_scheduler start];
        _lastTick = 0.0;
    }
}

#pragma mark - Lifecycle

- (void)setEngineVisible:(BOOL)visible {
    if (visible == _visible) {
        if (visible) [self requestRedraw];
        return;
    }
    _visible = visible;

    if (visible) {
        if (![self setupIfNeeded:nil]) return;
        _state.setState(EngineState::VisibleIdle, StateReason::None);
        _physics.softReset();
        _filter.reset();
        _lastTick = 0.0;
        _hasDrawnOnce = NO;
        _renderScaleDirty = YES;
        [self updateDrawableSize];
        [self startMotionIfNeeded];
        [self requestRedraw];
        OLLogInfo(@"engine visible");
    } else {
        [self freezeForReason:StateReason::ScreenOff state:EngineState::Suspended];
        OLLogInfo(@"engine suspended");
    }
    [self notifyState];
}

- (void)shutdownEngine {
    _visible = NO;
    [_scheduler stop];
    [_motion stop];
    [_thermal stopObserving];
    [_power stopObserving];
    _appliedMotionRate = 0;
    _state.setState(EngineState::Disabled, StateReason::ConfigDisabled);
    [self notifyState];
}

- (void)freezeForReason:(StateReason)reason state:(EngineState)target {
    // Draw the resting frame once, then stop everything: no GPU commands, no
    // timers, no sensors until something actually changes.
    if (_ready && _renderer.ready && _project) {
        [self renderFrameWithDelta:0.0f];
    }
    [_scheduler stop];
    [_motion stop];
    _appliedMotionRate = 0;
    _lastTick = 0.0;
    _state.setState(target, reason);
    [self notifyState];
}

- (void)startMotionIfNeeded {
    if (!_motionEnabled || !_config.motionEnabled) {
        [_motion stop];
        _appliedMotionRate = 0;
        return;
    }
    NSInteger hz = [_adaptive motionRateHzForEnergy:_physics.energy()
                                             active:!_physics.isIdle()];
    if (_motion.running) {
        if (hz != _appliedMotionRate) {
            [_motion setRateHz:hz];
            _appliedMotionRate = hz;
        }
        return;
    }
    NSError *err = nil;
    if ([_motion startWithRateHz:hz error:&err]) {
        _appliedMotionRate = hz;
    } else {
        OLLogWarn(@"motion unavailable: %@", err.localizedDescription);
    }
}

#pragma mark - Input

- (void)handleMotionSampleX:(float)gx y:(float)gy shake:(float)shake {
    if (!_visible || !_ready || !_project) return;
    if (!_config.motionEnabled) return;

    _filter.setSensitivity(_config.motionSensitivity * _project.motionSensitivity);
    _filter.push(gx, gy, 1.0 / 60.0);

    if (shake > 0.01f) {
        _physics.impulse(shake);
    }
    _physics.setTilt(_filter.x(), _filter.y());

    // Only wake the frame loop when the tilt actually moved: sensor noise
    // alone must never keep the display link alive. The reference has to be
    // updated on EVERY sample, not just on wake-up — otherwise it stays stale
    // while the link runs and the next freeze/wake comparison uses an old
    // orientation, causing either a spurious wake or a missed one.
    const float nx = _filter.x();
    const float ny = _filter.y();
    const float dx = fabsf(nx - _lastTiltX);
    const float dy = fabsf(ny - _lastTiltY);
    _lastTiltX = nx;
    _lastTiltY = ny;
    if (!_scheduler.running && (dx > 0.004f || dy > 0.004f || shake > 0.01f)) {
        _state.setState(EngineState::ActiveRendering, StateReason::None);
        _lastTick = 0.0;
        [_scheduler start];
        [self notifyState];
    }
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_interactive) { [super touchesBegan:touches withEvent:event]; return; }
    UITouch *t = touches.anyObject;
    if (!t) return;
    CGPoint p = [t locationInView:self];
    [self pokeAtNormalizedPoint:CGPointMake(p.x / MAX(self.bounds.size.width, 1.0),
                                            p.y / MAX(self.bounds.size.height, 1.0))];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_interactive) { [super touchesMoved:touches withEvent:event]; return; }
    UITouch *t = touches.anyObject;
    if (!t) return;
    CGPoint p = [t locationInView:self];
    CGPoint n = CGPointMake(p.x / MAX(self.bounds.size.width, 1.0),
                            p.y / MAX(self.bounds.size.height, 1.0));
    _physics.touchMove((float)n.x, (float)n.y);
    [self requestRedraw];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_interactive) { [super touchesEnded:touches withEvent:event]; return; }
    _physics.touchUp();
    [self requestRedraw];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_interactive) { [super touchesCancelled:touches withEvent:event]; return; }
    _physics.touchUp();
}

- (void)pokeAtNormalizedPoint:(CGPoint)point {
    _physics.touchDown((float)point.x, (float)point.y);
    _physics.touchUp();
    _state.setState(EngineState::ActiveRendering, StateReason::None);
    [self notifyState];
    if (!_scheduler.running) {
        _lastTick = 0.0;
        [_scheduler start];
    }
    [self requestRedraw];
}

#pragma mark - Frame loop

- (void)tick:(CADisplayLink *)link {
    if (!_visible || !_ready) {
        [_scheduler stop];
        return;
    }

    NSTimeInterval now = link.timestamp;
    float dt;
    if (_lastTick <= 0.0) {
        dt = 1.0f / (float)MAX(_scheduler.preferredFPS, 1);
    } else {
        dt = (float)(now - _lastTick);
    }
    _lastTick = now;

    // Wake from a long pause: never integrate a multi-second dt.
    if (dt > 0.5f) {
        _physics.softReset();
        dt = 1.0f / 30.0f;
    }
    if (dt <= 0.0f) dt = 1.0f / 60.0f;

    _physics.update(dt);

    BOOL active = !_physics.isIdle();
    BOOL needsFrame = _physics.needsFrame() || _needsFrame;

    if (!needsFrame) {
        // Idle freeze: draw nothing, stop the link, stop the sensors.
        if (_config.idleFreezeEnabled) {
            _state.setState(EngineState::Settling, StateReason::None);
            [self freezeForReason:StateReason::None state:EngineState::VisibleIdle];
            // Keep slow motion monitoring alive so a tilt can wake the effect.
            [self startMotionIfNeeded];
            return;
        }
    }

    _state.setState(active ? EngineState::ActiveRendering : EngineState::Settling,
                    StateReason::None);
    [self renderFrameWithDelta:dt];
    _needsFrame = NO;

    [self updatePolicyForEnergy:_physics.energy() active:active];
}

- (void)updatePolicyForEnergy:(float)energy active:(BOOL)active {
    if (!_config.adaptiveFPSEnabled) {
        _scheduler.preferredFPS = 30;
        return;
    }
    NSInteger fps = [_adaptive targetFPSForEnergy:energy active:active];
    if (fps <= 0) {
        [self freezeForReason:StateReason::ThermalCritical state:EngineState::ThermalLimited];
        return;
    }
    _scheduler.preferredFPS = fps;

    // Motion rate is expensive to change; only touch it when it really changes.
    NSInteger hz = [_adaptive motionRateHzForEnergy:energy active:active];
    if (hz != _appliedMotionRate && _motion.running) {
        [_motion setRateHz:hz];
        _appliedMotionRate = hz;
    }

    // Re-evaluate the internal render scale at most once per second.
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - _lastPolicyUpdate > 1.0) {
        _lastPolicyUpdate = now;
        [self updateDrawableSize];
    }
}

- (void)renderFrameWithDelta:(float)dt {
    if (!_renderer || !_renderer.ready || !_project) return;

    // Refresh the mask texture only when it actually changed.
    if (_maskEngine) {
        if (_maskEngine.isDirty) {
            _maskBBox = [_maskEngine contentBoundingBox];
        }
        id<MTLTexture> tex = [_maskEngine textureForDevice:_device];
        [_renderer setMaskTexture:tex];
    } else {
        [_renderer setMaskTexture:nil];
    }

    id<CAMetalDrawable> drawable = [_metalLayer nextDrawable];
    if (!drawable) {
        [_monitor recordDroppedFrame];
        return;
    }

    OLUniforms u;
    [self buildUniforms:&u delta:dt];

    NSDate *start = [NSDate date];
    [_renderer renderWithUniforms:&u drawable:drawable];
    [_monitor recordFrameWithCPUTime:-[start timeIntervalSinceNow]];

    _hasDrawnOnce = YES;
    if (_state.state() == EngineState::VisibleIdle && _physics.needsFrame()) {
        _state.setState(EngineState::ActiveRendering, StateReason::None);
        [self notifyState];
    }
    if (_onFrameStats) {
        _onFrameStats(_monitor.averageFPS, _monitor.averageFrameTimeMs);
    }
}

- (void)buildUniforms:(OLUniforms *)u delta:(float)dt {
    memset(u, 0, sizeof(OLUniforms));

    CGSize viewSize = self.bounds.size;
    CGSize imgSize = _renderer.imageSize;
    if (imgSize.width < 1.0 || imgSize.height < 1.0) {
        imgSize = CGSizeMake(1125, 2436);
    }

    UVTransform t = makeAspectFillTransform(Size2{(float)imgSize.width, (float)imgSize.height},
                                            Size2{(float)viewSize.width, (float)viewSize.height},
                                            _project.cropZoom, _project.cropPanX, _project.cropPanY);

    u->uvTransform.columns[0] = simd_make_float4(t.scaleX, 0.0f, 0.0f, 0.0f);
    u->uvTransform.columns[1] = simd_make_float4(0.0f, t.scaleY, 0.0f, 0.0f);
    u->uvTransform.columns[2] = simd_make_float4(0.0f, 0.0f, 1.0f, 0.0f);
    u->uvTransform.columns[3] = simd_make_float4(0.5f - 0.5f * t.scaleX + t.offsetX,
                                                 0.5f - 0.5f * t.scaleY + t.offsetY,
                                                 0.0f, 1.0f);

    const float aspect = (viewSize.height > 0.0f) ? (float)(viewSize.width / viewSize.height) : 0.46f;
    const CGSize drawable = _metalLayer.drawableSize;
    u->viewport = simd_make_float4((float)drawable.width, (float)drawable.height, aspect, 0.0f);

    const State &s = _physics.state();
    u->tiltDt = simd_make_float4(s.dispX, s.dispY, dt, s.time);
    u->touch = simd_make_float4(s.touchX, s.touchY, s.touchActive, 1.0f);

    const float intensity = _project.intensity * _config.effectIntensity;
    const float refraction = _project.refraction * _config.refractionStrength;
    u->p0 = simd_make_float4(intensity, refraction, _project.elasticity, _project.viscosity);
    u->p1 = simd_make_float4(_project.amplitude, _project.highlight, _project.depth,
                             _project.maxDisplacement);

    // Droplet geometry: derived from the painted mask so the effect follows
    // whatever the user selected.
    float dropX = 0.5f, dropY = 0.42f, dropR = 0.20f;
    if (!CGRectIsNull(_maskBBox) && _maskBBox.size.width > 0.0f) {
        float vx = 0.0f, vy = 0.0f;
        inverseUV(t, (float)CGRectGetMidX(_maskBBox), (float)CGRectGetMidY(_maskBBox), &vx, &vy);
        Rect2 b;
        b.x = (float)CGRectGetMinX(_maskBBox);
        b.y = (float)CGRectGetMinY(_maskBBox);
        b.w = (float)_maskBBox.size.width * t.scaleX;
        b.h = (float)_maskBBox.size.height * t.scaleY;
        // Centre in view space, size converted through the same scale.
        Rect2 bView;
        bView.w = b.w;
        bView.h = b.h;
        bView.x = vx - b.w * 0.5f;
        bView.y = vy - b.h * 0.5f;
        DropletDisc disc = dropletFromMaskBounds(bView, aspect);
        if (disc.valid) {
            dropX = disc.centerX;
            dropY = disc.centerY;
            dropR = disc.radius;
        }
    }
    u->p2 = simd_make_float4(_project.maskFeather, _project.chromatic, dropR,
                             MIN(0.15f + 0.55f * _project.amplitude, 0.85f));
    u->dropCV = simd_make_float4(dropX, dropY, s.velX * 2.0f, s.velY * 2.0f);

    float ripples[kMaxRipples][4];
    int count = _physics.writeRipples(ripples);
    for (int i = 0; i < kMaxRipples; i++) {
        u->ripples[i] = simd_make_float4(ripples[i][0], ripples[i][1],
                                         ripples[i][2], ripples[i][3]);
    }

    u->misc = simd_make_float4((float)count, (float)_project.effectId, 0.0f, 0.0f);
}

#pragma mark - State reporting

- (void)notifyState {
    if (_onEngineStateChange) {
        _onEngineStateChange([NSString stringWithUTF8String:stateName(_state.state())]);
    }
}

- (NSString *)engineStateName {
    return [NSString stringWithUTF8String:stateName(_state.state())];
}

- (NSInteger)currentFPS { return (NSInteger)lround(_monitor.averageFPS); }
- (double)frameTimeMs { return _monitor.averageFrameTimeMs; }
- (NSInteger)activeRipples { return _physics.activeRipples(); }
- (NSUInteger)textureMemoryBytes { return _renderer.estimatedTextureBytes; }

@end
