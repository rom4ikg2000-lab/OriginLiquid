//
//  Refraction.metal
//  Optical refraction: converts a surface normal into a UV displacement and
//  returns the refracted wallpaper colour.
//

#include <metal_stdlib>
using namespace metal;

// Displacement in UV units produced by a surface normal.
// The .y component is divided by the aspect ratio so that a circular feature
// stays circular on a tall display.
inline float2 ol_refractionOffset(float3 normal,
                                  constant OLUniforms &u,
                                  float strength) {
    float aspect = max(u.viewport.z, 0.0001f);
    float2 n = float2(normal.x, normal.y);
    return n * strength * float2(1.0f, 1.0f / aspect);
}

// Refracted colour with optional chromatic split.
inline float3 ol_refractedColor(texture2d<float> wp,
                                float2 imageUV,
                                float2 offset,
                                constant OLUniforms &u,
                                float2 texelSize) {
    return ol_sampleChromatic(wp, imageUV, offset, texelSize, u.p2.y);
}

// Soft edge of the effect region, with a controllable feather.
inline float ol_maskEdge(float mask, float feather) {
    float f = clamp(feather, 0.0f, 1.0f);
    if (f <= 0.001f) return mask;
    return smoothstep(0.0f, max(f, 0.001f), mask);
}
