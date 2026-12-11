// OLEditorViewController.m
//
// Full-screen theme editor: live preview with a bottom sheet that switches
// between Wallpaper / Effects / Area / Physics / Clock.
//
// Everything shown here is functional. The clock tab edits a *preview* clock
// only and says so — OriginLiquid never replaces the system clock.

#import "OLEditorViewController.h"
#import "OLPreviewView.h"
#import "OLMaskEditorViewController.h"
#import "OLMaskEngine.h"
#import "OLUI.h"
#import "OLL10n.h"
#import "OLConstants.h"
#import "OLConfiguration.h"
#import "OLNotifications.h"
#import "OLProject.h"
#import "OLProjectStore.h"
#import "OLMetalView.h"
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <notify.h>

@interface OLEditorViewController () <PHPickerViewControllerDelegate, UIDocumentPickerDelegate>
@end

@implementation OLEditorViewController {
    OLProject *_project;
    BOOL _isNew;

    OLPreviewView *_preview;
    UIView *_topBar;
    UIView *_panel;
    UIScrollView *_panelScroll;
    UIStackView *_panelStack;
    UIView *_tabBar;
    NSMutableArray<UIButton *> *_tabButtons;

    OLMaskEngine *_mask;
    NSInteger _selectedTab;
    BOOL _showsMaskOverlay;
}

- (instancetype)initWithProject:(OLProject *)project isNew:(BOOL)isNew {
    self = [super init];
    if (self) {
        // Edit a copy: Cancel must leave the stored theme untouched.
        _project = [[OLProject alloc] initWithManifest:[project manifestDictionary]];
        _project.identifier = project.identifier;
        _project.wallpaperPath = project.wallpaperPath;
        _project.maskPath = project.maskPath;
        _project.thumbnailPath = project.thumbnailPath;
        _project.imageSize = project.imageSize;
        _isNew = isNew;
        _selectedTab = _isNew ? 0 : 1;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];

    [self buildPreview];
    [self buildTopBar];
    [self buildTabBar];
    [self buildPanel];
    [self loadMask];

    [self selectTab:_selectedTab];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [_preview setEngineVisible:YES];
    if (_isNew && !_project.wallpaperPath) {
        [self presentPhotoPicker];
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_preview setEngineVisible:NO];
}

#pragma mark - Layout

- (void)buildPreview {
    _preview = [[OLPreviewView alloc] initWithFrame:CGRectZero];
    _preview.translatesAutoresizingMaskIntoConstraints = NO;
    _preview.showsClock = YES;
    _preview.interactive = YES;
    _preview.layer.cornerRadius = 0;
    _preview.metalView.layer.cornerRadius = 0;
    [self.view addSubview:_preview];

    [NSLayoutConstraint activateConstraints:@[
        [_preview.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_preview.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_preview.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [_preview.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];
}

- (void)buildTopBar {
    _topBar = [UIView new];
    _topBar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_topBar];

    UIButton *cancel = [OLUI secondaryButtonWithTitle:OLL(@"editor.cancel") target:self action:@selector(cancelTapped)];
    cancel.backgroundColor = [UIColor colorWithWhite:0.10 alpha:0.85];
    UIButton *done = [OLUI primaryButtonWithTitle:OLL(@"editor.done") target:self action:@selector(doneTapped)];

    [_topBar addSubview:cancel];
    [_topBar addSubview:done];

    [NSLayoutConstraint activateConstraints:@[
        [_topBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_topBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_topBar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_topBar.heightAnchor constraintEqualToConstant:52],

        [cancel.leadingAnchor constraintEqualToAnchor:_topBar.leadingAnchor constant:16],
        [cancel.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
        [cancel.widthAnchor constraintEqualToConstant:96],
        [cancel.heightAnchor constraintEqualToConstant:38],

        [done.trailingAnchor constraintEqualToAnchor:_topBar.trailingAnchor constant:-16],
        [done.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
        [done.widthAnchor constraintEqualToConstant:96],
        [done.heightAnchor constraintEqualToConstant:38],
    ]];
}

- (void)buildTabBar {
    _tabBar = [UIView new];
    _tabBar.backgroundColor = [UIColor colorWithWhite:0.055 alpha:0.94];
    _tabBar.layer.cornerRadius = 20.0;
    _tabBar.layer.cornerCurve = kCACornerCurveContinuous;
    _tabBar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_tabBar];

    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.distribution = UIStackViewDistributionFillEqually;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [_tabBar addSubview:stack];

    _tabButtons = [NSMutableArray array];
    NSArray *titles = @[OLL(@"editor.wallpaper"), OLL(@"editor.effects"), OLL(@"editor.area"),
                        OLL(@"editor.physics"), OLL(@"editor.clock")];
    NSArray *symbols = @[@"photo", @"drop", @"paintbrush.pointed", @"gyroscope", @"clock"];

    for (NSInteger i = 0; i < titles.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = i;
        b.translatesAutoresizingMaskIntoConstraints = NO;

        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbols[i]]];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        icon.tag = 100;
        [b addSubview:icon];

        UILabel *label = [OLUI labelWithText:titles[i] size:10 weight:UIFontWeightMedium];
        label.textAlignment = NSTextAlignmentCenter;
        label.translatesAutoresizingMaskIntoConstraints = NO;
        label.tag = 101;
        [b addSubview:label];

        [NSLayoutConstraint activateConstraints:@[
            [icon.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
            [icon.topAnchor constraintEqualToAnchor:b.topAnchor constant:8],
            [icon.widthAnchor constraintEqualToConstant:20],
            [icon.heightAnchor constraintEqualToConstant:20],
            [label.leadingAnchor constraintEqualToAnchor:b.leadingAnchor],
            [label.trailingAnchor constraintEqualToAnchor:b.trailingAnchor],
            [label.topAnchor constraintEqualToAnchor:icon.bottomAnchor constant:3],
        ]];

        [b addTarget:self action:@selector(tabTapped:) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:b];
        [_tabButtons addObject:b];
    }

    [NSLayoutConstraint activateConstraints:@[
        [_tabBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:14],
        [_tabBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-14],
        [_tabBar.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-10],
        [_tabBar.heightAnchor constraintEqualToConstant:56],

        [stack.leadingAnchor constraintEqualToAnchor:_tabBar.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:_tabBar.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:_tabBar.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:_tabBar.bottomAnchor],
    ]];
}

- (void)buildPanel {
    _panel = [UIView new];
    _panel.backgroundColor = [UIColor colorWithWhite:0.055 alpha:0.97];
    _panel.layer.cornerRadius = 22.0;
    _panel.layer.cornerCurve = kCACornerCurveContinuous;
    _panel.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    _panel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_panel];

    _panelScroll = [UIScrollView new];
    _panelScroll.translatesAutoresizingMaskIntoConstraints = NO;
    _panelScroll.alwaysBounceVertical = YES;
    [_panel addSubview:_panelScroll];

    _panelStack = [UIStackView new];
    _panelStack.axis = UILayoutConstraintAxisVertical;
    _panelStack.spacing = 16;
    _panelStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_panelScroll addSubview:_panelStack];

    [NSLayoutConstraint activateConstraints:@[
        [_panel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_panel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_panel.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [_panel.heightAnchor constraintEqualToConstant:286],

        [_panelScroll.leadingAnchor constraintEqualToAnchor:_panel.leadingAnchor],
        [_panelScroll.trailingAnchor constraintEqualToAnchor:_panel.trailingAnchor],
        [_panelScroll.topAnchor constraintEqualToAnchor:_panel.topAnchor constant:14],
        [_panelScroll.bottomAnchor constraintEqualToAnchor:_panel.bottomAnchor constant:-8],

        [_panelStack.leadingAnchor constraintEqualToAnchor:_panelScroll.leadingAnchor constant:18],
        [_panelStack.trailingAnchor constraintEqualToAnchor:_panelScroll.trailingAnchor constant:-18],
        [_panelStack.topAnchor constraintEqualToAnchor:_panelScroll.topAnchor],
        [_panelStack.bottomAnchor constraintEqualToAnchor:_panelScroll.bottomAnchor constant:-16],
        [_panelStack.widthAnchor constraintEqualToAnchor:_panelScroll.widthAnchor constant:-36],
    ]];
}

#pragma mark - Tabs

- (void)tabTapped:(UIButton *)sender {
    [self selectTab:sender.tag];
}

- (void)selectTab:(NSInteger)tab {
    _selectedTab = tab;
    for (UIButton *b in _tabButtons) {
        BOOL on = (b.tag == tab);
        UIImageView *icon = [b viewWithTag:100];
        UILabel *label = [b viewWithTag:101];
        icon.tintColor = on ? [OLUI textPrimary] : [OLUI textSecondary];
        label.textColor = on ? [OLUI textPrimary] : [OLUI textSecondary];
    }

    for (UIView *v in _panelStack.arrangedSubviews) {
        [_panelStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }

    switch (tab) {
        case 0: [self buildWallpaperTab]; break;
        case 1: [self buildEffectsTab]; break;
        case 2: [self buildAreaTab]; break;
        case 3: [self buildPhysicsTab]; break;
        default: [self buildClockTab]; break;
    }
}

#pragma mark - Tab: wallpaper

- (void)buildWallpaperTab {
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 10;
    row.distribution = UIStackViewDistributionFillEqually;

    UIButton *photos = [OLUI primaryButtonWithTitle:OLL(@"editor.import_photos") target:self action:@selector(presentPhotoPicker)];
    UIButton *files = [OLUI secondaryButtonWithTitle:OLL(@"editor.import_files") target:self action:@selector(presentFilePicker)];
    [row addArrangedSubview:photos];
    [row addArrangedSubview:files];
    [row.heightAnchor constraintEqualToConstant:44].active = YES;
    [_panelStack addArrangedSubview:row];

    __weak typeof(self) weakSelf = self;

    OLSliderRow *zoom = [[OLSliderRow alloc] initWithTitle:OLL(@"editor.zoom")
                                                     value:_project.cropZoom min:1.0f max:3.0f];
    zoom.onChange = ^(float v) {
        __strong __typeof__(weakSelf) self = weakSelf;
        self->_project.cropZoom = v;
        [self refreshPreview];
    };
    [_panelStack addArrangedSubview:zoom];

    OLSliderRow *panX = [[OLSliderRow alloc] initWithTitle:OLL(@"editor.pan_x")
                                                     value:_project.cropPanX min:-1.0f max:1.0f];
    panX.onChange = ^(float v) {
        __strong __typeof__(weakSelf) self = weakSelf;
        self->_project.cropPanX = v;
        [self refreshPreview];
    };
    [_panelStack addArrangedSubview:panX];

    OLSliderRow *panY = [[OLSliderRow alloc] initWithTitle:OLL(@"editor.pan_y")
                                                     value:_project.cropPanY min:-1.0f max:1.0f];
    panY.onChange = ^(float v) {
        __strong __typeof__(weakSelf) self = weakSelf;
        self->_project.cropPanY = v;
        [self refreshPreview];
    };
    [_panelStack addArrangedSubview:panY];
}

#pragma mark - Tab: effects

- (void)buildEffectsTab {
    UIScrollView *scroll = [UIScrollView new];
    scroll.showsHorizontalScrollIndicator = NO;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    UIStackView *chips = [UIStackView new];
    chips.axis = UILayoutConstraintAxisHorizontal;
    chips.spacing = 10;
    chips.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:chips];

    NSArray *symbols = @[@"cube.transparent", @"drop.fill", @"water.waves",
                         @"circle.hexagongrid.fill", @"arrow.up.left.and.arrow.down.right",
                         @"wave.3.right", @"perspective"];

    for (NSInteger i = 0; i < 7; i++) {
        UIButton *chip = [UIButton buttonWithType:UIButtonTypeCustom];
        chip.tag = i;
        chip.translatesAutoresizingMaskIntoConstraints = NO;
        chip.layer.cornerRadius = 14.0;
        chip.layer.cornerCurve = kCACornerCurveContinuous;
        BOOL on = (i == _project.effectId);
        chip.backgroundColor = on ? [OLUI accent] : [OLUI surfaceRaised];

        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbols[i]]];
        icon.tintColor = on ? [UIColor blackColor] : [OLUI textPrimary];
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        [chip addSubview:icon];

        UILabel *label = [OLUI labelWithText:OLL([NSString stringWithFormat:@"effect.%ld", (long)i])
                                        size:10 weight:UIFontWeightMedium];
        label.textColor = on ? [UIColor blackColor] : [OLUI textPrimary];
        label.textAlignment = NSTextAlignmentCenter;
        label.translatesAutoresizingMaskIntoConstraints = NO;
        [chip addSubview:label];

        [NSLayoutConstraint activateConstraints:@[
            [chip.widthAnchor constraintEqualToConstant:84],
            [chip.heightAnchor constraintEqualToConstant:80],
            [icon.centerXAnchor constraintEqualToAnchor:chip.centerXAnchor],
            [icon.topAnchor constraintEqualToAnchor:chip.topAnchor constant:14],
            [icon.widthAnchor constraintEqualToConstant:24],
            [icon.heightAnchor constraintEqualToConstant:24],
            [label.leadingAnchor constraintEqualToAnchor:chip.leadingAnchor constant:3],
            [label.trailingAnchor constraintEqualToAnchor:chip.trailingAnchor constant:-3],
            [label.topAnchor constraintEqualToAnchor:icon.bottomAnchor constant:6],
        ]];

        [chip addTarget:self action:@selector(effectChipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [chips addArrangedSubview:chip];
    }

    [NSLayoutConstraint activateConstraints:@[
        [chips.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor],
        [chips.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor],
        [chips.topAnchor constraintEqualToAnchor:scroll.topAnchor],
        [chips.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor],
        [chips.heightAnchor constraintEqualToAnchor:scroll.heightAnchor],
        [scroll.heightAnchor constraintEqualToConstant:80],
    ]];
    [_panelStack addArrangedSubview:scroll];

    __weak typeof(self) weakSelf = self;
    NSString *keys[7] = { @"param.intensity", @"param.refraction", @"param.elasticity",
                          @"param.viscosity", @"param.amplitude", @"param.highlight",
                          @"param.depth" };
    float values[7] = { _project.intensity, _project.refraction, _project.elasticity,
                        _project.viscosity, _project.amplitude, _project.highlight,
                        _project.depth };
    float mins[7] = { 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f };
    float maxs[7] = { 1.0f, 2.0f, 1.0f, 1.0f, 1.0f, 1.0f, 1.0f };

    for (int i = 0; i < 7; i++) {
        OLSliderRow *row = [[OLSliderRow alloc] initWithTitle:OLL(keys[i])
                                                        value:values[i]
                                                          min:mins[i]
                                                          max:maxs[i]];
        NSInteger index = i;
        row.onChange = ^(float v) {
            __strong __typeof__(weakSelf) self = weakSelf;
            if (!self) return;
            switch (index) {
                case 0: self->_project.intensity = v; break;
                case 1: self->_project.refraction = v; break;
                case 2: self->_project.elasticity = v; break;
                case 3: self->_project.viscosity = v; break;
                case 4: self->_project.amplitude = v; break;
                case 5: self->_project.highlight = v; break;
                default: self->_project.depth = v; break;
            }
            [self refreshPreview];
        };
        [_panelStack addArrangedSubview:row];
    }
}

- (void)effectChipTapped:(UIButton *)sender {
    _project.effectId = sender.tag;
    [_preview loadProject:_project config:[OLConfiguration sharedConfiguration]];
    [_preview setEngineVisible:YES];
    [self selectTab:1];
}

#pragma mark - Tab: area

- (void)buildAreaTab {
    UILabel *hint = [OLUI captionLabel:(_mask.hasContent ? OLL(@"editor.mask_hint") : OLL(@"editor.mask_empty"))];
    hint.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    [_panelStack addArrangedSubview:hint];

    UIButton *paint = [OLUI primaryButtonWithTitle:OLL(@"editor.paint_mask") target:self action:@selector(presentMaskEditor)];
    [paint.heightAnchor constraintEqualToConstant:46].active = YES;
    [_panelStack addArrangedSubview:paint];

    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 10;
    row.distribution = UIStackViewDistributionFillEqually;
    UIButton *clear = [OLUI secondaryButtonWithTitle:OLL(@"editor.clear_mask") target:self action:@selector(clearMask)];
    UIButton *invert = [OLUI secondaryButtonWithTitle:OLL(@"editor.invert_mask") target:self action:@selector(invertMask)];
    [row addArrangedSubview:clear];
    [row addArrangedSubview:invert];
    [row.heightAnchor constraintEqualToConstant:42].active = YES;
    [_panelStack addArrangedSubview:row];

    __weak typeof(self) weakSelf = self;
    OLSliderRow *feather = [[OLSliderRow alloc] initWithTitle:OLL(@"param.feather")
                                                       value:_project.maskFeather min:0.0f max:1.0f];
    feather.onChange = ^(float v) {
        __strong __typeof__(weakSelf) self = weakSelf;
        self->_project.maskFeather = v;
        [self refreshPreview];
    };
    [_panelStack addArrangedSubview:feather];
}

#pragma mark - Tab: physics

- (void)buildPhysicsTab {
    __weak typeof(self) weakSelf = self;

    OLSliderRow *visc = [[OLSliderRow alloc] initWithTitle:OLL(@"param.viscosity")
                                                    value:_project.viscosity min:0.0f max:1.0f];
    visc.onChange = ^(float v) {
        __strong __typeof__(weakSelf) self = weakSelf;
        self->_project.viscosity = v;
        [self refreshPreview];
    };
    [_panelStack addArrangedSubview:visc];

    OLSliderRow *elast = [[OLSliderRow alloc] initWithTitle:OLL(@"param.elasticity")
                                                     value:_project.elasticity min:0.0f max:1.0f];
    elast.onChange = ^(float v) {
        __strong __typeof__(weakSelf) self = weakSelf;
        self->_project.elasticity = v;
        [self refreshPreview];
    };
    [_panelStack addArrangedSubview:elast];

    OLSliderRow *amp = [[OLSliderRow alloc] initWithTitle:OLL(@"param.amplitude")
                                                   value:_project.amplitude min:0.0f max:1.0f];
    amp.onChange = ^(float v) {
        __strong __typeof__(weakSelf) self = weakSelf;
        self->_project.amplitude = v;
        [self refreshPreview];
    };
    [_panelStack addArrangedSubview:amp];

    OLSliderRow *sens = [[OLSliderRow alloc] initWithTitle:OLL(@"param.sensitivity")
                                                    value:_project.motionSensitivity min:0.2f max:3.0f];
    sens.onChange = ^(float v) {
        __strong __typeof__(weakSelf) self = weakSelf;
        self->_project.motionSensitivity = v;
        [self refreshPreview];
    };
    [_panelStack addArrangedSubview:sens];
}

#pragma mark - Tab: clock

- (void)buildClockTab {
    UILabel *note = [OLUI captionLabel:OLL(@"editor.clock_note")];
    note.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    [_panelStack addArrangedSubview:note];

    __weak typeof(self) weakSelf = self;
    OLSwitchRow *show = [[OLSwitchRow alloc] initWithTitle:OLL(@"editor.clock") isOn:_preview.showsClock];
    show.onChange = ^(BOOL on) {
        __strong __typeof__(weakSelf) self = weakSelf;
        self->_preview.showsClock = on;
    };
    [_panelStack addArrangedSubview:show];
}

#pragma mark - Preview helpers

- (void)refreshPreview {
    [_project sanitize];
    [_preview refreshParameters:_project config:[OLConfiguration sharedConfiguration]];
    [_preview requestRedraw];
}

- (void)loadMask {
    _mask = [[OLMaskEngine alloc] initWithImageSize:_project.imageSize];
    if (_project.maskPath) {
        [_mask loadFromPNGAtPath:_project.maskPath];
    }
    _preview.maskEngine = _mask;
    [_preview loadProject:_project config:[OLConfiguration sharedConfiguration]];
}

#pragma mark - Mask editing

- (void)presentMaskEditor {
    if (!_project.wallpaperPath) {
        [self presentPhotoPicker];
        return;
    }
    OLMaskEditorViewController *editor =
        [[OLMaskEditorViewController alloc] initWithMaskEngine:_mask
                                                 wallpaperPath:_project.wallpaperPath];
    editor.modalPresentationStyle = UIModalPresentationFullScreen;
    __weak typeof(self) weakSelf = self;
    editor.onFinish = ^(BOOL saved) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        if (saved) {
            // Persist the mask next to the wallpaper so SpringBoard sees it.
            NSString *dir = [[OLProjectStore sharedStore] directoryForProject:self->_project];
            NSString *maskPath = [dir stringByAppendingPathComponent:@"mask.png"];
            if ([self->_mask savePNGToPath:maskPath]) {
                self->_project.maskPath = maskPath;
            }
        }
        [self->_preview refreshMaskOverlay];
        [self->_preview setEngineVisible:YES];
        [self dismissViewControllerAnimated:YES completion:^{
            [self selectTab:2];
        }];
    };
    [self presentViewController:editor animated:YES completion:nil];
}

- (void)clearMask {
    [_mask clear];
    [_preview refreshMaskOverlay];
    [_preview requestRedraw];
    [self selectTab:2];
}

- (void)invertMask {
    [_mask invert];
    [_preview refreshMaskOverlay];
    [_preview requestRedraw];
    [self selectTab:2];
}

#pragma mark - Import

- (void)presentPhotoPicker {
    PHPickerConfiguration *config = [[PHPickerConfiguration alloc] init];
    config.filter = [PHPickerFilter imagesFilter];
    config.selectionLimit = 1;
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    PHPickerResult *result = results.firstObject;
    if (!result) return;

    NSItemProvider *provider = result.itemProvider;
    __weak typeof(self) weakSelf = self;
    [provider loadObjectOfClass:[UIImage class] completionHandler:^(id<NSItemProviderReading> object, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong __typeof__(weakSelf) self = weakSelf;
            if (!self) return;
            if ([object isKindOfClass:[UIImage class]]) {
                [self applyWallpaperImage:(UIImage *)object];
            }
        });
    }];
}

- (void)presentFilePicker {
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeImage]
                                                                   asCopy:YES];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller
didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) return;
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:nil];
    UIImage *img = data ? [UIImage imageWithData:data] : nil;
    if (img) [self applyWallpaperImage:img];
}

- (void)applyWallpaperImage:(UIImage *)image {
    NSString *dir = [[OLProjectStore sharedStore] directoryForProject:_project];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                             withIntermediateDirectories:YES attributes:nil error:nil];

    // Store as JPEG: a wallpaper is photographic and 32 MB of PNG per theme is
    // not acceptable on a 3 GB device.
    NSData *jpeg = UIImageJPEGRepresentation(image, 0.94);
    if (!jpeg) return;
    NSString *path = [dir stringByAppendingPathComponent:@"wallpaper.jpg"];
    if (![jpeg writeToFile:path atomically:YES]) return;

    _project.wallpaperPath = path;
    _project.imageSize = image.size;

    // A new wallpaper invalidates the old mask alignment.
    [_mask clear];
    _project.maskPath = nil;

    [_preview loadProject:_project config:[OLConfiguration sharedConfiguration]];
    [_preview setEngineVisible:YES];
    [self selectTab:1];
}

#pragma mark - Done / cancel

- (void)cancelTapped {
    if (self.onFinish) self.onFinish(NO, _project);
}

- (void)doneTapped {
    if (!_project.wallpaperPath) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:OLL(@"editor.wallpaper")
                                                                  message:OLL(@"themes.empty")
                                                           preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:OLL(@"common.ok") style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }

    OLProjectStore *store = [OLProjectStore sharedStore];
    NSError *err = nil;

    // Persist the mask if it was edited.
    if (_mask.hasContent) {
        NSString *dir = [store directoryForProject:_project];
        NSString *maskPath = [dir stringByAppendingPathComponent:@"mask.png"];
        if ([_mask savePNGToPath:maskPath]) {
            _project.maskPath = maskPath;
        }
    } else {
        _project.maskPath = nil;
    }

    // Thumbnail for the library.
    UIImage *wallpaper = [UIImage imageWithContentsOfFile:_project.wallpaperPath];
    if (wallpaper) {
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.scale = 1.0;
        CGSize thumbSize = CGSizeMake(160, 284);
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:thumbSize format:fmt];
        UIImage *thumb = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            CGFloat scale = MAX(thumbSize.width / wallpaper.size.width,
                                thumbSize.height / wallpaper.size.height);
            CGSize s = CGSizeMake(wallpaper.size.width * scale, wallpaper.size.height * scale);
            [wallpaper drawInRect:CGRectMake((thumbSize.width - s.width) * 0.5,
                                             (thumbSize.height - s.height) * 0.5,
                                             s.width, s.height)];
        }];
        NSString *thumbPath = [[store directoryForProject:_project]
                               stringByAppendingPathComponent:@"thumbnail.jpg"];
        [UIImageJPEGRepresentation(thumb, 0.85) writeToFile:thumbPath atomically:YES];
        _project.thumbnailPath = thumbPath;
    }

    if (![store saveProject:_project error:&err]) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:OLL(@"common.error")
                                                                  message:err.localizedDescription
                                                           preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:OLL(@"common.ok") style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }

    [store setActiveProject:_project error:nil];
    notify_post(OLThemeAppliedDarwinNotification.UTF8String);

    if (self.onFinish) self.onFinish(YES, _project);
}

@end
