// OLMaskEditorViewController.m
//
// Full-screen mask painting:
//   - wallpaper shown aspect-fit, mask drawn as a red translucent overlay
//   - brush / eraser with size + hardness
//   - undo / redo with a bounded snapshot stack (never unbounded textures)
//   - pinch zoom + two-finger pan, single finger always paints
//
// All coordinates are converted to normalized *image* space, which is the
// space the mask engine and the shader use.

#import "OLMaskEditorViewController.h"
#import "OLMaskEngine.h"
#import "OLUI.h"
#import "OLL10n.h"
#import <ImageIO/ImageIO.h>

#pragma mark - Canvas

@interface OLBrushCanvas : UIView
@property (nonatomic, strong) UIImageView *wallpaperView;
@property (nonatomic, strong) UIImageView *overlayView;

// from/to are normalized (0..1) in canvas space; began marks a new stroke.
@property (nonatomic, copy, nullable) void (^onStroke)(CGPoint from, CGPoint to, BOOL began);
@end

@implementation OLBrushCanvas

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = [UIColor blackColor];
    self.clipsToBounds = YES;

    _wallpaperView = [UIImageView new];
    _wallpaperView.contentMode = UIViewContentModeScaleAspectFill;
    _wallpaperView.frame = self.bounds;
    _wallpaperView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_wallpaperView];

    _overlayView = [UIImageView new];
    _overlayView.contentMode = UIViewContentModeScaleAspectFill;
    _overlayView.alpha = 0.55;
    _overlayView.frame = self.bounds;
    _overlayView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_overlayView];

    return self;
}

- (CGPoint)normalizedPoint:(CGPoint)p {
    return CGPointMake(p.x / MAX(self.bounds.size.width, 1.0),
                       p.y / MAX(self.bounds.size.height, 1.0));
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *t = touches.anyObject;
    if (!t || !self.onStroke) return;
    CGPoint p = [self normalizedPoint:[t locationInView:self]];
    self.onStroke(p, p, YES);
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *t = touches.anyObject;
    if (!t || !self.onStroke) return;
    CGPoint p = [self normalizedPoint:[t locationInView:self]];
    self.onStroke(p, p, NO);
}

@end

#pragma mark - Controller

@interface OLMaskEditorViewController () <UIScrollViewDelegate>
@end

@implementation OLMaskEditorViewController {
    OLMaskEngine *_mask;
    NSString *_wallpaperPath;

    UIScrollView *_scroll;
    OLBrushCanvas *_canvas;

    UIButton *_brushButton;
    UIButton *_eraserButton;
    UIButton *_undoButton;
    UIButton *_redoButton;

    UISlider *_sizeSlider;
    UISlider *_hardnessSlider;

    BOOL _erasing;
    float _brushSize;
    float _brushHardness;
    CGPoint _lastPoint;
    BOOL _drawing;

    NSMutableArray<NSData *> *_undoStack;
    NSMutableArray<NSData *> *_redoStack;
    NSUInteger _strokeSnapshotTaken;
}

- (instancetype)initWithMaskEngine:(OLMaskEngine *)maskEngine
                      wallpaperPath:(NSString *)wallpaperPath {
    self = [super init];
    if (self) {
        _mask = maskEngine;
        _wallpaperPath = [wallpaperPath copy];
        _brushSize = 0.12f;
        _brushHardness = 0.55f;
        _undoStack = [NSMutableArray array];
        _redoStack = [NSMutableArray array];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];

    [self buildTopBar];
    [self buildCanvas];
    [self buildBottomBar];
    [self refreshOverlay];
    [self updateToolSelection];
}

- (UIView *)safeTop {
    return self.view.safeAreaLayoutGuide.layoutFrame.size.height > 0 ? self.view : self.view;
}

- (void)buildTopBar {
    UIView *bar = [UIView new];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:bar];

    UIButton *cancel = [OLUI secondaryButtonWithTitle:OLL(@"editor.cancel") target:self action:@selector(cancelTapped)];
    UIButton *done = [OLUI primaryButtonWithTitle:OLL(@"editor.done") target:self action:@selector(doneTapped)];
    [bar addSubview:cancel];
    [bar addSubview:done];

    [NSLayoutConstraint activateConstraints:@[
        [bar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [bar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [bar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [bar.heightAnchor constraintEqualToConstant:52],

        [cancel.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:16],
        [cancel.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [cancel.widthAnchor constraintEqualToConstant:96],
        [cancel.heightAnchor constraintEqualToConstant:38],

        [done.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-16],
        [done.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [done.widthAnchor constraintEqualToConstant:96],
        [done.heightAnchor constraintEqualToConstant:38],
    ]];
}

- (void)buildCanvas {
    _scroll = [UIScrollView new];
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    _scroll.delegate = self;
    _scroll.minimumZoomScale = 1.0;
    _scroll.maximumZoomScale = 3.0;
    _scroll.showsHorizontalScrollIndicator = NO;
    _scroll.showsVerticalScrollIndicator = NO;
    _scroll.bouncesZoom = YES;
    // Two fingers pan/zoom; one finger always paints.
    _scroll.panGestureRecognizer.minimumNumberOfTouches = 2;
    [self.view addSubview:_scroll];

    _canvas = [[OLBrushCanvas alloc] initWithFrame:CGRectZero];
    [_scroll addSubview:_canvas];

    if (_wallpaperPath) {
        UIImage *img = [UIImage imageWithContentsOfFile:_wallpaperPath];
        _canvas.wallpaperView.image = img;
    }

    _scroll.delaysContentTouches = NO;

    __weak typeof(self) weakSelf = self;
    _canvas.onStroke = ^(CGPoint from, CGPoint to, BOOL began) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        if (began) [self pushUndoSnapshotIfNeeded];
        CGPoint start = began ? from : self->_lastPoint;
        [self->_mask strokeFrom:start to:to radius:self->_brushSize
                       hardness:self->_brushHardness opacity:0.85f erase:self->_erasing];
        self->_lastPoint = to;
        [self refreshOverlay];
    };

    [NSLayoutConstraint activateConstraints:@[
        [_scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:56],
        [_scroll.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-118],
    ]];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    // The canvas is exactly the aspect-fit rect of the image, so a point in
    // canvas space maps linearly to image UV.
    CGSize available = _scroll.bounds.size;
    UIImage *img = _canvas.wallpaperView.image;
    CGSize imgSize = img ? img.size : CGSizeMake(9, 19.5);

    CGFloat scale = MIN(available.width / MAX(imgSize.width, 1.0),
                        available.height / MAX(imgSize.height, 1.0));
    CGSize canvasSize = CGSizeMake(floor(imgSize.width * scale), floor(imgSize.height * scale));
    if (canvasSize.width < 1 || canvasSize.height < 1) canvasSize = available;

    _canvas.frame = CGRectMake(0, 0, canvasSize.width, canvasSize.height);
    _scroll.contentSize = canvasSize;

    // Centre the canvas inside the scroll view.
    CGFloat dx = MAX(0, (available.width - canvasSize.width) * 0.5);
    CGFloat dy = MAX(0, (available.height - canvasSize.height) * 0.5);
    _scroll.contentInset = UIEdgeInsetsMake(dy, dx, dy, dx);
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return _canvas;
}

- (void)buildBottomBar {
    UIView *bar = [UIView new];
    bar.backgroundColor = [OLUI background];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:bar];

    UIStackView *tools = [UIStackView new];
    tools.axis = UILayoutConstraintAxisHorizontal;
    tools.spacing = 10;
    tools.distribution = UIStackViewDistributionFillEqually;
    tools.translatesAutoresizingMaskIntoConstraints = NO;
    [bar addSubview:tools];

    _brushButton = [OLUI symbolButton:@"paintbrush.pointed.fill" target:self action:@selector(brushTapped)];
    _eraserButton = [OLUI symbolButton:@"eraser.fill" target:self action:@selector(eraserTapped)];
    _undoButton = [OLUI symbolButton:@"arrow.uturn.backward" target:self action:@selector(undoTapped)];
    _redoButton = [OLUI symbolButton:@"arrow.uturn.forward" target:self action:@selector(redoTapped)];
    UIButton *clear = [OLUI symbolButton:@"trash" target:self action:@selector(clearTapped)];

    for (UIButton *b in @[_brushButton, _eraserButton, _undoButton, _redoButton, clear]) {
        [tools addArrangedSubview:b];
        [b.heightAnchor constraintEqualToConstant:44].active = YES;
    }

    _sizeSlider = [UISlider new];
    _sizeSlider.minimumValue = 0.02f;
    _sizeSlider.maximumValue = 0.40f;
    _sizeSlider.value = _brushSize;
    _sizeSlider.minimumTrackTintColor = [OLUI textPrimary];
    _sizeSlider.translatesAutoresizingMaskIntoConstraints = NO;
    [bar addSubview:_sizeSlider];

    _hardnessSlider = [UISlider new];
    _hardnessSlider.minimumValue = 0.0f;
    _hardnessSlider.maximumValue = 0.98f;
    _hardnessSlider.value = _brushHardness;
    _hardnessSlider.minimumTrackTintColor = [OLUI textPrimary];
    _hardnessSlider.translatesAutoresizingMaskIntoConstraints = NO;
    [bar addSubview:_hardnessSlider];

    [NSLayoutConstraint activateConstraints:@[
        [bar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [bar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [bar.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [bar.heightAnchor constraintEqualToConstant:118],

        [tools.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:16],
        [tools.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-16],
        [tools.topAnchor constraintEqualToAnchor:bar.topAnchor constant:10],
        [tools.heightAnchor constraintEqualToConstant:44],

        [_sizeSlider.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:16],
        [_sizeSlider.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-16],
        [_sizeSlider.topAnchor constraintEqualToAnchor:tools.bottomAnchor constant:8],
        [_sizeSlider.heightAnchor constraintEqualToConstant:20],

        [_hardnessSlider.leadingAnchor constraintEqualToAnchor:_sizeSlider.leadingAnchor],
        [_hardnessSlider.trailingAnchor constraintEqualToAnchor:_sizeSlider.trailingAnchor],
        [_hardnessSlider.topAnchor constraintEqualToAnchor:_sizeSlider.bottomAnchor constant:4],
        [_hardnessSlider.heightAnchor constraintEqualToConstant:20],
    ]];
}

#pragma mark - Undo / redo

- (void)pushUndoSnapshotIfNeeded {
    NSData *snapshot = [_mask rawBytes];
    if (!snapshot) return;
    [_undoStack addObject:snapshot];
    // Bounded history: 8 snapshots of a <=768x768 mask is under 5 MB.
    while (_undoStack.count > 8) {
        [_undoStack removeObjectAtIndex:0];
    }
    [_redoStack removeAllObjects];
}

- (void)undoTapped {
    if (_undoStack.count == 0) return;
    NSData *current = [_mask rawBytes];
    if (current) [_redoStack addObject:current];
    NSData *previous = _undoStack.lastObject;
    [_undoStack removeLastObject];
    [self restoreSnapshot:previous];
}

- (void)redoTapped {
    if (_redoStack.count == 0) return;
    NSData *current = [_mask rawBytes];
    if (current) [_undoStack addObject:current];
    NSData *next = _redoStack.lastObject;
    [_redoStack removeLastObject];
    [self restoreSnapshot:next];
}

- (void)restoreSnapshot:(NSData *)data {
    if (!data) return;
    // Restore through a temporary PNG round-trip is wasteful; instead paint
    // the raw buffer back by writing it to a temporary file is equally bad.
    // The engine exposes rawBytes only for reading, so we rebuild the mask
    // from an image generated from the snapshot.
    NSUInteger w = _mask.pixelWidth;
    NSUInteger h = _mask.pixelHeight;
    if (data.length != w * h) return;

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, data.bytes, data.length, NULL);
    CGImageRef img = CGImageCreate(w, h, 8, 8, w, cs, (CGBitmapInfo)kCGImageAlphaNone, provider, NULL, false,
                                   kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(cs);
    if (!img) return;

    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:@"ol_undo.png"];
    NSURL *url = [NSURL fileURLWithPath:tmp];
    CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)url,
                                                                 CFSTR("public.png"), 1, NULL);
    if (dest) {
        CGImageDestinationAddImage(dest, img, NULL);
        CGImageDestinationFinalize(dest);
        CFRelease(dest);
        [_mask loadFromPNGAtPath:tmp];
    }
    CGImageRelease(img);
    [self refreshOverlay];
}

#pragma mark - Actions

- (void)brushTapped {
    _erasing = NO;
    [self updateToolSelection];
}

- (void)eraserTapped {
    _erasing = YES;
    [self updateToolSelection];
}

- (void)clearTapped {
    [self pushUndoSnapshotIfNeeded];
    [_mask clear];
    [self refreshOverlay];
}

- (void)updateToolSelection {
    _brushButton.backgroundColor = _erasing ? [OLUI surfaceRaised] : [OLUI accent];
    _brushButton.tintColor = _erasing ? [OLUI textPrimary] : [UIColor blackColor];
    _eraserButton.backgroundColor = _erasing ? [OLUI accent] : [OLUI surfaceRaised];
    _eraserButton.tintColor = _erasing ? [UIColor blackColor] : [OLUI textPrimary];
    _undoButton.enabled = _undoStack.count > 0;
    _redoButton.enabled = _redoStack.count > 0;
}

- (void)refreshOverlay {
    if (!_mask.hasContent) {
        _canvas.overlayView.image = nil;
        return;
    }
    CGImageRef overlay = [_mask createOverlayImageWithColor:[UIColor redColor] alpha:0.55];
    if (overlay) {
        _canvas.overlayView.image = [UIImage imageWithCGImage:overlay];
        CGImageRelease(overlay);
    }
}

- (void)cancelTapped {
    if (self.onFinish) self.onFinish(NO);
}

- (void)doneTapped {
    if (self.onFinish) self.onFinish(YES);
}

@end
