//
//  WaterDrop.metal
//  The signature effect: an elastic, refractive droplet sitting on the photo.
//
//  Model: an analytic spherical cap. The droplet is not a texture overlay —
//  the wallpaper underneath is re-sampled through a lens-like UV mapping, so
//  the fabric pattern really bends inside the drop, and the rim compresses it.
//

#include <metal_stdlib>
using namespace metal;

// Deforms the droplet outline: a moving drop leans away from its velocity.
inline float2 ol_dropletSpace(float2 uv, constant OLUniforms &u, float radius) {
    float aspect = max(u.viewport.z, 0.0001f);
    float2 q = (uv - u.dropCV.xy) * float2(aspect, 1.0f);

    // Inertial squash along the velocity direction.
    float2 vel = u.dropCV.zw;
    float speed = length(vel);
    if (speed > 0.0001f) {
        float2 dir = vel / speed;
        float stretch = min(speed * 0.35f, 0.10f);
        float along = dot(q, dir);
        float2 perpV = q - dir * along;
        q = dir * (along * (1.0f + stretch)) + perpV * (1.0f - stretch * 0.55f);
    }
    return q / max(radius, 0.0001f);
}

inline float3 ol_water_drop_apply(float2 uv,
                                  float2 imageUV,
                                  float3 baseColor,
                                  float maskValue,
                                  constant OLUniforms &u,
                                  texture2d<float> wp,
                                  float2 texelSize) {
    const float aspect = max(u.viewport.z, 0.0001f);
    const float intensity = u.p0.x;
    const float refraction = u.p0.y;
    const float highlight = u.p1.y;
    const float depth = u.p1.z;
    const float radius = u.p2.z;
    const float bulgeBase = u.p2.w;

    // A drop cannot exist without a radius; degrade to a soft glass patch.
    if (radius <= 0.0005f) {
        return baseColor;
    }

    float2 q = ol_dropletSpace(uv, u, radius);
    float t = length(q);

    // Outside the drop and its shadow halo: nothing to do.
    if (t > 1.45f) {
        return baseColor;
    }

    // Bulge: base amount plus ripple energy passing through the drop.
    float ripple = ol_rippleHeight(uv, u) * 6.0f;
    float bulge = clamp(bulgeBase + ripple, 0.0f, 0.9f);
    bulge = max(bulge, 0.05f);

    float3 normal;
    float inside = 1.0f;

    if (t <= 1.0f) {
        // Spherical cap: z = sqrt(1 - t^2), x/y tilted outward by the bulge.
        float h = sqrt(max(0.0f, 1.0f - t * t));
        normal = normalize(float3(q * (0.55f + 0.45f * bulge), h * 0.85f + 0.18f));
    } else {
        // Shadow zone: fake a shallow outward slope.
        normal = normalize(float3(q * 0.25f, 0.9f));
        inside = 0.0f;
    }

    // --- Lens mapping -----------------------------------------------------
    // Content inside the drop is magnified, and the rim compresses it, which
    // is the optical signature of a real water drop.
    float2 lensCenter = u.dropCV.xy;
    float magnify = 1.0f - 0.17f * bulge;
    float2 lensed = lensCenter + (uv - lensCenter) * magnify;

    float2 offset = ol_refractionOffset(normal, u,
                                        refraction * 0.075f * (0.22f + 0.78f * t * t));

    // Convert the view-space delta into image space using the UV transform.
    float sx = u.uvTransform.columns[0][0];
    float sy = u.uvTransform.columns[1][1];
    float2 delta = (lensed - uv) + offset;
    float2 dropUV = imageUV + delta * float2(sx, sy);

    float3 refracted = ol_refractedColor(wp, dropUV, float2(0.0f), u, texelSize);

    // Slight absorption toward the rim gives the drop volume.
    float absorb = smoothstep(0.55f, 1.0f, t) * 0.28f * depth;
    refracted *= (1.0f - absorb);

    // --- Shading ----------------------------------------------------------
    float3 lit = ol_lightSurface(refracted, normal, highlight,
                                 0.30f + 0.25f * depth, 0.94f);

    // Focused light in the centre of the drop (caustic brightening).
    lit += float3(1.0f, 0.97f, 0.92f) * (0.055f * bulge * (1.0f - t * t));

    // Thin bright rim, like the specular ring on a real droplet.
    float ring = smoothstep(0.86f, 0.995f, t) * (1.0f - smoothstep(0.995f, 1.02f, t));
    lit += float3(1.0f) * ring * 0.55f * highlight;

    // --- Compositing ------------------------------------------------------
    // Reversed smoothstep edges are undefined in GLSL/MSL, so express the
    // "inside the disc" mask as 1 - smoothstep(low, high, t).
    float coverage = (1.0f - smoothstep(0.965f, 1.0f, t)) * maskValue * intensity;
    float3 color = mix(baseColor, lit, saturate(coverage));

    // Contact shadow under the drop.
    if (inside < 0.5f) {
        float shadow = saturate(1.0f - (t - 1.0f) / 0.40f);
        shadow = shadow * shadow * 0.45f * intensity * (0.4f + 0.6f * maskValue);
        color *= (1.0f - shadow);
    }

    return color;
}
