//
//  LiquidGlass.metal
//  Volumetric transparent slab: broad low-frequency surface, strong Fresnel
//  edge, soft specular band. No blur, no desaturation — the original photo
//  colours are preserved.
//

#include <metal_stdlib>
using namespace metal;

inline float3 ol_liquid_glass_apply(float2 uv,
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
    const float depth      = u.p1.z;

    // Broad swell + ripple field, both analytic.
    float swell = ol_swell(uv, u, 7.0f, 0.020f * elasticity);
    float ripple = ol_rippleHeight(uv, u);
    float height = swell + ripple;

    // Gradient of the combined field for the normal.
    const float eps = 2.0f / max(u.viewport.y, 1.0f);
    float hL = ol_swell(uv - float2(eps, 0.0f), u, 7.0f, 0.020f * elasticity)
             + ol_rippleHeight(uv - float2(eps, 0.0f), u);
    float hR = ol_swell(uv + float2(eps, 0.0f), u, 7.0f, 0.020f * elasticity)
             + ol_rippleHeight(uv + float2(eps, 0.0f), u);
    float hD = ol_swell(uv - float2(0.0f, eps), u, 7.0f, 0.020f * elasticity)
             + ol_rippleHeight(uv - float2(0.0f, eps), u);
    float hU = ol_swell(uv + float2(0.0f, eps), u, 7.0f, 0.020f * elasticity)
             + ol_rippleHeight(uv + float2(0.0f, eps), u);

    float2 grad = float2(hR - hL, hU - hD) / (2.0f * eps);
    float3 normal = normalize(float3(-grad * (0.9f + depth), 1.0f));

    // Thickness band derived from the mask itself: the edges of a glass slab
    // catch light differently from its centre.
    float band = smoothstep(0.10f, 0.45f, maskValue) * (1.0f - smoothstep(0.55f, 0.95f, maskValue));

    float2 offset = ol_refractionOffset(normal, u, refraction * 0.032f);
    float3 refracted = ol_refractedColor(wp, imageUV, offset, u, texelSize);

    // Very light refraction of the height itself for extra body.
    refracted *= (1.0f + height * 1.2f);

    float3 lit = ol_lightSurface(refracted, normal, highlight * 0.85f,
                                 0.10f + band * 0.35f, 0.97f);

    // Fresnel sheen concentrated on the band.
    lit += float3(0.92f, 0.96f, 1.0f) * (band * 0.06f * highlight);

    float coverage = maskValue * intensity;
    return mix(baseColor, lit, saturate(coverage));
}
