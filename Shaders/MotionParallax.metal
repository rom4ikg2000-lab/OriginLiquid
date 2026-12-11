//
//  MotionParallax.metal
//  Pure spatial depth: the photo shifts against the device tilt. No surface
//  deformation, so it is nearly free and safe on the lock screen.
//

#include <metal_stdlib>
using namespace metal;

inline float3 ol_motion_parallax_apply(float2 uv,
                                       float2 imageUV,
                                       float3 baseColor,
                                       float maskValue,
                                       constant OLUniforms &u,
                                       texture2d<float> wp,
                                       float2 texelSize) {
    const float intensity = u.p0.x;
    const float depth     = u.p1.z;

    float2 tilt = u.tiltDt.xy;
    float2 offset = tilt * (0.05f + depth * 0.09f);

    // Zoom in a touch while shifting, so the shifted edges never expose the
    // texture border.
    float2 centered = uv - 0.5f;
    float zoom = 1.0f + 0.012f + length(offset) * 0.35f;
    float2 parallaxUV = 0.5f + centered * zoom - offset;

    float sx = u.uvTransform.columns[0][0];
    float sy = u.uvTransform.columns[1][1];
    float2 delta = parallaxUV - uv;
    float3 shifted = ol_sampleWallpaper(wp, imageUV + delta * float2(sx, sy), texelSize);

    float coverage = maskValue * intensity;
    return mix(baseColor, shifted, saturate(coverage));
}
