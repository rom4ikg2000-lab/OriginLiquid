// OLGeometry.cpp

#include "OLGeometry.h"
#include <cmath>
#include <algorithm>

namespace ol {

static inline float clampf(float v, float lo, float hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

UVTransform makeAspectFillTransform(Size2 imageSize, Size2 viewSize,
                                    float zoom, float panX, float panY) {
    UVTransform t;
    if (imageSize.w <= 0.0f || imageSize.h <= 0.0f ||
        viewSize.w <= 0.0f || viewSize.h <= 0.0f) {
        return t;
    }
    const float cover = std::max(viewSize.w / imageSize.w, viewSize.h / imageSize.h);
    const float shownW = viewSize.w / (imageSize.w * cover); // <= 1
    const float shownH = viewSize.h / (imageSize.h * cover); // <= 1

    const float z = std::max(zoom, 1.0f);
    t.scaleX = shownW / z;
    t.scaleY = shownH / z;

    const float maxShiftX = (1.0f - t.scaleX) * 0.5f;
    const float maxShiftY = (1.0f - t.scaleY) * 0.5f;
    t.offsetX = -clampf(panX, -1.0f, 1.0f) * maxShiftX;
    t.offsetY = -clampf(panY, -1.0f, 1.0f) * maxShiftY;
    return t;
}

UVTransform makeAspectFitTransform(Size2 imageSize, Size2 viewSize) {
    UVTransform t;
    if (imageSize.w <= 0.0f || imageSize.h <= 0.0f ||
        viewSize.w <= 0.0f || viewSize.h <= 0.0f) {
        return t;
    }
    const float fit = std::min(viewSize.w / imageSize.w, viewSize.h / imageSize.h);
    const float shownW = viewSize.w / (imageSize.w * fit); // >= 1
    const float shownH = viewSize.h / (imageSize.h * fit); // >= 1
    t.scaleX = shownW;
    t.scaleY = shownH;
    return t;
}

void applyUV(const UVTransform &t, float u, float v, float *outU, float *outV) {
    const float su = (u - 0.5f) * t.scaleX + 0.5f + t.offsetX;
    const float sv = (v - 0.5f) * t.scaleY + 0.5f + t.offsetY;
    if (outU) *outU = su;
    if (outV) *outV = sv;
}

void inverseUV(const UVTransform &t, float u, float v, float *outU, float *outV) {
    const float sx = (fabsf(t.scaleX) > 1e-6f) ? t.scaleX : 1.0f;
    const float sy = (fabsf(t.scaleY) > 1e-6f) ? t.scaleY : 1.0f;
    const float iu = (u - 0.5f - t.offsetX) / sx + 0.5f;
    const float iv = (v - 0.5f - t.offsetY) / sy + 0.5f;
    if (outU) *outU = iu;
    if (outV) *outV = iv;
}

float clampUV(float v, float inset) {
    const float lo = inset;
    const float hi = 1.0f - inset;
    if (lo >= hi) return 0.5f;
    return v < lo ? lo : (v > hi ? hi : v);
}

DropletDisc dropletFromMaskBounds(const Rect2 &b, float viewAspect) {
    DropletDisc d;
    if (b.w <= 0.0f || b.h <= 0.0f) return d;

    const float aspect = (viewAspect > 0.0f) ? viewAspect : 1.0f;
    d.centerX = clampf(b.x + b.w * 0.5f, 0.0f, 1.0f);
    d.centerY = clampf(b.y + b.h * 0.5f, 0.0f, 1.0f);

    // Radius as a fraction of the view height, so the disc stays circular.
    const float radiusPx = std::max(b.w * aspect, b.h) * 0.5f;
    d.radius = clampf(radiusPx, 0.06f, 0.62f);
    d.valid = true;
    return d;
}

} // namespace ol
