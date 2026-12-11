//
//  SoftWaves.metal
//  Cheapest effect: one low-frequency wave, no ripple loop, minimal ALU.
//  Intended for the Battery Saver profile.
//

#include <metal_stdlib>
using namespace metal;

inline float3 ol_soft_waves_apply(float2 uv,
                                  float2 imageUV,
                                  float3 baseColor,
                                  float maskValue,
                                  constant OLUniforms &u,
                                  texture2d<float> wp,
                                  float2 texelSize) {
    const float intensity  = u.p0.x;
    const float refraction = u.p0.y;
    const float amplitude  = u.p1.x;
    const float highlight  = u.p1.y;

    const float t = u.tiltDt.w;
    const float2 dir = normalize(float2(0.9f, 1.25f));
    const float phase = dot(uv, dir) * 6.5f + t * 1.35f;

    float wave = sin(phase) * amplitude;
    float slope = cos(phase) * amplitude * 6.5f;

    float2 offset = float2(slope * dir.x, slope * dir.y) * refraction * 0.6f;

    float sx = u.uvTransform.columns[0][0];
    float sy = u.uvTransform.columns[1][1];
    float3 refracted = ol_sampleWallpaper(wp, imageUV + offset * float2(sx, sy), texelSize);

    // Tilt the normal along the wave direction. `slope` is a scalar, so the
    // x/y pair has to come from `dir`: float3(scalar, scalar) is not a valid
    // Metal constructor and fails to compile.
    float3 normal = normalize(float3(-slope * 0.6f * dir, 1.0f));
    float3 lit = ol_lightSurface(refracted, normal, highlight * 0.30f, 0.03f, 0.995f);

    // Gentle brightness modulation follows the crest.
    lit *= (1.0f + wave * 0.35f);

    float coverage = maskValue * intensity;
    return mix(baseColor, lit, saturate(coverage));
}
