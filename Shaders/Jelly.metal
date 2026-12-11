//
//  Jelly.metal
//  Soft gelatinous surface: large elastic deformation, low spatial frequency,
//  slow settling, strong volume shading.
//

#include <metal_stdlib>
using namespace metal;

inline float3 ol_jelly_apply(float2 uv,
                             float2 imageUV,
                             float3 baseColor,
                             float maskValue,
                             constant OLUniforms &u,
                             texture2d<float> wp,
                             float2 texelSize) {
    const float intensity  = u.p0.x;
    const float refraction = u.p0.y;
    const float elasticity = u.p0.z;
    const float viscosity  = u.p0.w;
    const float amplitude  = u.p1.x;
    const float highlight  = u.p1.y;
    const float depth      = u.p1.z;

    // Jelly wobbles mostly as a whole body: the tilt displacement is folded
    // into a radial bulge around the effect centre.
    float2 center = u.dropCV.xy;
    float2 q = uv - center;
    float d = length(q);

    float body = ol_swell(uv, u, 4.2f, 0.030f * (0.4f + elasticity));
    float wobble = sin(d * 14.0f - u.tiltDt.w * 3.1f) * exp(-d * 2.0f) * 0.012f * (1.0f - viscosity);
    float height = body + wobble + ol_rippleHeight(uv, u);

    const float eps = 2.0f / max(u.viewport.y, 1.0f);
    float3 normal = ol_normalFromHeight(uv, u, eps, amplitude * 40.0f);
    // Blend in the body gradient (the ripple-only normal is often flat).
    float2 grad = float2(height) * 0.0f;
    grad.x = (ol_swell(uv + float2(eps, 0.0f), u, 4.2f, 0.030f * (0.4f + elasticity)) -
              ol_swell(uv - float2(eps, 0.0f), u, 4.2f, 0.030f * (0.4f + elasticity))) / (2.0f * eps);
    grad.y = (ol_swell(uv + float2(0.0f, eps), u, 4.2f, 0.030f * (0.4f + elasticity)) -
              ol_swell(uv - float2(0.0f, eps), u, 4.2f, 0.030f * (0.4f + elasticity))) / (2.0f * eps);
    normal = normalize(normal + float3(-grad * (0.6f + depth), 0.0f));

    float2 offset = ol_refractionOffset(normal, u, refraction * 0.055f);
    float3 refracted = ol_refractedColor(wp, imageUV, offset, u, texelSize);

    // Thicker centre: light passes through more material and warms slightly.
    float thickness = saturate(1.0f - d * 1.6f) * depth;
    refracted *= (1.0f + thickness * 0.06f);

    float3 lit = ol_lightSurface(refracted, normal, highlight * 0.7f, 0.14f, 0.96f);

    float coverage = maskValue * intensity;
    return mix(baseColor, lit, saturate(coverage));
}
