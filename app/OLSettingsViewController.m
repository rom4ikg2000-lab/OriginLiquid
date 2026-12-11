// OLSettingsViewController.m

#import "OLSettingsViewController.h"
#import "OLUI.h"
#import "OLL10n.h"
#import "OLConstants.h"
#import "OLConfiguration.h"
#import "OLCompatibility.h"
#import "OLNotifications.h"
#import "OLProjectStore.h"
#import "OLLogger.h"
#import <notify.h>
#import <Metal/Metal.h>
#import "OLShaderLibrary.h"

@implementation OLSettingsViewController {
    UIScrollView *_scroll;
    UIStackView *_stack;
    UISegmentedControl *_profileControl;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = OLL(@"tab.settings");
    self.view.backgroundColor = [OLUI background];

    _scroll = [UIScrollView new];
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    _scroll.alwaysBounceVertical = YES;
    [self.view addSubview:_scroll];

    _stack = [UIStackView new];
    _stack.axis = UILayoutConstraintAxisVertical;
    _stack.spacing = 14;
    _stack.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:_stack];

    [NSLayoutConstraint activateConstraints:@[
        [_scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [_stack.leadingAnchor constraintEqualToAnchor:_scroll.leadingAnchor constant:20],
        [_stack.trailingAnchor constraintEqualToAnchor:_scroll.trailingAnchor constant:-20],
        [_stack.topAnchor constraintEqualToAnchor:_scroll.topAnchor constant:4],
        [_stack.bottomAnchor constraintEqualToAnchor:_scroll.bottomAnchor constant:-32],
        [_stack.widthAnchor constraintEqualToAnchor:_scroll.widthAnchor constant:-40],
    ]];

    [self buildUI];
}

- (OLConfiguration *)config {
    return [OLConfiguration sharedConfiguration];
}

- (void)save {
    [[self config] save];
    [[self config] postChangeNotification];
}

#pragma mark - UI

- (void)buildUI {
    OLConfiguration *c = [self config];
    __weak typeof(self) weakSelf = self;

    // The canonical settings pane lives in Settings.app (PreferenceBundle).
    // This screen is a mirror that writes the same CFPreferences domain.
    UILabel *mirrorNote = [OLUI captionLabel:
        @"Эти же настройки доступны в «Настройках» → OriginLiquid."];
    mirrorNote.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    [_stack addArrangedSubview:mirrorNote];

    [_stack addArrangedSubview:[[OLSectionHeader alloc] initWithTitle:OLL(@"settings.behaviour")]];

    UIView *card = [OLUI cardView];
    UIStackView *cardStack = [self verticalStackInside:card spacing:18];

    OLSwitchRow *enable = [[OLSwitchRow alloc] initWithTitle:OLL(@"settings.enable") isOn:c.enabled];
    enable.onChange = ^(BOOL on) {
        __strong __typeof__(weakSelf) self = weakSelf;
        [self config].enabled = on;
        [self save];
    };
    [cardStack addArrangedSubview:enable];

    OLSwitchRow *lock = [[OLSwitchRow alloc] initWithTitle:OLL(@"settings.lockscreen") isOn:c.lockScreenEnabled];
    lock.onChange = ^(BOOL on) {
        __strong __typeof__(weakSelf) self = weakSelf;
        [self config].lockScreenEnabled = on;
        [self save];
    };
    [cardStack addArrangedSubview:lock];

    OLSwitchRow *exp = [[OLSwitchRow alloc] initWithTitle:OLL(@"settings.experimental") isOn:c.experimentalLockScreenIntegration];
    exp.onChange = ^(BOOL on) {
        __strong __typeof__(weakSelf) self = weakSelf;
        [self config].experimentalLockScreenIntegration = on;
        [self save];
        if (on) [self showNote:OLL(@"settings.experimental_note")];
    };
    [cardStack addArrangedSubview:exp];

    UILabel *expNote = [OLUI captionLabel:OLL(@"settings.experimental_note")];
    expNote.font = [UIFont systemFontOfSize:11 weight:UIFontWeightRegular];
    [cardStack addArrangedSubview:expNote];

    OLSwitchRow *motion = [[OLSwitchRow alloc] initWithTitle:OLL(@"settings.motion") isOn:c.motionEnabled];
    motion.onChange = ^(BOOL on) {
        __strong __typeof__(weakSelf) self = weakSelf;
        [self config].motionEnabled = on;
        [self save];
    };
    [cardStack addArrangedSubview:motion];

    OLSwitchRow *touch = [[OLSwitchRow alloc] initWithTitle:OLL(@"settings.touch") isOn:c.touchEnabled];
    touch.onChange = ^(BOOL on) {
        __strong __typeof__(weakSelf) self = weakSelf;
        [self config].touchEnabled = on;
        [self save];
    };
    [cardStack addArrangedSubview:touch];

    [_stack addArrangedSubview:card];

    // --- Performance ---
    [_stack addArrangedSubview:[[OLSectionHeader alloc] initWithTitle:OLL(@"settings.performance")]];

    UIView *perfCard = [OLUI cardView];
    UIStackView *perfStack = [self verticalStackInside:perfCard spacing:18];

    UILabel *profileTitle = [OLUI labelWithText:OLL(@"settings.profile") size:15 weight:UIFontWeightRegular];
    [perfStack addArrangedSubview:profileTitle];

    _profileControl = [[UISegmentedControl alloc] initWithItems:@[
        OLL(@"profile.0"), OLL(@"profile.1"), OLL(@"profile.2"), OLL(@"profile.3")
    ]];
    _profileControl.selectedSegmentIndex = c.profile;
    _profileControl.translatesAutoresizingMaskIntoConstraints = NO;
    _profileControl.selectedSegmentTintColor = [OLUI surfaceRaised];
    [_profileControl setTitleTextAttributes:@{NSForegroundColorAttributeName: [OLUI textPrimary]}
                                   forState:UIControlStateNormal];
    [_profileControl addTarget:self action:@selector(profileChanged:) forControlEvents:UIControlEventValueChanged];
    [perfStack addArrangedSubview:_profileControl];

    OLSwitchRow *adaptive = [[OLSwitchRow alloc] initWithTitle:OLL(@"settings.adaptive") isOn:c.adaptiveFPSEnabled];
    adaptive.onChange = ^(BOOL on) {
        __strong __typeof__(weakSelf) self = weakSelf;
        [self config].adaptiveFPSEnabled = on;
        [self save];
    };
    [perfStack addArrangedSubview:adaptive];

    OLSwitchRow *idle = [[OLSwitchRow alloc] initWithTitle:OLL(@"settings.idle") isOn:c.idleFreezeEnabled];
    idle.onChange = ^(BOOL on) {
        __strong __typeof__(weakSelf) self = weakSelf;
        [self config].idleFreezeEnabled = on;
        [self save];
    };
    [perfStack addArrangedSubview:idle];

    OLSwitchRow *low = [[OLSwitchRow alloc] initWithTitle:OLL(@"settings.lowpower") isOn:c.respectLowPowerMode];
    low.onChange = ^(BOOL on) {
        __strong __typeof__(weakSelf) self = weakSelf;
        [self config].respectLowPowerMode = on;
        [self save];
    };
    [perfStack addArrangedSubview:low];

    OLSwitchRow *debug = [[OLSwitchRow alloc] initWithTitle:OLL(@"settings.debug") isOn:c.debugLogging];
    debug.onChange = ^(BOOL on) {
        __strong __typeof__(weakSelf) self = weakSelf;
        [self config].debugLogging = on;
        OLLogSetEnabled(on);
        [self save];
    };
    [perfStack addArrangedSubview:debug];

    OLSliderRow *sensitivity = [[OLSliderRow alloc] initWithTitle:OLL(@"param.sensitivity")
                                                            value:c.motionSensitivity min:0.2f max:3.0f];
    sensitivity.onChange = ^(float v) {
        __strong __typeof__(weakSelf) self = weakSelf;
        [self config].motionSensitivity = v;
        [[self config] save];
    };
    [perfStack addArrangedSubview:sensitivity];

    OLSliderRow *damping = [[OLSliderRow alloc] initWithTitle:OLL(@"param.damping")
                                                        value:c.physicsDamping min:0.2f max:2.0f];
    damping.onChange = ^(float v) {
        __strong __typeof__(weakSelf) self = weakSelf;
        [self config].physicsDamping = v;
        [[self config] save];
    };
    [perfStack addArrangedSubview:damping];

    [_stack addArrangedSubview:perfCard];

    // --- Tools ---
    [_stack addArrangedSubview:[[OLSectionHeader alloc] initWithTitle:OLL(@"settings.tools")]];

    UIStackView *tools = [UIStackView new];
    tools.axis = UILayoutConstraintAxisVertical;
    tools.spacing = 10;

    [tools addArrangedSubview:[self toolButton:OLL(@"settings.reload") action:@selector(reloadConfig)]];
    [tools addArrangedSubview:[self toolButton:OLL(@"settings.compat") action:@selector(checkCompatibility)]];
    [tools addArrangedSubview:[self toolButton:OLL(@"settings.diagnostics") action:@selector(exportDiagnostics)]];
    [tools addArrangedSubview:[self toolButton:OLL(@"settings.disable_engine") action:@selector(disableEngine)]];
    [tools addArrangedSubview:[self toolButton:OLL(@"settings.restore") action:@selector(restoreStock)]];
    [tools addArrangedSubview:[self toolButton:OLL(@"settings.reset") action:@selector(resetSettings)]];

    [_stack addArrangedSubview:tools];

    UILabel *version = [OLUI monoLabel:[NSString stringWithFormat:@"OriginLiquid %@ · %@",
                                        OL_VERSION_STRING, OLDeviceIdentifier()]
                                  size:11];
    version.textAlignment = NSTextAlignmentCenter;
    [_stack addArrangedSubview:version];
}

- (UIStackView *)verticalStackInside:(UIView *)card spacing:(CGFloat)spacing {
    UIStackView *s = [UIStackView new];
    s.axis = UILayoutConstraintAxisVertical;
    s.spacing = spacing;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:s];
    [NSLayoutConstraint activateConstraints:@[
        [s.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [s.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [s.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [s.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16],
    ]];
    return s;
}

- (UIButton *)toolButton:(NSString *)title action:(SEL)action {
    UIButton *b = [OLUI secondaryButtonWithTitle:title target:self action:action];
    b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 16);
    [b.heightAnchor constraintEqualToConstant:46].active = YES;
    return b;
}

#pragma mark - Actions

- (void)profileChanged:(UISegmentedControl *)seg {
    [self config].profile = (OLPerformanceProfile)seg.selectedSegmentIndex;
    [self save];
}

- (void)reloadConfig {
    [[self config] reload];
    [self save];
    [self showNote:OLL(@"settings.saved")];
    [self refreshUI];
}

- (void)refreshUI {
    for (UIView *v in _stack.arrangedSubviews) {
        [_stack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    [self buildUI];
}

- (void)checkCompatibility {
    // The wallpaper-container probe only makes sense inside SpringBoard; the
    // app reports class availability instead (see OLCompatibility::summary).
    NSString *summary = [OLCompatibility summary];
    NSString *candidates = @"";

    // Compile the shaders right here: this is the only way to find out on the
    // device whether the embedded MSL is accepted, since the build host has no
    // Metal compiler.
    NSError *shaderError = nil;
    NSString *how = nil;
    id<MTLDevice> device = [OLCompatibility defaultDeviceWithMethod:&how];
    if (!device) {
        // Say so plainly instead of handing nil to the shader library and
        // reporting a misleading compile failure.
        candidates = [candidates stringByAppendingFormat:
                      @"\nshader library: SKIPPED - no Metal device (%@)", how ?: @"?"];
    } else {
        id<MTLLibrary> lib = [OLShaderLibrary sharedLibraryForDevice:device error:&shaderError];
        if (lib) {
            candidates = [candidates stringByAppendingFormat:
                          @"\nshader library: OK (%.1f ms)", [OLShaderLibrary lastCompileDuration] * 1000.0];
        } else {
            candidates = [candidates stringByAppendingFormat:@"\nshader library: FAILED\n%@",
                          shaderError.localizedDescription ?: [OLShaderLibrary lastCompileLog]];
        }
    }

    UIAlertController *a = [UIAlertController alertControllerWithTitle:OLL(@"settings.compat")
                                                              message:[summary stringByAppendingString:candidates]
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:OLL(@"common.close") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:OLL(@"common.ok") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        UIPasteboard.generalPasteboard.string = [summary stringByAppendingString:candidates];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)exportDiagnostics {
    NSString *text = OLLogExportText();
    text = [text stringByAppendingFormat:@"\n\n== compatibility ==\n%@", [OLCompatibility summary]];

    UIActivityViewController *avc = [[UIActivityViewController alloc] initWithActivityItems:@[text]
                                                                     applicationActivities:nil];
    avc.popoverPresentationController.sourceView = self.view;
    avc.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width * 0.5,
                                                              self.view.bounds.size.height * 0.5, 1, 1);
    [self presentViewController:avc animated:YES completion:nil];
}

- (void)disableEngine {
    [self config].enabled = NO;
    [self config].experimentalLockScreenIntegration = NO;
    [self save];
    [[OLProjectStore sharedStore] setActiveProject:nil error:nil];
    notify_post(OLThemeAppliedDarwinNotification.UTF8String);
    [self showNote:OLL(@"home.disabled")];
    [self refreshUI];
}

- (void)restoreStock {
    [self config].enabled = NO;
    [self config].experimentalLockScreenIntegration = NO;
    [self save];
    notify_post(OLConfigChangedDarwinNotification.UTF8String);
    [self showNote:OLL(@"settings.restore")];
    [self refreshUI];
}

- (void)resetSettings {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:OLL(@"settings.reset")
                                                              message:nil
                                                       preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:OLL(@"settings.reset") style:UIAlertActionStyleDestructive
                                       handler:^(UIAlertAction *x) {
        [[self config] resetToDefaults];
        [self save];
        [self refreshUI];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:OLL(@"common.close") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width * 0.5,
                                                            self.view.bounds.size.height * 0.5, 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

- (void)showNote:(NSString *)text {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil
                                                              message:text
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [self presentViewController:a animated:YES completion:nil];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [a dismissViewControllerAnimated:YES completion:nil];
    });
}

@end
