// OLPhysicsEngine.cpp

#include "OLPhysicsEngine.h"
#include <cmath>
#include <algorithm>

namespace ol {

static inline float clampf(float v, float lo, float hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

PhysicsEngine::PhysicsEngine() {
    reset();
}

void PhysicsEngine::reset() {
    mState = State{};
    mTiltSpring.reset();
    mBulgeSpring.reset();
    mWaves.reset();
    mLastTouchX = mLastTouchY = 0.5f;
    mTouchTimer = 0.0f;
    mState.idle = true;
}

void PhysicsEngine::softReset() {
    // Keep the visible resting displacement, drop the velocity.
    mTiltSpring.vx = mTiltSpring.vy = 0.0f;
    mBulgeSpring.velocity = 0.0f;
    mWaves.reset();
    mState.velX = mState.velY = 0.0f;
    mState.bulgeVel = 0.0f;
    mState.idle = true;
    mState.idleTime = 0.0f;
}

void PhysicsEngine::setTilt(float gx, float gy) {
    // Input arrives already filtered; still clamp defensively.
    mState.tiltX = clampf(gx, -1.0f, 1.0f);
    mState.tiltY = clampf(gy, -1.0f, 1.0f);
    mTiltSpring.targetX = mState.tiltX * mParams.maxDisplacement;
    mTiltSpring.targetY = mState.tiltY * mParams.maxDisplacement;
}

void PhysicsEngine::touchDown(float x, float y) {
    mState.touchX = clampf(x, 0.0f, 1.0f);
    mState.touchY = clampf(y, 0.0f, 1.0f);
    mState.touchActive = 1.0f;
    mLastTouchX = mState.touchX;
    mLastTouchY = mState.touchY;
    mTouchTimer = 0.0f;
    mBulgeSpring.target = mParams.dropletMaxBulge * 0.55f;
    mWaves.spawn(mState.touchX, mState.touchY, mParams.rippleAmplitude, mState.time);
    mState.idle = false;
    mState.idleTime = 0.0f;
}

void PhysicsEngine::touchMove(float x, float y) {
    const float nx = clampf(x, 0.0f, 1.0f);
    const float ny = clampf(y, 0.0f, 1.0f);
    mState.touchActive = 1.0f;

    // Spawn ripples only when the finger travelled far enough, so dragging
    // does not flood the ripple pool with 120 events per second.
    const float dx = nx - mLastTouchX;
    const float dy = ny - mLastTouchY;
    const float dist = std::sqrt(dx * dx + dy * dy);
    if (dist > 0.035f) {
        mWaves.spawn(nx, ny, mParams.rippleAmplitude * 0.8f, mState.time);
        mLastTouchX = nx;
        mLastTouchY = ny;
        mState.idle = false;
        mState.idleTime = 0.0f;
    }
    mState.touchX = nx;
    mState.touchY = ny;
    mTouchTimer = 0.0f;
}

void PhysicsEngine::touchUp() {
    mState.touchActive = 0.0f;
    mBulgeSpring.target = 0.0f;
}

void PhysicsEngine::impulse(float strength) {
    const float s = clampf(strength, -3.0f, 3.0f);
    mTiltSpring.vx += s * 0.35f;
    mTiltSpring.vy -= s * 0.25f;
    mBulgeSpring.velocity += s * 0.9f;
    mState.idle = false;
    mState.idleTime = 0.0f;
}

void PhysicsEngine::update(float dt) {
    if (!(dt > 0.0f)) return;
    const float clamped = std::min(dt, kMaxFrameDt);
    mState.time += clamped;

    // Elasticity/viscosity modify the spring constants at runtime.
    const float stiff = mParams.stiffness * (0.45f + mParams.elasticity * 1.15f);
    const float damp  = mParams.damping * (0.35f + mParams.viscosity * 1.9f);

    mTiltSpring.step(clamped, stiff, damp, mParams.mass,
                     mParams.maxDisplacement, 12.0f);

    mBulgeSpring.step(clamped,
                      mParams.dropletStiffness,
                      mParams.dropletDamping * (0.4f + mParams.viscosity * 1.6f),
                      mParams.mass,
                      mParams.dropletMaxBulge,
                      6.0f);

    mWaves.update(mState.time);

    mState.dispX = mTiltSpring.x;
    mState.dispY = mTiltSpring.y;
    mState.velX  = mTiltSpring.vx;
    mState.velY  = mTiltSpring.vy;
    mState.bulge = mBulgeSpring.value;
    mState.bulgeVel = mBulgeSpring.velocity;

    mTouchTimer += clamped;
    if (mTouchTimer > 0.35f) mState.touchActive = 0.0f;

    // Energy metric drives idle detection and the adaptive FPS controller.
    const float v = mTiltSpring.speed();
    const float b = std::fabs(mBulgeSpring.velocity);
    mState.energy = v + b;

    const bool calm = (v < mParams.idleVelocityEps) &&
                      (b < mParams.idleBulgeEps) &&
                      (mWaves.activeCount() == 0) &&
                      (std::fabs(mState.dispX - mTiltSpring.targetX) < 0.0006f) &&
                      (std::fabs(mState.dispY - mTiltSpring.targetY) < 0.0006f);

    if (calm) {
        mState.idleTime += clamped;
        if (mState.idleTime >= mParams.idleTime) {
            mState.idle = true;
            // Snap to the resting position to avoid a permanently "almost still"
            // state that would keep the renderer awake.
            mTiltSpring.x = mTiltSpring.targetX;
            mTiltSpring.y = mTiltSpring.targetY;
            mTiltSpring.vx = mTiltSpring.vy = 0.0f;
            mState.dispX = mTiltSpring.x;
            mState.dispY = mTiltSpring.y;
            mState.energy = 0.0f;
        }
    } else {
        mState.idleTime = 0.0f;
        mState.idle = false;
    }
}

bool PhysicsEngine::needsFrame() const {
    if (!mState.idle) return true;
    // A residual tilt target difference also requires one more frame so the
    // final resting displacement is actually rendered.
    const float dx = std::fabs(mState.dispX - mTiltSpring.targetX);
    const float dy = std::fabs(mState.dispY - mTiltSpring.targetY);
    return (dx > 0.0004f) || (dy > 0.0004f);
}

} // namespace ol
