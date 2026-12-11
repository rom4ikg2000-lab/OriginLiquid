// OLSpringSimulation.h
// Damped harmonic oscillator integrator (semi-implicit Euler, substepped).

#ifndef OL_SPRING_SIMULATION_H
#define OL_SPRING_SIMULATION_H

#include "OLPhysicsParameters.h"

namespace ol {

// One scalar damped spring:  a = k*(target - x) - c*v
// Integrated with semi-implicit Euler over fixed substeps, so a large dt
// is split instead of being applied in one unstable step.
struct Spring1D {
    float value = 0.0f;
    float velocity = 0.0f;
    float target = 0.0f;

    void reset(float v = 0.0f) { value = v; velocity = 0.0f; target = v; }

    void step(float dt, float stiffness, float damping, float mass,
              float maxAbsValue, float maxAbsVelocity);
};

// Two independent springs used for the tilt/parallax displacement vector.
struct Spring2D {
    float x = 0.0f, y = 0.0f;
    float vx = 0.0f, vy = 0.0f;
    float targetX = 0.0f, targetY = 0.0f;

    void reset() { x = y = vx = vy = 0.0f; targetX = targetY = 0.0f; }

    void step(float dt, float stiffness, float damping, float mass,
              float maxAbsValue, float maxAbsVelocity);

    float speed() const;
};

} // namespace ol

#endif // OL_SPRING_SIMULATION_H
