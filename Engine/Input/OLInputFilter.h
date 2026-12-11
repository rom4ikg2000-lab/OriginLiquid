// OLInputFilter.h
// Sensor conditioning: low-pass filter, dead zone, hysteresis, sensitivity
// and clamping. Pure C++ so it can be unit-tested on the host.

#ifndef OL_INPUT_FILTER_H
#define OL_INPUT_FILTER_H

namespace ol {

class InputFilter {
public:
    void reset();

    void setSmoothing(float alpha);       // 0.01 .. 1.0 (1 = no smoothing)
    void setDeadZone(float dz);           // in g units, e.g. 0.03
    void setSensitivity(float s);         // 0.2 .. 3.0
    void setHysteresis(float h);          // extra threshold to re-engage
    void setMaxOutput(float m);           // clamp of the normalized output

    // gx/gy in g units (gravity vector xy). Output normalized to -1..1.
    void push(float gx, float gy, float dt);

    float x() const { return mX; }
    float y() const { return mY; }
    bool  engaged() const { return mEngaged; }

private:
    float mAlpha = 0.14f;
    float mDeadZone = 0.035f;
    float mSensitivity = 1.0f;
    float mHysteresis = 0.012f;
    float mMaxOutput = 1.0f;

    float mRawX = 0.0f, mRawY = 0.0f;
    float mFiltX = 0.0f, mFiltY = 0.0f;
    float mX = 0.0f, mY = 0.0f;
    bool  mEngaged = false;
};

} // namespace ol

#endif // OL_INPUT_FILTER_H
