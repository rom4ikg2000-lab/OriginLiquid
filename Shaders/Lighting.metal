//
//  Lighting.metal
//  Shared lighting model: directional specular, Fresnel rim, contact shadow.
//  Deliberately simple and cheap — this runs on an A11 at 30 fps over a
//  full-screen wallpaper.
//

#include <metal_stdlib>
using namespace metal;

// Key light: upper-left, slightly in front. Matches the highlight placement
// of the reference photograph (water drop lit from the top-left).
inline float3 ol_keyLight() {
    return normalize(float3(-0.48f, 0.66f, 0.58f));
}

inline float3 ol_rimLight() {
    return normalize(float3(0.55f, -0.42f, 0.72f));
}

// Returns the lit colour contribution added on top of the refracted colour.
inline float3 ol_lightSurface(float3 refracted,
                              float3 normal,
                              float highlight,
                              float rimAmount,
                              float ambient) {
    const float3 V = float3(0.0f, 0.0f, 1.0f);

    float spec = ol_specular(normal, V, ol_keyLight(), 84.0f);
    float spec2 = ol_specular(normal, V, ol_rimLight(), 26.0f);
    float rim = ol_fresnel(normal, V, 3.2f);

    float3 lit = refracted * (ambient + 0.12f * saturate(normal.z));
    lit += float3(1.0f, 0.985f, 0.96f) * (spec * highlight);
    lit += float3(0.86f, 0.93f, 1.0f) * (spec2 * highlight * 0.28f);
    lit += float3(1.0f) * (rim * rimAmount);
    return lit;
}

// Darkens the wallpaper just outside the effect region to fake a contact
// shadow, which is what makes the drop look like it rests *on* the surface.
inline float3 ol_contactShadow(float3 baseColor, float t, float strength) {
    // t is the normalized distance from the feature centre (1.0 = edge).
    float s = saturate(1.0f - (t - 1.0f) / 0.42f);
    s = s * s;
    return baseColor * (1.0f - s * strength);
}
