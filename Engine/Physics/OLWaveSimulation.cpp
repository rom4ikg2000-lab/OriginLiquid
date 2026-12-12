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
    // The shader reads exactly `u.misc.x` entries starting at index 0:
    //
    //   int count = min((int)u.misc.x, OL_MAX_RIPPLES);
    //   for (int i = 0; i < OL_MAX_RIPPLES; ++i) { if (i >= count) break; ... }
    //
    // Writing one entry per physical slot and returning only the active count
    // therefore loses every ripple that is not in the first `count` slots —
    // two live ripples in slots 3 and 5 rendered nothing at all. Compact the
    // active ones to the front and zero the tail.
    int n = 0;
    for (int i = 0; i < kMaxRipples; ++i) {
        const Ripple &r = mRipples[i];
        if (!r.active || r.amplitude == 0.0f) continue;
        out[n][0] = r.x;
        out[n][1] = r.y;
        out[n][2] = r.startTime;
        out[n][3] = r.amplitude;
        ++n;
    }
    for (int i = n; i < kMaxRipples; ++i) {
        out[i][0] = 0.0f;
        out[i][1] = 0.0f;
        out[i][2] = 0.0f;
        out[i][3] = 0.0f;
    }
    return n;
}

} // namespace ol
