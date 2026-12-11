// OLStateMachine.cpp

#include "OLStateMachine.h"

namespace ol {

const char *stateName(EngineState s) {
    switch (s) {
        case EngineState::Disabled:        return "DISABLED";
        case EngineState::Initializing:    return "INITIALIZING";
        case EngineState::VisibleIdle:     return "VISIBLE_IDLE";
        case EngineState::ActiveRendering: return "ACTIVE_RENDERING";
        case EngineState::Settling:        return "SETTLING";
        case EngineState::Suspended:       return "SUSPENDED";
        case EngineState::LowPower:        return "LOW_POWER";
        case EngineState::ThermalLimited:  return "THERMAL_LIMITED";
        case EngineState::Error:           return "ERROR";
    }
    return "UNKNOWN";
}

const char *reasonName(StateReason r) {
    switch (r) {
        case StateReason::None:            return "none";
        case StateReason::ConfigDisabled:  return "config_disabled";
        case StateReason::ScreenOff:       return "screen_off";
        case StateReason::LockScreenHidden:return "lock_screen_hidden";
        case StateReason::AppBackgrounded: return "app_backgrounded";
        case StateReason::ThermalCritical: return "thermal_critical";
        case StateReason::MetalFailure:    return "metal_failure";
        case StateReason::SafeMode:        return "safe_mode";
        case StateReason::Incompatible:    return "incompatible";
        case StateReason::LowPowerMode:    return "low_power_mode";
    }
    return "unknown";
}

bool transitionAllowed(EngineState from, EngineState to) {
    if (from == to) return true;

    // Anything can fail into Error or be disabled at any time.
    if (to == EngineState::Error || to == EngineState::Disabled) return true;

    switch (from) {
        case EngineState::Disabled:
            return to == EngineState::Initializing;

        case EngineState::Initializing:
            return to == EngineState::VisibleIdle ||
                   to == EngineState::ActiveRendering ||
                   to == EngineState::Suspended;

        case EngineState::VisibleIdle:
            return to == EngineState::ActiveRendering ||
                   to == EngineState::Suspended ||
                   to == EngineState::LowPower ||
                   to == EngineState::ThermalLimited;

        case EngineState::ActiveRendering:
            return to == EngineState::Settling ||
                   to == EngineState::VisibleIdle ||
                   to == EngineState::Suspended ||
                   to == EngineState::LowPower ||
                   to == EngineState::ThermalLimited;

        case EngineState::Settling:
            return to == EngineState::VisibleIdle ||
                   to == EngineState::ActiveRendering ||
                   to == EngineState::Suspended;

        case EngineState::Suspended:
            return to == EngineState::VisibleIdle ||
                   to == EngineState::Initializing ||
                   to == EngineState::LowPower;

        case EngineState::LowPower:
            return to == EngineState::VisibleIdle ||
                   to == EngineState::ActiveRendering ||
                   to == EngineState::Suspended ||
                   to == EngineState::ThermalLimited;

        case EngineState::ThermalLimited:
            return to == EngineState::VisibleIdle ||
                   to == EngineState::ActiveRendering ||
                   to == EngineState::Suspended ||
                   to == EngineState::LowPower;

        case EngineState::Error:
            // Only an explicit re-enable may leave Error.
            return to == EngineState::Initializing;
    }
    return false;
}

bool StateMachine::setState(EngineState to, StateReason reason) {
    if (to == mState) {
        mReason = reason;
        return true;
    }
    if (!transitionAllowed(mState, to)) {
        ++mRejected;
        return false;
    }
    mState = to;
    mReason = reason;
    ++mTransitions;
    return true;
}

bool StateMachine::shouldRender() const {
    return mState == EngineState::ActiveRendering ||
           mState == EngineState::Settling ||
           mState == EngineState::LowPower ||
           mState == EngineState::ThermalLimited;
}

bool StateMachine::shouldRunMotion() const {
    switch (mState) {
        case EngineState::VisibleIdle:
        case EngineState::ActiveRendering:
        case EngineState::Settling:
            return true;
        case EngineState::LowPower:
        case EngineState::ThermalLimited:
            return true; // reduced rate, still allowed
        default:
            return false;
    }
}

bool StateMachine::shouldRunDisplayLink() const {
    // The display link is stopped entirely when nothing can move.
    switch (mState) {
        case EngineState::ActiveRendering:
        case EngineState::Settling:
        case EngineState::LowPower:
        case EngineState::ThermalLimited:
            return true;
        default:
            return false;
    }
}

} // namespace ol
