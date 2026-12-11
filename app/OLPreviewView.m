// OLPreviewView.m

#import "OLPreviewView.h"
#import "OLMetalView.h"
#import "OLMaskEngine.h"
#import "OLProject.h"
#import "OLConfiguration.h"
#import "OLUI.h"
#import "OLL10n.h"

@implementation OLPreviewView {
    UILabel *_clockLabel;
    UILabel *_previewTag;
    UIImageView *_maskOverlay;
    NSTimer *_clockTimer;
    BOOL _visible;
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
    _clockTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                   target:self
                                                 selector:@selector(updateClock)
                                                 userInfo:nil
                                                  repeats:YES];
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

- (void)loadProject:(OLProject *)project config:(OLConfiguration *)config {
    [_metalView applyProject:project config:config];
}

- (void)refreshParameters:(OLProject *)project config:(OLConfiguration *)config {
    [_metalView applyLiveParameters:project config:config];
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
