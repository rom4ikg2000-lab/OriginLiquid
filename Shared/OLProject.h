// OLProject.h
// A saved theme: wallpaper, mask, effect choice, physics parameters, crop.

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

@interface OLProject : NSObject

@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *name;

// Absolute paths inside the theme directory.
@property (nonatomic, copy, nullable) NSString *wallpaperPath;
@property (nonatomic, copy, nullable) NSString *maskPath;
@property (nonatomic, copy, nullable) NSString *thumbnailPath;

@property (nonatomic) NSInteger effectId;

// Effect parameters (all normalized, defaults tuned on the reference look).
@property (nonatomic) float intensity;       // 0..1
@property (nonatomic) float refraction;      // 0..2
@property (nonatomic) float elasticity;      // 0..1
@property (nonatomic) float viscosity;       // 0..1
@property (nonatomic) float amplitude;       // 0..1
@property (nonatomic) float highlight;       // 0..1
@property (nonatomic) float depth;           // 0..1
@property (nonatomic) float maxDisplacement;
@property (nonatomic) float maskFeather;     // 0..1
@property (nonatomic) float chromatic;       // 0..1

// Crop (aspect fill).
@property (nonatomic) float cropZoom;        // >= 1
@property (nonatomic) float cropPanX;        // -1..1
@property (nonatomic) float cropPanY;        // -1..1

@property (nonatomic) float motionSensitivity;
@property (nonatomic) NSInteger profile;
@property (nonatomic) NSInteger formatVersion;
@property (nonatomic) CGSize imageSize;

@property (nonatomic, copy) NSDate *createdAt;
@property (nonatomic, copy) NSDate *updatedAt;

+ (instancetype)defaultProject;

- (NSDictionary *)manifestDictionary;
- (instancetype)initWithManifest:(NSDictionary *)manifest;

// Clamps every parameter into its valid range; called after import and after
// any UI edit so the renderer never receives out-of-range values.
- (void)sanitize;

- (NSString *)displaySubtitle;

@end

NS_ASSUME_NONNULL_END
