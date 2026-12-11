// OLUI.m

#import "OLUI.h"

@implementation OLUI

+ (UIColor *)background { return [UIColor colorWithRed:0.043 green:0.043 blue:0.051 alpha:1.0]; }
+ (UIColor *)surface { return [UIColor colorWithRed:0.11 green:0.11 blue:0.118 alpha:1.0]; }
+ (UIColor *)surfaceRaised { return [UIColor colorWithRed:0.145 green:0.145 blue:0.157 alpha:1.0]; }
+ (UIColor *)accent { return [UIColor colorWithRed:0.92 green:0.92 blue:0.94 alpha:1.0]; }
+ (UIColor *)textPrimary { return [UIColor colorWithWhite:0.96 alpha:1.0]; }
+ (UIColor *)textSecondary { return [UIColor colorWithWhite:0.56 alpha:1.0]; }
+ (UIColor *)separator { return [UIColor colorWithWhite:1.0 alpha:0.07]; }

+ (UILabel *)labelWithText:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight {
    UILabel *l = [UILabel new];
    l.text = text;
    l.textColor = [self textPrimary];
    l.font = [UIFont systemFontOfSize:size weight:weight];
    l.numberOfLines = 0;
    return l;
}

+ (UILabel *)titleLabel:(NSString *)text {
    return [self labelWithText:text size:28 weight:UIFontWeightBold];
}

+ (UILabel *)captionLabel:(NSString *)text {
    UILabel *l = [self labelWithText:text size:13 weight:UIFontWeightRegular];
    l.textColor = [self textSecondary];
    return l;
}

+ (UILabel *)monoLabel:(NSString *)text size:(CGFloat)size {
    UILabel *l = [UILabel new];
    l.text = text;
    l.textColor = [self textSecondary];
    l.font = [UIFont monospacedSystemFontOfSize:size weight:UIFontWeightRegular];
    return l;
}

+ (UIView *)cardView {
    UIView *v = [UIView new];
    v.backgroundColor = [self surface];
    v.layer.cornerRadius = 18.0;
    v.layer.cornerCurve = kCACornerCurveContinuous;
    v.translatesAutoresizingMaskIntoConstraints = NO;
    return v;
}

+ (UIButton *)primaryButtonWithTitle:(NSString *)title target:(id)target action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    b.backgroundColor = [self accent];
    b.layer.cornerRadius = 14.0;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    if (target && action) [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

+ (UIButton *)secondaryButtonWithTitle:(NSString *)title target:(id)target action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[self textPrimary] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    b.backgroundColor = [self surfaceRaised];
    b.layer.cornerRadius = 14.0;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    if (target && action) [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

+ (UIButton *)symbolButton:(NSString *)symbolName target:(id)target action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImage *img = [UIImage systemImageNamed:symbolName];
    [b setImage:img forState:UIControlStateNormal];
    b.tintColor = [self textPrimary];
    b.backgroundColor = [self surfaceRaised];
    b.layer.cornerRadius = 12.0;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    if (target && action) [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

+ (UISwitch *)toggleSwitch {
    UISwitch *s = [UISwitch new];
    s.onTintColor = [UIColor colorWithRed:0.30 green:0.78 blue:0.52 alpha:1.0];
    s.translatesAutoresizingMaskIntoConstraints = NO;
    return s;
}

+ (void)styleNavigationBar:(UINavigationBar *)bar {
    UINavigationBarAppearance *ap = [UINavigationBarAppearance new];
    [ap configureWithOpaqueBackground];
    ap.backgroundColor = [self background];
    ap.shadowColor = [self separator];
    ap.titleTextAttributes = @{ NSForegroundColorAttributeName: [self textPrimary] };
    ap.largeTitleTextAttributes = @{ NSForegroundColorAttributeName: [self textPrimary] };
    bar.standardAppearance = ap;
    bar.scrollEdgeAppearance = ap;
    bar.compactAppearance = ap;
    bar.tintColor = [self textPrimary];
}

+ (void)styleTabBar:(UITabBar *)bar {
    UITabBarAppearance *ap = [UITabBarAppearance new];
    [ap configureWithOpaqueBackground];
    ap.backgroundColor = [self background];
    ap.shadowColor = [self separator];
    bar.standardAppearance = ap;
    bar.scrollEdgeAppearance = ap;
    bar.tintColor = [self textPrimary];
    bar.unselectedItemTintColor = [self textSecondary];
}

@end

#pragma mark - Slider row

@implementation OLSliderRow {
    UILabel *_titleLabel;
    UILabel *_valueLabel;
}

- (instancetype)initWithTitle:(NSString *)title value:(float)value min:(float)min max:(float)max {
    self = [super init];
    if (!self) return nil;

    self.translatesAutoresizingMaskIntoConstraints = NO;

    _titleLabel = [OLUI labelWithText:title size:15 weight:UIFontWeightRegular];
    _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;

    _valueLabel = [OLUI monoLabel:@"" size:13];
    _valueLabel.textAlignment = NSTextAlignmentRight;
    _valueLabel.translatesAutoresizingMaskIntoConstraints = NO;

    _slider = [UISlider new];
    _slider.minimumValue = min;
    _slider.maximumValue = max;
    _slider.value = value;
    _slider.minimumTrackTintColor = [OLUI textPrimary];
    _slider.maximumTrackTintColor = [UIColor colorWithWhite:1.0 alpha:0.14];
    _slider.translatesAutoresizingMaskIntoConstraints = NO;
    [_slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];

    [self addSubview:_titleLabel];
    [self addSubview:_valueLabel];
    [self addSubview:_slider];

    [NSLayoutConstraint activateConstraints:@[
        [_titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_titleLabel.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_valueLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_valueLabel.centerYAnchor constraintEqualToAnchor:_titleLabel.centerYAnchor],
        [_slider.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_slider.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_slider.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:6],
        [_slider.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
    ]];

    [self updateValueLabel];
    return self;
}

- (void)sliderChanged:(UISlider *)slider {
    [self updateValueLabel];
    if (self.onChange) self.onChange(slider.value);
}

- (void)updateValueLabel {
    if (self.valueFormatter) {
        _valueLabel.text = self.valueFormatter(_slider.value);
    } else {
        _valueLabel.text = [NSString stringWithFormat:@"%.2f", _slider.value];
    }
}

- (void)setValueFormatter:(NSString *(^)(float))valueFormatter {
    _valueFormatter = [valueFormatter copy];
    [self updateValueLabel];
}

@end

#pragma mark - Switch row

@implementation OLSwitchRow

- (instancetype)initWithTitle:(NSString *)title isOn:(BOOL)isOn {
    self = [super init];
    if (!self) return nil;
    self.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *l = [OLUI labelWithText:title size:15 weight:UIFontWeightRegular];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:l];

    _toggle = [OLUI toggleSwitch];
    _toggle.on = isOn;
    [_toggle addTarget:self action:@selector(toggled:) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_toggle];

    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [l.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [l.trailingAnchor constraintLessThanOrEqualToAnchor:_toggle.leadingAnchor constant:-12],
        [_toggle.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_toggle.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_toggle.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
    ]];
    return self;
}

- (void)toggled:(UISwitch *)s {
    if (self.onChange) self.onChange(s.isOn);
}

@end

#pragma mark - Section header

@implementation OLSectionHeader

- (instancetype)initWithTitle:(NSString *)title {
    self = [super init];
    if (!self) return nil;
    self.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *l = [OLUI labelWithText:[title uppercaseString] size:12 weight:UIFontWeightSemibold];
    l.textColor = [OLUI textSecondary];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:l];

    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:4],
        [l.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [l.topAnchor constraintEqualToAnchor:self.topAnchor constant:8],
        [l.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
    ]];
    return self;
}

@end
