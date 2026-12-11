//
//  WaterRipple.metal
//  Expanding rings from touches, with refraction and a specular crest.
//

#include <metal_stdlib>
using namespace metal;

inline float3 ol_water_ripple_apply(float2 uv,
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

    float height = ol_rippleHeight(uv, u);
    if (fabs(height) < 0.00002f) {
        // No active ripple in this pixel: keep the original image.
        return baseColor;
    }

    const float eps = 1.5f / max(u.viewport.y, 1.0f);
    float3 normal = ol_normalFromHeight(uv, u, eps, amplitude * 55.0f);

    float2 offset = ol_refractionOffset(normal, u, refraction * 0.045f);
    float3 refracted = ol_refractedColor(wp, imageUV, offset, u, texelSize);

    // The crest of a wave acts as a tiny lens and catches the key light.
    float3 lit = ol_lightSurface(refracted, normal, highlight * 0.75f, 0.06f, 0.99f);

    // Water surface slightly brightens where the field is high.
    lit += float3(1.0f) * saturate(height * 3.0f) * 0.05f;

    float coverage = maskValue * intensity;
    return mix(baseColor, lit, saturate(coverage));
}
