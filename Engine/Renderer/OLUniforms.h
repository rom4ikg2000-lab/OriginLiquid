// OLUniforms.h
// CPU mirror of `struct OLUniforms` in Shaders/Common.metal.
//
// Every member is a simd_float4 / simd_float4x4 so the layout has no implicit
// padding and matches the Metal struct byte for byte. The static_asserts below
// fail the build if that contract is ever broken.

#ifndef OL_UNIFORMS_H
#define OL_UNIFORMS_H

#import <simd/simd.h>

#ifdef __cplusplus
#include <cstddef>
#endif

#define OL_MAX_RIPPLES 8

typedef struct {
    simd_float4x4 uvTransform;   // 64 bytes
    simd_float4 viewport;        // xy size px, z aspect, w unused
    simd_float4 tiltDt;          // xy displacement, z dt, w time
    simd_float4 touch;           // xy touch uv, z active, w brightness
    simd_float4 p0;              // intensity, refraction, elasticity, viscosity
    simd_float4 p1;              // amplitude, highlight, depth, maxDisplacement
    simd_float4 p2;              // maskFeather, chromatic, dropRadius, dropBulge
    simd_float4 dropCV;          // xy center, zw velocity
    simd_float4 ripples[OL_MAX_RIPPLES];
    simd_float4 misc;            // x rippleCount, y effectId, z maskInvert, w unused
} OLUniforms;

#ifdef __cplusplus
static_assert(offsetof(OLUniforms, uvTransform) == 0, "layout");
static_assert(offsetof(OLUniforms, viewport) == 64, "layout");
static_assert(offsetof(OLUniforms, tiltDt) == 80, "layout");
static_assert(offsetof(OLUniforms, touch) == 96, "layout");
static_assert(offsetof(OLUniforms, p0) == 112, "layout");
static_assert(offsetof(OLUniforms, p1) == 128, "layout");
static_assert(offsetof(OLUniforms, p2) == 144, "layout");
static_assert(offsetof(OLUniforms, dropCV) == 160, "layout");
static_assert(offsetof(OLUniforms, ripples) == 176, "layout");
static_assert(offsetof(OLUniforms, misc) == 304, "layout");
static_assert(sizeof(OLUniforms) == 320, "OLUniforms must match the Metal struct");
#endif

#endif // OL_UNIFORMS_H
