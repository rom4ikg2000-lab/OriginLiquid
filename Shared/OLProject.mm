// OLProject.mm

#import "OLProject.h"
#import "OLConstants.h"
#import <math.h>

static float clampf(float v, float lo, float hi) {
    if (!isfinite(v)) return lo;
    return v < lo ? lo : (v > hi ? hi : v);
}

@implementation OLProject

+ (instancetype)defaultProject {
    OLProject *p = [OLProject new];
    p.identifier = [[NSUUID UUID] UUIDString];
    p.name = @"Untitled";
    p.effectId = 1;             // Water Drop
    p.intensity = 0.92f;
    p.refraction = 1.0f;
    p.elasticity = 0.55f;
    p.viscosity = 0.45f;
    p.amplitude = 0.55f;
    p.highlight = 0.75f;
    p.depth = 0.6f;
    p.maxDisplacement = 0.055f;
    p.maskFeather = 0.18f;
    p.chromatic = 0.0f;
    p.cropZoom = 1.0f;
    p.cropPanX = 0.0f;
    p.cropPanY = 0.0f;
    p.motionSensitivity = 1.0f;
    p.profile = 1;
    p.formatVersion = OL_PROJECT_FORMAT_VERSION;
    p.imageSize = CGSizeZero;
    p.createdAt = [NSDate date];
    p.updatedAt = p.createdAt;
    return p;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        OLProject *d = nil;
        (void)d;
        // Defaults mirrored from +defaultProject without recursion.
        _identifier = [[NSUUID UUID] UUIDString];
        _name = @"Untitled";
        _effectId = 1;
        _intensity = 0.92f;
        _refraction = 1.0f;
        _elasticity = 0.55f;
        _viscosity = 0.45f;
        _amplitude = 0.55f;
        _highlight = 0.75f;
        _depth = 0.6f;
        _maxDisplacement = 0.055f;
        _maskFeather = 0.18f;
        _chromatic = 0.0f;
        _cropZoom = 1.0f;
        _cropPanX = 0.0f;
        _cropPanY = 0.0f;
        _motionSensitivity = 1.0f;
        _profile = 1;
        _formatVersion = OL_PROJECT_FORMAT_VERSION;
        _imageSize = CGSizeZero;
        _createdAt = [NSDate date];
        _updatedAt = _createdAt;
    }
    return self;
}

- (void)sanitize {
    _effectId = (_effectId >= 0 && _effectId < 7) ? _effectId : 1;
    _intensity = clampf(_intensity, 0.0f, 1.0f);
    _refraction = clampf(_refraction, 0.0f, 2.0f);
    _elasticity = clampf(_elasticity, 0.0f, 1.0f);
    _viscosity = clampf(_viscosity, 0.0f, 1.0f);
    _amplitude = clampf(_amplitude, 0.0f, 1.0f);
    _highlight = clampf(_highlight, 0.0f, 1.0f);
    _depth = clampf(_depth, 0.0f, 1.0f);
    _maxDisplacement = clampf(_maxDisplacement, 0.0f, 0.15f);
    _maskFeather = clampf(_maskFeather, 0.0f, 1.0f);
    _chromatic = clampf(_chromatic, 0.0f, 1.0f);
    _cropZoom = clampf(_cropZoom, 1.0f, 4.0f);
    _cropPanX = clampf(_cropPanX, -1.0f, 1.0f);
    _cropPanY = clampf(_cropPanY, -1.0f, 1.0f);
    _motionSensitivity = clampf(_motionSensitivity, 0.2f, 3.0f);
    _profile = (_profile >= 0 && _profile <= 3) ? _profile : 1;
    if (_name.length == 0) _name = @"Untitled";
}

- (NSDictionary *)manifestDictionary {
    [self sanitize];
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"formatVersion"] = @(_formatVersion);
    d[@"identifier"] = _identifier ?: @"";
    d[@"name"] = _name ?: @"Untitled";
    d[@"effectId"] = @(_effectId);
    d[@"intensity"] = @(_intensity);
    d[@"refraction"] = @(_refraction);
    d[@"elasticity"] = @(_elasticity);
    d[@"viscosity"] = @(_viscosity);
    d[@"amplitude"] = @(_amplitude);
    d[@"highlight"] = @(_highlight);
    d[@"depth"] = @(_depth);
    d[@"maxDisplacement"] = @(_maxDisplacement);
    d[@"maskFeather"] = @(_maskFeather);
    d[@"chromatic"] = @(_chromatic);
    d[@"cropZoom"] = @(_cropZoom);
    d[@"cropPanX"] = @(_cropPanX);
    d[@"cropPanY"] = @(_cropPanY);
    d[@"motionSensitivity"] = @(_motionSensitivity);
    d[@"profile"] = @(_profile);
    d[@"imageWidth"] = @(_imageSize.width);
    d[@"imageHeight"] = @(_imageSize.height);
    d[@"createdAt"] = @([_createdAt ?: [NSDate date] timeIntervalSince1970]);
    d[@"updatedAt"] = @([_updatedAt ?: [NSDate date] timeIntervalSince1970]);
    // File names are relative to the theme directory: an imported manifest can
    // never point at an absolute path outside the theme.
    d[@"wallpaperFile"] = _wallpaperPath.lastPathComponent ?: @"";
    d[@"maskFile"] = _maskPath.lastPathComponent ?: @"";
    d[@"thumbnailFile"] = _thumbnailPath.lastPathComponent ?: @"";
    return d;
}

- (instancetype)initWithManifest:(NSDictionary *)m {
    self = [self init];
    if (!self || ![m isKindOfClass:[NSDictionary class]]) return self;

    // A partial or hand-edited manifest must fall back to the normal defaults,
    // not to zero. Reading a missing numeric key with [nil floatValue] used to
    // turn intensity/refraction/amplitude into 0 and silently kill the effect.
    NSDictionary *defaults = [[OLProject defaultProject] manifestDictionary];
    NSMutableDictionary *merged = [defaults mutableCopy];
    for (NSString *key in m) {
        if (![key isKindOfClass:[NSString class]]) continue;
        id supplied = m[key];
        id fallback = defaults[key];
        if ([fallback isKindOfClass:[NSNumber class]] && ![supplied isKindOfClass:[NSNumber class]]) continue;
        if ([fallback isKindOfClass:[NSString class]] && ![supplied isKindOfClass:[NSString class]]) continue;
        merged[key] = supplied;
    }
    m = merged;

    _formatVersion = [m[@"formatVersion"] integerValue];
    if (_formatVersion <= 0) _formatVersion = 1;
    if ([m[@"identifier"] isKindOfClass:[NSString class]]) _identifier = m[@"identifier"];
    if ([m[@"name"] isKindOfClass:[NSString class]]) _name = m[@"name"];
    _effectId = [m[@"effectId"] integerValue];
    _intensity = [m[@"intensity"] floatValue];
    _refraction = [m[@"refraction"] floatValue];
    _elasticity = [m[@"elasticity"] floatValue];
    _viscosity = [m[@"viscosity"] floatValue];
    _amplitude = [m[@"amplitude"] floatValue];
    _highlight = [m[@"highlight"] floatValue];
    _depth = [m[@"depth"] floatValue];
    _maxDisplacement = [m[@"maxDisplacement"] floatValue];
    _maskFeather = [m[@"maskFeather"] floatValue];
    _chromatic = [m[@"chromatic"] floatValue];
    _cropZoom = [m[@"cropZoom"] floatValue];
    _cropPanX = [m[@"cropPanX"] floatValue];
    _cropPanY = [m[@"cropPanY"] floatValue];
    _motionSensitivity = [m[@"motionSensitivity"] floatValue];
    _profile = [m[@"profile"] integerValue];
    _imageSize = CGSizeMake([m[@"imageWidth"] doubleValue], [m[@"imageHeight"] doubleValue]);
    _createdAt = [NSDate dateWithTimeIntervalSince1970:[m[@"createdAt"] doubleValue]];
    _updatedAt = [NSDate dateWithTimeIntervalSince1970:[m[@"updatedAt"] doubleValue]];

    if (_identifier.length == 0) _identifier = [[NSUUID UUID] UUIDString];
    [self sanitize];
    return self;
}

- (NSString *)displaySubtitle {
    static NSString *names[7] = { @"Liquid Glass", @"Water Drop", @"Water Ripple",
                                  @"Jelly", @"Elastic", @"Soft Waves", @"Motion Parallax" };
    NSInteger idx = (_effectId >= 0 && _effectId < 7) ? _effectId : 0;
    return [NSString stringWithFormat:@"%@ · %ld×%ld",
            names[idx], (long)lround(_imageSize.width), (long)lround(_imageSize.height)];
}

@end
