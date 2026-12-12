// OLHomeViewController.m

#import "OLHomeViewController.h"
#import "OLEditorViewController.h"
#import "OLPreviewView.h"
#import "OLUI.h"
#import "OLL10n.h"
#import "OLConstants.h"
#import "OLConfiguration.h"
#import "OLNotifications.h"
#import "OLProject.h"
#import "OLProjectStore.h"
#import "OLCompatibility.h"
#import "OLMetalView.h"
#import <notify.h>

@implementation OLHomeViewController {
    OLPreviewView *_preview;
    UILabel *_themeNameLabel;
    UILabel *_themeSubtitleLabel;
    UIView *_statusCard;
    UILabel *_tweakValue;
    UILabel *_lockValue;
    UILabel *_engineValue;
    UILabel *_fpsValue;
    UIScrollView *_libraryScroll;
    UIStackView *_libraryStack;
    OLProject *_project;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"OriginLiquid";
    self.view.backgroundColor = [OLUI background];

    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    scroll.contentInset = UIEdgeInsetsMake(0, 0, 32, 0);
    [self.view addSubview:scroll];

    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 18;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [stack.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor constant:-20],
        [stack.topAnchor constraintEqualToAnchor:scroll.topAnchor constant:4],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor constant:-20],
        [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor constant:-40],
    ]];

    UILabel *subtitle = [OLUI captionLabel:OLL(@"home.subtitle")];
    [stack addArrangedSubview:subtitle];

    // --- Preview card ---
    UIView *previewCard = [OLUI cardView];
    previewCard.backgroundColor = [UIColor blackColor];
    previewCard.layer.cornerRadius = 24.0;
    previewCard.clipsToBounds = YES;

    _preview = [[OLPreviewView alloc] initWithFrame:CGRectZero];
    _preview.translatesAutoresizingMaskIntoConstraints = NO;
    _preview.showsClock = YES;
    _preview.interactive = YES;
    _preview.layer.cornerRadius = 0;
    [previewCard addSubview:_preview];

    __weak typeof(self) weakSelf = self;
    _preview.onStats = ^(double fps, double frameMs) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        self->_fpsValue.text = [NSString stringWithFormat:@"%.0f fps · %.1f ms", fps, frameMs];
    };

    // The card must be in the view hierarchy BEFORE a constraint between it and
    // self.view is activated. Otherwise UIKit raises
    // NSLayoutConstraintIsPotentiallyDanglyInContainer ("no common ancestor")
    // and the app aborts during viewDidLoad. This was a real crash on device.
    [stack addArrangedSubview:previewCard];

    [NSLayoutConstraint activateConstraints:@[
        [_preview.leadingAnchor constraintEqualToAnchor:previewCard.leadingAnchor],
        [_preview.trailingAnchor constraintEqualToAnchor:previewCard.trailingAnchor],
        [_preview.topAnchor constraintEqualToAnchor:previewCard.topAnchor],
        [_preview.bottomAnchor constraintEqualToAnchor:previewCard.bottomAnchor],
        [previewCard.heightAnchor constraintEqualToAnchor:self.view.widthAnchor multiplier:1.55],
    ]];

    // --- Theme info ---
    _themeNameLabel = [OLUI labelWithText:OLL(@"home.no_theme") size:22 weight:UIFontWeightSemibold];
    _themeSubtitleLabel = [OLUI captionLabel:@""];
    [stack addArrangedSubview:_themeNameLabel];
    [stack addArrangedSubview:_themeSubtitleLabel];

    // --- Buttons ---
    UIStackView *buttons = [UIStackView new];
    buttons.axis = UILayoutConstraintAxisHorizontal;
    buttons.spacing = 10;
    buttons.distribution = UIStackViewDistributionFillEqually;

    UIButton *newBtn = [OLUI primaryButtonWithTitle:OLL(@"home.new_theme") target:self action:@selector(createTheme)];
    UIButton *editBtn = [OLUI secondaryButtonWithTitle:OLL(@"home.edit") target:self action:@selector(editTheme)];
    UIButton *applyBtn = [OLUI secondaryButtonWithTitle:OLL(@"home.apply") target:self action:@selector(applyTheme)];
    [buttons addArrangedSubview:newBtn];
    [buttons addArrangedSubview:editBtn];
    [buttons addArrangedSubview:applyBtn];
    [buttons.heightAnchor constraintEqualToConstant:46].active = YES;
    [stack addArrangedSubview:buttons];

    // --- Status card ---
    _statusCard = [OLUI cardView];
    UIStackView *statusStack = [UIStackView new];
    statusStack.axis = UILayoutConstraintAxisVertical;
    statusStack.spacing = 12;
    statusStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_statusCard addSubview:statusStack];

    [NSLayoutConstraint activateConstraints:@[
        [statusStack.leadingAnchor constraintEqualToAnchor:_statusCard.leadingAnchor constant:16],
        [statusStack.trailingAnchor constraintEqualToAnchor:_statusCard.trailingAnchor constant:-16],
        [statusStack.topAnchor constraintEqualToAnchor:_statusCard.topAnchor constant:16],
        [statusStack.bottomAnchor constraintEqualToAnchor:_statusCard.bottomAnchor constant:-16],
    ]];

    UILabel *statusTitle = [OLUI labelWithText:OLL(@"home.status") size:15 weight:UIFontWeightSemibold];
    [statusStack addArrangedSubview:statusTitle];

    _tweakValue = [self addStatusRowTo:statusStack title:OLL(@"home.status_tweak")];
    _lockValue = [self addStatusRowTo:statusStack title:OLL(@"home.status_lockscreen")];
    _engineValue = [self addStatusRowTo:statusStack title:OLL(@"home.status_engine")];
    _fpsValue = [self addStatusRowTo:statusStack title:OLL(@"home.status_fps")];

    [stack addArrangedSubview:_statusCard];

    // --- Library ---
    UILabel *libraryTitle = [OLUI labelWithText:OLL(@"home.library") size:17 weight:UIFontWeightSemibold];
    [stack addArrangedSubview:libraryTitle];

    _libraryScroll = [UIScrollView new];
    _libraryScroll.showsHorizontalScrollIndicator = NO;
    _libraryScroll.translatesAutoresizingMaskIntoConstraints = NO;
    _libraryStack = [UIStackView new];
    _libraryStack.axis = UILayoutConstraintAxisHorizontal;
    _libraryStack.spacing = 12;
    _libraryStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_libraryScroll addSubview:_libraryStack];

    [NSLayoutConstraint activateConstraints:@[
        [_libraryScroll.heightAnchor constraintEqualToConstant:150],
        [_libraryStack.leadingAnchor constraintEqualToAnchor:_libraryScroll.leadingAnchor],
        [_libraryStack.trailingAnchor constraintEqualToAnchor:_libraryScroll.trailingAnchor],
        [_libraryStack.topAnchor constraintEqualToAnchor:_libraryScroll.topAnchor],
        [_libraryStack.bottomAnchor constraintEqualToAnchor:_libraryScroll.bottomAnchor],
        [_libraryStack.heightAnchor constraintEqualToAnchor:_libraryScroll.heightAnchor],
    ]];
    [stack addArrangedSubview:_libraryScroll];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(storeChanged)
                                                 name:OLThemeStoreDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(appWillEnterForeground)
                                                 name:UIApplicationWillEnterForegroundNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UILabel *)addStatusRowTo:(UIStackView *)stack title:(NSString *)title {
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    UILabel *t = [OLUI labelWithText:title size:14 weight:UIFontWeightRegular];
    t.textColor = [OLUI textSecondary];
    UILabel *v = [OLUI monoLabel:@"—" size:13];
    v.textAlignment = NSTextAlignmentRight;
    v.textColor = [OLUI textPrimary];
    [row addArrangedSubview:t];
    [row addArrangedSubview:v];
    [stack addArrangedSubview:row];
    return v;
}

#pragma mark - Lifecycle

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadTheme];
    [self refreshStatus];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [_preview setEngineVisible:YES];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [_preview setEngineVisible:NO];
}

- (void)appWillEnterForeground {
    [self reloadTheme];
    [_preview setEngineVisible:YES];
}

- (void)storeChanged {
    [self reloadTheme];
}

- (void)reloadTheme {
    OLProjectStore *store = [OLProjectStore sharedStore];
    _project = [store activeProject];
    if (!_project) {
        NSArray *all = [store allProjects];
        if (all.count > 0) {
            _project = all.firstObject;
            [store setActiveProject:_project error:nil];
        }
    }

    if (_project) {
        _themeNameLabel.text = _project.name;
        _themeSubtitleLabel.text = _project.displaySubtitle;
        [_preview loadProject:_project config:[OLConfiguration sharedConfiguration]];
    } else {
        _themeNameLabel.text = OLL(@"home.no_theme");
        _themeSubtitleLabel.text = OLL(@"themes.empty");
    }
    [self rebuildLibrary];
}

- (void)rebuildLibrary {
    for (UIView *v in _libraryStack.arrangedSubviews) {
        [_libraryStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }

    NSArray<OLProject *> *projects = [[OLProjectStore sharedStore] allProjects];
    if (projects.count == 0) {
        UILabel *empty = [OLUI captionLabel:OLL(@"themes.empty")];
        [_libraryStack addArrangedSubview:empty];
        return;
    }

    NSInteger index = 0;
    for (OLProject *p in projects) {
        if (index++ >= 12) break;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.translatesAutoresizingMaskIntoConstraints = NO;
        b.layer.cornerRadius = 14.0;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.clipsToBounds = YES;
        b.backgroundColor = [OLUI surface];
        b.tag = (NSInteger)[projects indexOfObject:p];

        UIImage *thumb = p.wallpaperPath ? [UIImage imageWithContentsOfFile:p.wallpaperPath] : nil;
        if (thumb) {
            [b setImage:thumb forState:UIControlStateNormal];
            b.imageView.contentMode = UIViewContentModeScaleAspectFill;
        } else {
            [b setImage:[UIImage systemImageNamed:@"photo"] forState:UIControlStateNormal];
            b.tintColor = [OLUI textSecondary];
        }
        [b addTarget:self action:@selector(libraryItemTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_libraryStack addArrangedSubview:b];
        [NSLayoutConstraint activateConstraints:@[
            [b.widthAnchor constraintEqualToConstant:84],
            [b.heightAnchor constraintEqualToConstant:150],
        ]];
    }
}

- (void)libraryItemTapped:(UIButton *)sender {
    NSArray<OLProject *> *projects = [[OLProjectStore sharedStore] allProjects];
    if (sender.tag < 0 || sender.tag >= (NSInteger)projects.count) return;
    OLProject *p = projects[sender.tag];
    _project = p;
    [[OLProjectStore sharedStore] setActiveProject:p error:nil];
    notify_post(OLThemeAppliedDarwinNotification.UTF8String);
    _themeNameLabel.text = p.name;
    _themeSubtitleLabel.text = p.displaySubtitle;
    [_preview loadProject:p config:[OLConfiguration sharedConfiguration]];
}

- (void)refreshStatus {
    OLConfiguration *c = [OLConfiguration sharedConfiguration];
    _tweakValue.text = c.enabled ? OLL(@"home.enabled") : OLL(@"home.disabled");
    if (!c.experimentalLockScreenIntegration) {
        _lockValue.text = OLL(@"home.experimental_off");
    } else {
        _lockValue.text = c.lockScreenEnabled ? OLL(@"home.enabled") : OLL(@"home.disabled");
    }
    _engineValue.text = _preview.metalView.engineStateName ?: @"—";
    _engineValue.textColor = [OLUI textPrimary];
}

#pragma mark - Actions

- (void)createTheme {
    OLProject *p = [[OLProjectStore sharedStore] createProjectWithName:
                    [NSString stringWithFormat:@"%@ %lu", OLL(@"home.new_theme"),
                     (unsigned long)([[OLProjectStore sharedStore] allProjects].count + 1)]];
    [self presentEditorForProject:p isNew:YES];
}

- (void)editTheme {
    if (!_project) {
        [self createTheme];
        return;
    }
    [self presentEditorForProject:_project isNew:NO];
}

- (void)presentEditorForProject:(OLProject *)project isNew:(BOOL)isNew {
    [_preview setEngineVisible:NO];
    OLEditorViewController *editor = [[OLEditorViewController alloc] initWithProject:project isNew:isNew];
    __weak typeof(self) weakSelf = self;
    editor.onFinish = ^(BOOL applied, OLProject *result) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        [self dismissViewControllerAnimated:YES completion:^{
            [self reloadTheme];
            [self refreshStatus];
            [self->_preview setEngineVisible:YES];
        }];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [OLUI styleNavigationBar:nav.navigationBar];
    nav.navigationBarHidden = YES;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)applyTheme {
    if (!_project) return;
    NSError *err = nil;
    if (![[OLProjectStore sharedStore] setActiveProject:_project error:&err]) {
        [self showAlert:OLL(@"common.error") message:err.localizedDescription];
        return;
    }
    notify_post(OLThemeAppliedDarwinNotification.UTF8String);
    [self refreshStatus];
    [self showAlert:OLL(@"themes.applied") message:_project.name];
}

- (void)showAlert:(NSString *)title message:(NSString *)message {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title
                                                              message:message
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:OLL(@"common.ok")
                                          style:UIAlertActionStyleDefault
                                        handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
