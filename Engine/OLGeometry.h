// OLGeometry.h
// Pure math helpers: aspect-fill UV transform, mask bounding box -> droplet
// circle, and safe UV clamping. Host-testable, shared by app and tweak.

#ifndef OL_GEOMETRY_H
#define OL_GEOMETRY_H

namespace ol {

struct Size2 { float w = 0.0f, h = 0.0f; };
struct Rect2 { float x = 0.0f, y = 0.0f, w = 0.0f, h = 0.0f; };

struct UVTransform {
    // uv' = (uv - 0.5) * scale + 0.5 + offset
    float scaleX = 1.0f;
    float scaleY = 1.0f;
    float offsetX = 0.0f;
    float offsetY = 0.0f;
};

// Aspect-fill: image covers the view, cropped on the overflowing axis.
// zoom >= 1 magnifies; panX/panY are in normalized view units (-1..1).
UVTransform makeAspectFillTransform(Size2 imageSize, Size2 viewSize,
                                    float zoom, float panX, float panY);

// Aspect-fit: whole image visible, letterboxed.
UVTransform makeAspectFitTransform(Size2 imageSize, Size2 viewSize);

// Maps a view-space UV (0..1) to image-space UV using the transform.
void applyUV(const UVTransform &t, float u, float v, float *outU, float *outV);

// Inverse mapping: image-space UV -> view-space UV.
void inverseUV(const UVTransform &t, float u, float v, float *outU, float *outV);

// Clamps to the [0,1] range with a small inset so bilinear sampling at the
// border never reads outside the texture (avoids black edge stripes).
float clampUV(float v, float inset);

// Derives the droplet disc from a mask bounding box (UV space).
// radius is expressed as a fraction of the *shorter* view axis.
struct DropletDisc {
    float centerX = 0.5f;
    float centerY = 0.5f;
    float radius = 0.18f;
    bool  valid = false;
};

DropletDisc dropletFromMaskBounds(const Rect2 &maskBounds, float viewAspect);

} // namespace ol

#endif // OL_GEOMETRY_H
