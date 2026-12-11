// OLPhysicsEngine.h
// CPU-side orchestration of the liquid physics: tilt spring, droplet bulge
// spring, ripple sources, energy/idle detection. Pure C++17.

#ifndef OL_PHYSICS_ENGINE_H
#define OL_PHYSICS_ENGINE_H

#include "OLPhysicsParameters.h"
#include "OLSpringSimulation.h"
#include "OLWaveSimulation.h"

namespace ol {

class PhysicsEngine {
public:
    PhysicsEngine();

    void setParams(const Params &p) { mParams = p; mWaves.setLifetime(p.rippleLifetime); }
    const Params &params() const { return mParams; }

    void reset();

    // Called when the device wakes after a long pause: clears velocity so the
    // first frame after wake cannot produce a jump.
    void softReset();

    // dt is clamped internally to kMaxFrameDt.
    void update(float dt);

    // Smoothed gravity vector (-1..1), already dead-zoned by OLInputFilter.
    void setTilt(float gx, float gy);

    // Normalized UV coordinates, 0..1.
    void touchDown(float x, float y);
    void touchMove(float x, float y);
    void touchUp();

    // Injects an impulse (used by shake detection and by the editor's "poke").
    void impulse(float strength);

    const State &state() const { return mState; }
    bool isIdle() const { return mState.idle; }
    float energy() const { return mState.energy; }

    // True when a render is required this frame.
    bool needsFrame() const;

    // Diagnostics.
    int activeRipples() const { return mWaves.activeCount(); }

    // Writes kMaxRipples vec4 entries (xy center, z start, w amplitude) for
    // the GPU. Returns the number of active sources.
    int writeRipples(float out[][4]) const { return mWaves.writeUniforms(out); }

private:
    Params  mParams;
    State   mState;
    Spring2D mTiltSpring;
    Spring1D mBulgeSpring;
    WaveSimulation mWaves;

    float mLastTouchX = 0.5f, mLastTouchY = 0.5f;
    float mTouchTimer = 0.0f;
};

} // namespace ol

#endif // OL_PHYSICS_ENGINE_H
