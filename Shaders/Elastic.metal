//
//  Elastic.metal
//  The photo itself stretches: displacement is driven directly by device
//  tilt with a radial falloff around the effect centre.
//

#include <metal_stdlib>
using namespace metal;

inline float3 ol_elastic_apply(float2 uv,
                               float2 imageUV,
                               float3 baseColor,
                               float maskValue,
                               constant OLUniforms &u,
                               texture2d<float> wp,
                               float2 texelSize) {
    const float intensity  = u.p0.x;
    const float refraction = u.p0.y;
    const float elasticity = u.p0.z;
    const float highlight  = u.p1.y;

    float2 center = u.dropCV.xy;
    float2 q = uv - center;
    float d = length(q);

    // Radial falloff so the stretch is strongest at the centre of the region.
    float falloff = exp(-d * 3.2f);

    // Tilt drives the stretch; velocity of the spring adds inertia.
    float2 tilt = u.tiltDt.xy;
    float2 pull = tilt * (0.55f + elasticity) * falloff;

    // Slight compression perpendicular to the pull direction (volume keeping).
    float2 dir = length(pull) > 1e-5f ? normalize(pull) : float2(0.0f, 1.0f);
    float2 qPerp = q - dir * dot(q, dir);
    float2 stretched = dir * dot(q, dir) * (1.0f + length(pull) * 4.0f) + qPerp * (1.0f - length(pull) * 1.2f);

    float2 newUV = center + stretched;
    float2 delta = newUV - uv + pull * refraction * 0.5f;

    float sx = u.uvTransform.columns[0][0];
    float sy = u.uvTransform.columns[1][1];
    float3 refracted = ol_sampleWallpaper(wp, imageUV + delta * float2(sx, sy), texelSize);

    // Height from the stretch amount, used for a soft directional sheen.
    float3 normal = normalize(float3(pull * 2.2f, 1.0f));
    float3 lit = ol_lightSurface(refracted, normal, highlight * 0.45f, 0.05f, 0.99f);

    float coverage = maskValue * intensity;
    return mix(baseColor, lit, saturate(coverage));
}
