// OLUI.h
// Shared dark-graphite UI vocabulary: colours, typography, cards, buttons and
// a reusable slider row. No gradients, no decorative colour — OLED friendly.

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface OLUI : NSObject

+ (UIColor *)background;
+ (UIColor *)surface;        // card
+ (UIColor *)surfaceRaised;  // sheet / bar
+ (UIColor *)accent;
+ (UIColor *)textPrimary;
+ (UIColor *)textSecondary;
+ (UIColor *)separator;

+ (UILabel *)labelWithText:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight;
+ (UILabel *)titleLabel:(NSString *)text;
+ (UILabel *)captionLabel:(NSString *)text;
+ (UILabel *)monoLabel:(NSString *)text size:(CGFloat)size;

+ (UIView *)cardView;
+ (UIButton *)primaryButtonWithTitle:(NSString *)title target:(id)target action:(SEL)action;
+ (UIButton *)secondaryButtonWithTitle:(NSString *)title target:(id)target action:(SEL)action;
+ (UIButton *)symbolButton:(NSString *)symbolName target:(id)target action:(SEL)action;
+ (UISwitch *)toggleSwitch;

// Applies the graphite appearance to navigation bars / tab bars.
+ (void)styleNavigationBar:(UINavigationBar *)bar;
+ (void)styleTabBar:(UITabBar *)bar;

@end

#pragma mark - Slider row

@interface OLSliderRow : UIView

- (instancetype)initWithTitle:(NSString *)title
                        value:(float)value
                          min:(float)min
                          max:(float)max;

@property (nonatomic, readonly) UISlider *slider;
@property (nonatomic, copy, nullable) void (^onChange)(float value);

// Formats the trailing value label; default is two decimals.
@property (nonatomic, copy, nullable) NSString * (^valueFormatter)(float value);

@end

#pragma mark - Switch row

@interface OLSwitchRow : UIView

- (instancetype)initWithTitle:(NSString *)title isOn:(BOOL)isOn;
@property (nonatomic, readonly) UISwitch *toggle;
@property (nonatomic, copy, nullable) void (^onChange)(BOOL isOn);

@end

#pragma mark - Section header

@interface OLSectionHeader : UIView
- (instancetype)initWithTitle:(NSString *)title;
@end

NS_ASSUME_NONNULL_END
