//
//  Common.metal
//  OriginLiquid — shared uniforms, vertex stage and math helpers.
//
//  All shaders in this project are compiled at runtime on the device
//  (see OLShaderLibrary.mm), because the development environment used for
//  this build (WSL + Theos) has no Apple Metal compiler. The .metal sources
//  are concatenated in Scripts/embed_shaders.py and compiled once during
//  engine initialisation.
//

#include <metal_stdlib>
using namespace metal;

#define OL_MAX_RIPPLES 8
#define OL_PI 3.14159265359f

// ---------------------------------------------------------------------------
// Uniform layout.
//
// IMPORTANT: this must stay byte-identical to OLUniforms in
// Engine/Renderer/OLUniforms.h. Every member is a float4 or float4x4 so the
// struct has no implicit padding on either side of the bridge.
// ---------------------------------------------------------------------------
struct OLUniforms {
    float4x4 uvTransform;   // view UV -> image UV
    float4   viewport;      // xy = drawable size in px, z = aspect (w/h), w = unused
    float4   tiltDt;        // xy = displacement, z = dt, w = time
    float4   touch;         // xy = touch UV, z = active flag, w = brightness
    float4   p0;            // intensity, refraction, elasticity, viscosity
    float4   p1;            // amplitude, highlight, depth, maxDisplacement
    float4   p2;            // maskFeather, chromatic, dropRadius, dropBulge
    float4   dropCV;        // xy = drop center (view UV), zw = drop velocity
    float4   ripples[OL_MAX_RIPPLES]; // xy = center, z = start time, w = amplitude
    float4   misc;          // x = ripple count, y = effect id, z = mask invert, w = unused
};

struct OLVertexOut {
    float4 position [[position]];
    float2 uv;
};

// Full-screen triangle. Cheaper than a quad and avoids the diagonal seam.
vertex OLVertexOut ol_vertex(uint vid [[vertex_id]]) {
    float2 p[3] = { float2(-1.0f, -3.0f), float2(3.0f, 1.0f), float2(-1.0f, 1.0f) };
    OLVertexOut out;
    out.position = float4(p[vid], 0.0f, 1.0f);
    out.uv = p[vid] * float2(0.5f, -0.5f) + 0.5f;
    return out;
}

// ---------------------------------------------------------------------------
// Sampling
// ---------------------------------------------------------------------------
constexpr sampler olLinearClamp(coord::normalized,
                                address::clamp_to_edge,
                                filter::linear);

// Safe sample: keeps the coordinate slightly inside the texture so bilinear
// filtering never averages in the (undefined) border, which would produce
// dark stripes along the edges of the wallpaper.
inline float3 ol_sampleWallpaper(texture2d<float> wp,
                                 float2 uv,
                                 float2 texelSize) {
    float2 inset = texelSize * 0.5f;
    float2 c = clamp(uv, inset, 1.0f - inset);
    return wp.sample(olLinearClamp, c).rgb;
}

// Chromatic variant: three slightly different refraction offsets.
inline float3 ol_sampleChromatic(texture2d<float> wp,
                                 float2 uv,
                                 float2 offset,
                                 float2 texelSize,
                                 float amount) {
    if (amount <= 0.0001f) {
        return ol_sampleWallpaper(wp, uv + offset, texelSize);
    }
    float2 o = offset * (0.35f + amount);
    float3 c;
    c.r = ol_sampleWallpaper(wp, uv + offset + o, texelSize).r;
    c.g = ol_sampleWallpaper(wp, uv + offset, texelSize).g;
    c.b = ol_sampleWallpaper(wp, uv + offset - o, texelSize).b;
    return c;
}

inline float ol_sampleMask(texture2d<float> maskTexture, float2 uv, float invert) {
    float m = maskTexture.sample(olLinearClamp, clamp(uv, 0.0f, 1.0f)).r;
    return invert > 0.5f ? (1.0f - m) : m;
}

// ---------------------------------------------------------------------------
// Surface / optics helpers
// ---------------------------------------------------------------------------
inline float ol_rippleHeight(float2 p, constant OLUniforms &u) {
    float aspect = max(u.viewport.z, 0.0001f);
    float time = u.tiltDt.w;
    int count = min((int)u.misc.x, OL_MAX_RIPPLES);
    float h = 0.0f;

    for (int i = 0; i < OL_MAX_RIPPLES; ++i) {
        if (i >= count) break;
        float4 r = u.ripples[i];
        if (r.w <= 0.00001f) continue;

        float age = time - r.z;
        if (age < 0.0f || age > 2.4f) continue;

        float2 d2 = (p - r.xy) * float2(aspect, 1.0f);
        float d = length(d2);
        float front = age * 0.55f;

        // Expanding ring, soft front edge, exponential amplitude decay.
        float ring = exp(-pow((d - front) * 10.0f, 2.0f));
        float decay = exp(-age * 1.85f) * exp(-d * 0.85f);
        h += r.w * sin((d - front) * 26.0f) * ring * decay;
    }
    return h;
}

// Low frequency swell used by Liquid Glass / Jelly / Soft Waves.
inline float ol_swell(float2 p, constant OLUniforms &u, float freq, float amp) {
    float t = u.tiltDt.w;
    float2 dir = normalize(float2(0.85f, 1.35f));
    float phase = dot(p, dir) * freq + t * 1.55f;
    float tiltMag = min(length(u.tiltDt.xy) * 12.0f, 1.0f);
    float second = sin(dot(p, float2(-1.3f, 0.7f)) * freq * 1.7f - t * 1.1f);
    return (sin(phase) + 0.45f * second) * amp * (0.3f + tiltMag * 1.4f);
}

// Height -> normal. eps is expressed in UV units.
inline float3 ol_normalFromHeight(float2 p, constant OLUniforms &u, float eps,
                                  float strength) {
    float hL = ol_rippleHeight(p - float2(eps, 0.0f), u);
    float hR = ol_rippleHeight(p + float2(eps, 0.0f), u);
    float hD = ol_rippleHeight(p - float2(0.0f, eps), u);
    float hU = ol_rippleHeight(p + float2(0.0f, eps), u);
    float2 grad = float2(hR - hL, hU - hD) / (2.0f * eps);
    return normalize(float3(-grad * strength, 1.0f));
}

inline float ol_fresnel(float3 n, float3 v, float power) {
    float f = 1.0f - saturate(dot(n, v));
    return pow(f, power);
}

inline float ol_specular(float3 n, float3 v, float3 l, float shininess) {
    float3 h = normalize(l + v);
    return pow(saturate(dot(n, h)), shininess);
}

// Stable pseudo-random dither to hide 8-bit banding in smooth gradients.
inline float ol_dither(float2 p) {
    float n = fract(sin(dot(p, float2(12.9898f, 78.233f))) * 43758.5453f);
    return (n - 0.5f) / 255.0f;
}

// Final tone handling: preserves the original hues, only adds light.
inline float3 ol_finish(float3 color, float2 pixel, float brightness) {
    color += ol_dither(pixel);
    color *= brightness;
    return saturate(color);
}
