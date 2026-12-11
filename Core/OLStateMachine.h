// OLStateMachine.h
// Engine lifecycle finite state machine (spec §16).

#ifndef OL_STATE_MACHINE_H
#define OL_STATE_MACHINE_H

namespace ol {

enum class EngineState {
    Disabled = 0,
    Initializing,
    VisibleIdle,
    ActiveRendering,
    Settling,
    Suspended,
    LowPower,
    ThermalLimited,
    Error,
};

enum class StateReason {
    None = 0,
    ConfigDisabled,
    ScreenOff,
    LockScreenHidden,
    AppBackgrounded,
    ThermalCritical,
    MetalFailure,
    SafeMode,
    Incompatible,
    LowPowerMode,
};

const char *stateName(EngineState s);
const char *reasonName(StateReason r);

// Legal transition table, kept explicit so an invalid transition can never
// silently put the engine into a rendering state with no resources.
bool transitionAllowed(EngineState from, EngineState to);

class StateMachine {
public:
    StateMachine() = default;

    bool setState(EngineState to, StateReason reason);

    EngineState state() const { return mState; }
    StateReason reason() const { return mReason; }

    bool shouldRender() const;
    bool shouldRunMotion() const;
    bool shouldRunDisplayLink() const;

    // Counters for diagnostics.
    unsigned transitions() const { return mTransitions; }
    unsigned rejected() const { return mRejected; }

private:
    EngineState mState = EngineState::Disabled;
    StateReason mReason = StateReason::None;
    unsigned mTransitions = 0;
    unsigned mRejected = 0;
};

} // namespace ol

#endif // OL_STATE_MACHINE_H
