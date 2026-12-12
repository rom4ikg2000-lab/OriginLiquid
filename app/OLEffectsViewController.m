// OLEffectsViewController.m
//
// Effect library + parameters. Exactly one live simulation runs (the selected
// effect); the cards are static, as required — seven simultaneous GPU
// simulations for thumbnails would be indefensible on an iPhone X.

#import "OLEffectsViewController.h"
#import "OLPreviewView.h"
#import "OLMaskEngine.h"
#import "OLUI.h"
#import "OLL10n.h"
#import "OLConstants.h"
#import "OLConfiguration.h"
#import "OLNotifications.h"
#import "OLProject.h"
#import "OLProjectStore.h"
#import "OLMetalView.h"
#import <notify.h>

static NSString *OLEffectName(NSInteger idx) {
    return OLL([NSString stringWithFormat:@"effect.%ld", (long)idx]);
}

static NSString *OLEffectSymbol(NSInteger idx) {
    switch (idx) {
        case 0: return @"cube.transparent";
        case 1: return @"drop.fill";
        case 2: return @"water.waves";
        case 3: return @"circle.hexagongrid.fill";
        case 4: return @"arrow.up.left.and.arrow.down.right";
        case 5: return @"wave.3.right";
        default: return @"perspective";
    }
}

@interface OLEffectsViewController ()
@end

@implementation OLEffectsViewController {
    OLPreviewView *_preview;
    UIStackView *_chipStack;
    UIStackView *_paramStack;
    OLProject *_project;
    OLMaskEngine *_mask;
    NSMutableArray<UIButton *> *_chips;
    UIScrollView *_scroll;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = OLL(@"tab.effects");
    self.view.backgroundColor = [OLUI background];

    _scroll = [UIScrollView new];
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    _scroll.alwaysBounceVertical = YES;
    [self.view addSubview:_scroll];

    UIStackView *root = [UIStackView new];
    root.axis = UILayoutConstraintAxisVertical;
    root.spacing = 16;
    root.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:root];

    [NSLayoutConstraint activateConstraints:@[
        [_scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [root.leadingAnchor constraintEqualToAnchor:_scroll.leadingAnchor constant:20],
        [root.trailingAnchor constraintEqualToAnchor:_scroll.trailingAnchor constant:-20],
        [root.topAnchor constraintEqualToAnchor:_scroll.topAnchor constant:4],
        [root.bottomAnchor constraintEqualToAnchor:_scroll.bottomAnchor constant:-24],
        [root.widthAnchor constraintEqualToAnchor:_scroll.widthAnchor constant:-40],
    ]];

    _preview = [[OLPreviewView alloc] initWithFrame:CGRectZero];
    _preview.showsClock = NO;
    _preview.interactive = YES;
    _preview.translatesAutoresizingMaskIntoConstraints = NO;
    [root addArrangedSubview:_preview];
    [NSLayoutConstraint activateConstraints:@[
        [_preview.heightAnchor constraintEqualToConstant:260],
        [_preview.widthAnchor constraintEqualToAnchor:root.widthAnchor],
    ]];

    // --- Effect chips ---
    UIScrollView *chipScroll = [UIScrollView new];
    chipScroll.showsHorizontalScrollIndicator = NO;
    chipScroll.translatesAutoresizingMaskIntoConstraints = NO;
    _chipStack = [UIStackView new];
    _chipStack.axis = UILayoutConstraintAxisHorizontal;
    _chipStack.spacing = 10;
    _chipStack.translatesAutoresizingMaskIntoConstraints = NO;
    [chipScroll addSubview:_chipStack];
    [NSLayoutConstraint activateConstraints:@[
        [_chipStack.leadingAnchor constraintEqualToAnchor:chipScroll.leadingAnchor],
        [_chipStack.trailingAnchor constraintEqualToAnchor:chipScroll.trailingAnchor],
        [_chipStack.topAnchor constraintEqualToAnchor:chipScroll.topAnchor],
        [_chipStack.bottomAnchor constraintEqualToAnchor:chipScroll.bottomAnchor],
        [_chipStack.heightAnchor constraintEqualToAnchor:chipScroll.heightAnchor],
        [chipScroll.heightAnchor constraintEqualToConstant:96],
    ]];
    [root addArrangedSubview:chipScroll];

    _chips = [NSMutableArray array];
    for (NSInteger i = 0; i < 7; i++) {
        UIButton *chip = [UIButton buttonWithType:UIButtonTypeCustom];
        chip.translatesAutoresizingMaskIntoConstraints = NO;
        chip.backgroundColor = [OLUI surface];
        chip.layer.cornerRadius = 14.0;
        chip.layer.cornerCurve = kCACornerCurveContinuous;
        chip.tag = i;

        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:OLEffectSymbol(i)]];
        icon.tintColor = [OLUI textPrimary];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        [chip addSubview:icon];

        UILabel *label = [OLUI labelWithText:OLEffectName(i) size:11 weight:UIFontWeightMedium];
        label.textAlignment = NSTextAlignmentCenter;
        label.translatesAutoresizingMaskIntoConstraints = NO;
        [chip addSubview:label];

        [NSLayoutConstraint activateConstraints:@[
            [chip.widthAnchor constraintEqualToConstant:88],
            [chip.heightAnchor constraintEqualToConstant:88],
            [icon.centerXAnchor constraintEqualToAnchor:chip.centerXAnchor],
            [icon.topAnchor constraintEqualToAnchor:chip.topAnchor constant:18],
            [icon.widthAnchor constraintEqualToConstant:26],
            [icon.heightAnchor constraintEqualToConstant:26],
            [label.leadingAnchor constraintEqualToAnchor:chip.leadingAnchor constant:4],
            [label.trailingAnchor constraintEqualToAnchor:chip.trailingAnchor constant:-4],
            [label.topAnchor constraintEqualToAnchor:icon.bottomAnchor constant:8],
        ]];

        [chip addTarget:self action:@selector(effectTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_chipStack addArrangedSubview:chip];
        [_chips addObject:chip];
    }

    // --- Parameters ---
    _paramStack = [UIStackView new];
    _paramStack.axis = UILayoutConstraintAxisVertical;
    _paramStack.spacing = 20;
    [root addArrangedSubview:_paramStack];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(reload)
                                                 name:OLThemeStoreDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
    [_preview setEngineVisible:YES];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [_preview setEngineVisible:NO];
}

- (void)reload {
    _project = [[OLProjectStore sharedStore] activeProject];
    if (!_project) {
        _preview.hidden = YES;
        for (UIView *v in _paramStack.arrangedSubviews) {
            [_paramStack removeArrangedSubview:v];
            [v removeFromSuperview];
        }
        UILabel *empty = [OLUI captionLabel:OLL(@"home.no_theme")];
        [_paramStack addArrangedSubview:empty];
        return;
    }
    _preview.hidden = NO;

    // Rebuild the mask so the preview reflects the saved theme.
    _mask = [[OLMaskEngine alloc] initWithImageSize:_project.imageSize];
    if (_project.maskPath) [_mask loadFromPNGAtPath:_project.maskPath];
    _preview.maskEngine = _mask;
    [_preview loadProject:_project config:[OLConfiguration sharedConfiguration]];

    [self updateChipSelection];
    [self rebuildParameters];
}

- (void)updateChipSelection {
    for (UIButton *chip in _chips) {
        BOOL selected = (chip.tag == _project.effectId);
        chip.backgroundColor = selected ? [OLUI accent] : [OLUI surface];
        for (UIView *sub in chip.subviews) {
            if ([sub isKindOfClass:[UIImageView class]]) {
                ((UIImageView *)sub).tintColor = selected ? [UIColor blackColor] : [OLUI textPrimary];
            } else if ([sub isKindOfClass:[UILabel class]]) {
                ((UILabel *)sub).textColor = selected ? [UIColor blackColor] : [OLUI textPrimary];
            }
        }
    }
}

- (void)rebuildParameters {
    for (UIView *v in _paramStack.arrangedSubviews) {
        [_paramStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }

    __weak typeof(self) weakSelf = self;

    struct { NSString *key; float value; float min; float max; } defs[] = {
        { @"param.intensity",  _project.intensity,  0.0f, 1.0f },
        { @"param.refraction", _project.refraction, 0.0f, 2.0f },
        { @"param.elasticity", _project.elasticity, 0.0f, 1.0f },
        { @"param.viscosity",  _project.viscosity,  0.0f, 1.0f },
        { @"param.amplitude",  _project.amplitude,  0.0f, 1.0f },
        { @"param.highlight",  _project.highlight,  0.0f, 1.0f },
        { @"param.depth",      _project.depth,      0.0f, 1.0f },
    };

    for (int i = 0; i < 7; i++) {
        OLSliderRow *row = [[OLSliderRow alloc] initWithTitle:OLL(defs[i].key)
                                                        value:defs[i].value
                                                          min:defs[i].min
                                                          max:defs[i].max];
        NSInteger index = i;
        row.onChange = ^(float value) {
            __strong __typeof__(weakSelf) self = weakSelf;
            if (!self || !self->_project) return;
            switch (index) {
                case 0: self->_project.intensity = value; break;
                case 1: self->_project.refraction = value; break;
                case 2: self->_project.elasticity = value; break;
                case 3: self->_project.viscosity = value; break;
                case 4: self->_project.amplitude = value; break;
                case 5: self->_project.highlight = value; break;
                default: self->_project.depth = value; break;
            }
            [self->_preview refreshParameters:self->_project
                                       config:[OLConfiguration sharedConfiguration]];
        };
        [_paramStack addArrangedSubview:row];
    }
}

- (void)effectTapped:(UIButton *)sender {
    if (!_project) return;
    _project.effectId = sender.tag;
    [[OLProjectStore sharedStore] saveProject:_project error:nil];
    [self updateChipSelection];
    [_preview loadProject:_project config:[OLConfiguration sharedConfiguration]];
    [_preview setEngineVisible:YES];
}

@end
