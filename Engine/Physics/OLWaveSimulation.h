// OLWaveSimulation.h
// Analytic ripple field. The CPU only tracks the *sources*; the height field
// itself is evaluated per-pixel on the GPU (see Shaders/WaterRipple.metal).
// This keeps the CPU cost at O(active ripples) instead of O(pixels).

#ifndef OL_WAVE_SIMULATION_H
#define OL_WAVE_SIMULATION_H

#include "OLPhysicsParameters.h"

namespace ol {

class WaveSimulation {
public:
    void reset();

    // Returns false when all ripple slots are busy and the oldest was recycled.
    bool spawn(float x, float y, float amplitude, float now);

    // Ages the ripple set, retiring expired sources.
    void update(float now);

    int  activeCount() const;

    // Fills up to kMaxRipples vec4 entries: xy = center (UV), z = start time, w = amplitude.
    // Inactive slots get amplitude 0 so the shader skips them for free.
    int  writeUniforms(float out[][4]) const;

    bool hasEnergy() const { return activeCount() > 0; }

private:
    Ripple mRipples[kMaxRipples];
    int mCursor = 0;
    float mParams_lifetime = 1.9f;
public:
    void setLifetime(float seconds) { mParams_lifetime = seconds; }
};

} // namespace ol

#endif // OL_WAVE_SIMULATION_H
