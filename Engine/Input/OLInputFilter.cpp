// OLInputFilter.cpp

#include "OLInputFilter.h"
#include <cmath>
#include <algorithm>

namespace ol {

static inline float clampf(float v, float lo, float hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

void InputFilter::reset() {
    mRawX = mRawY = 0.0f;
    mFiltX = mFiltY = 0.0f;
    mX = mY = 0.0f;
    mEngaged = false;
}

void InputFilter::setSmoothing(float alpha) { mAlpha = clampf(alpha, 0.01f, 1.0f); }
void InputFilter::setDeadZone(float dz)     { mDeadZone = clampf(dz, 0.0f, 0.5f); }
void InputFilter::setSensitivity(float s)   { mSensitivity = clampf(s, 0.1f, 3.0f); }
void InputFilter::setHysteresis(float h)    { mHysteresis = clampf(h, 0.0f, 0.2f); }
void InputFilter::setMaxOutput(float m)     { mMaxOutput = clampf(m, 0.05f, 2.0f); }

void InputFilter::push(float gx, float gy, float dt) {
    (void)dt; // alpha is frame-rate independent enough at our sampling rates

    mRawX = gx;
    mRawY = gy;

    // Exponential low-pass filter: kills gyro/accelerometer micro-noise that
    // would otherwise make the liquid tremble forever.
    mFiltX += (gx - mFiltX) * mAlpha;
    mFiltY += (gy - mFiltY) * mAlpha;

    const float mag = std::sqrt(mFiltX * mFiltX + mFiltY * mFiltY);

    // Hysteresis: engage above deadZone, disengage only below deadZone - hysteresis.
    if (!mEngaged) {
        if (mag > mDeadZone + mHysteresis) mEngaged = true;
    } else {
        if (mag < mDeadZone - mHysteresis) mEngaged = false;
    }

    if (!mEngaged) {
        // Decay to zero instead of snapping, so the liquid settles smoothly.
        mX += (0.0f - mX) * 0.25f;
        mY += (0.0f - mY) * 0.25f;
        if (std::fabs(mX) < 1e-4f) mX = 0.0f;
        if (std::fabs(mY) < 1e-4f) mY = 0.0f;
        return;
    }

    // Remove the dead zone from the magnitude, then normalize.
    float nx = 0.0f, ny = 0.0f;
    if (mag > 1e-5f) {
        const float shrunk = std::max(0.0f, mag - mDeadZone);
        nx = (mFiltX / mag) * shrunk;
        ny = (mFiltY / mag) * shrunk;
    }

    // g units -> normalized. ~0.55 g of tilt maps to full deflection.
    nx = clampf(nx / 0.55f * mSensitivity, -mMaxOutput, mMaxOutput);
    ny = clampf(ny / 0.55f * mSensitivity, -mMaxOutput, mMaxOutput);

    mX = nx;
    mY = ny;
}

} // namespace ol
