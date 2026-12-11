// OLWaveSimulation.cpp

#include "OLWaveSimulation.h"

namespace ol {

void WaveSimulation::reset() {
    for (int i = 0; i < kMaxRipples; ++i) {
        mRipples[i] = Ripple{};
    }
    mCursor = 0;
}

bool WaveSimulation::spawn(float x, float y, float amplitude, float now) {
    // Prefer a free slot; otherwise recycle in round-robin order.
    int slot = -1;
    for (int i = 0; i < kMaxRipples; ++i) {
        if (!mRipples[i].active) { slot = i; break; }
    }
    bool recycled = false;
    if (slot < 0) {
        slot = mCursor % kMaxRipples;
        mCursor = (mCursor + 1) % kMaxRipples;
        recycled = true;
    }
    mRipples[slot].x = x;
    mRipples[slot].y = y;
    mRipples[slot].startTime = now;
    mRipples[slot].amplitude = amplitude;
    mRipples[slot].active = true;
    return !recycled;
}

void WaveSimulation::update(float now) {
    for (int i = 0; i < kMaxRipples; ++i) {
        Ripple &r = mRipples[i];
        if (!r.active) continue;
        if (now - r.startTime > mParams_lifetime) {
            r.active = false;
            r.amplitude = 0.0f;
        }
    }
}

int WaveSimulation::activeCount() const {
    int n = 0;
    for (int i = 0; i < kMaxRipples; ++i) {
        if (mRipples[i].active) ++n;
    }
    return n;
}

int WaveSimulation::writeUniforms(float out[][4]) const {
    for (int i = 0; i < kMaxRipples; ++i) {
        const Ripple &r = mRipples[i];
        out[i][0] = r.x;
        out[i][1] = r.y;
        out[i][2] = r.startTime;
        out[i][3] = r.active ? r.amplitude : 0.0f;
    }
    return activeCount();
}

} // namespace ol
