// OLSpringSimulation.cpp

#include "OLSpringSimulation.h"
#include <cmath>
#include <algorithm>

namespace ol {

static inline float clampf(float v, float lo, float hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

void Spring1D::step(float dt, float stiffness, float damping, float mass,
                    float maxAbsValue, float maxAbsVelocity) {
    if (!(dt > 0.0f)) return;
    if (mass <= 0.0f) mass = 1.0f;

    // Substep so that dt never exceeds kMaxSubstep.
    int substeps = (int)std::ceil(dt / kMaxSubstep);
    if (substeps < 1) substeps = 1;
    if (substeps > kMaxSubsteps) substeps = kMaxSubsteps;
    const float h = dt / (float)substeps;

    for (int i = 0; i < substeps; ++i) {
        const float accel = (stiffness * (target - value) - damping * velocity) / mass;
        velocity += accel * h;
        velocity = clampf(velocity, -maxAbsVelocity, maxAbsVelocity);
        value += velocity * h;
        if (value > maxAbsValue) { value = maxAbsValue; if (velocity > 0.0f) velocity = 0.0f; }
        if (value < -maxAbsValue) { value = -maxAbsValue; if (velocity < 0.0f) velocity = 0.0f; }
        if (!std::isfinite(value) || !std::isfinite(velocity)) {
            // Numerical guard: never propagate NaN/Inf into the renderer.
            value = 0.0f;
            velocity = 0.0f;
            return;
        }
    }
}

void Spring2D::step(float dt, float stiffness, float damping, float mass,
                    float maxAbsValue, float maxAbsVelocity) {
    if (!(dt > 0.0f)) return;
    if (mass <= 0.0f) mass = 1.0f;

    int substeps = (int)std::ceil(dt / kMaxSubstep);
    if (substeps < 1) substeps = 1;
    if (substeps > kMaxSubsteps) substeps = kMaxSubsteps;
    const float h = dt / (float)substeps;

    for (int i = 0; i < substeps; ++i) {
        const float ax = (stiffness * (targetX - x) - damping * vx) / mass;
        const float ay = (stiffness * (targetY - y) - damping * vy) / mass;
        vx += ax * h;
        vy += ay * h;
        const float sp = std::sqrt(vx * vx + vy * vy);
        if (sp > maxAbsVelocity && sp > 0.0f) {
            const float s = maxAbsVelocity / sp;
            vx *= s; vy *= s;
        }
        x += vx * h;
        y += vy * h;
        x = clampf(x, -maxAbsValue, maxAbsValue);
        y = clampf(y, -maxAbsValue, maxAbsValue);
        if (!std::isfinite(x) || !std::isfinite(y) ||
            !std::isfinite(vx) || !std::isfinite(vy)) {
            x = y = vx = vy = 0.0f;
            return;
        }
    }
}

float Spring2D::speed() const {
    return std::sqrt(vx * vx + vy * vy);
}

} // namespace ol
