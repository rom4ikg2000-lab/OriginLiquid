// OLPhysicsParameters.h
// OriginLiquid — physical parameters shared by CPU simulation and GPU shaders.
// Pure C++17, no Objective-C, no Apple frameworks: unit-testable on the host.

#ifndef OL_PHYSICS_PARAMETERS_H
#define OL_PHYSICS_PARAMETERS_H

#include <cstdint>

namespace ol {

// Maximum simultaneous ripple sources evaluated by the shader.
// Must match OL_MAX_RIPPLES in the Metal shader (Shaders/Common.metal).
constexpr int kMaxRipples = 8;

// Integration limits. dt is clamped so that a device waking from sleep
// (where dt can be several seconds) never explodes the simulation.
constexpr float kMaxFrameDt = 1.0f / 30.0f;
constexpr float kMaxSubstep  = 1.0f / 120.0f;
constexpr int   kMaxSubsteps = 8;

struct Params {
    // ---- Global spring (tilt / parallax displacement) ----
    float stiffness        = 55.0f;   // N/m-ish, tuned for iPhone X
    float damping          = 7.5f;    // damping coefficient
    float mass             = 1.0f;
    float maxDisplacement  = 0.055f;  // in normalized UV units

    // ---- Droplet bulge spring (Water Drop) ----
    float dropletStiffness = 120.0f;
    float dropletDamping   = 9.0f;
    float dropletMaxBulge  = 0.35f;   // relative height, 0..1

    // ---- Ripples ----
    float rippleAmplitude  = 0.020f;  // UV displacement at the crest
    float rippleSpeed      = 0.55f;   // UV units per second
    float rippleFrequency  = 26.0f;   // spatial frequency
    float rippleDecay      = 1.6f;    // spatial falloff
    float rippleLifetime   = 1.9f;    // seconds
    float rippleRefraction = 1.0f;    // multiplier on the shader side

    // ---- Material feel ----
    float viscosity        = 0.45f;   // 0 = water, 1 = honey
    float elasticity       = 0.55f;

    // ---- Idle detection ----
    float idleVelocityEps  = 0.0009f;
    float idleBulgeEps     = 0.0006f;
    float idleTime         = 0.35f;   // seconds below threshold before idle
};

enum class EffectId : int32_t {
    LiquidGlass    = 0,
    WaterDrop      = 1,
    WaterRipple    = 2,
    Jelly          = 3,
    Elastic        = 4,
    SoftWaves      = 5,
    MotionParallax = 6,
    Count          = 7,
};

struct Ripple {
    float x = 0.0f;
    float y = 0.0f;
    float startTime = 0.0f;
    float amplitude = 0.0f;
    bool  active = false;
};

struct State {
    // Global displacement + velocity (normalized UV units)
    float dispX = 0.0f;
    float dispY = 0.0f;
    float velX  = 0.0f;
    float velY  = 0.0f;

    // Droplet bulge
    float bulge    = 0.0f;
    float bulgeVel = 0.0f;

    // Smoothed tilt input (gravity vector xy, -1..1)
    float tiltX = 0.0f;
    float tiltY = 0.0f;

    // Last touch (UV space)
    float touchX = 0.5f;
    float touchY = 0.5f;
    float touchActive = 0.0f;

    Ripple ripples[kMaxRipples];

    float time = 0.0f;
    float energy = 0.0f;
    float idleTime = 0.0f;
    bool  idle = true;
};

} // namespace ol

#endif // OL_PHYSICS_PARAMETERS_H
