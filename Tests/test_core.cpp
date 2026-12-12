// test_core.cpp
// Host-side unit tests for the portable OriginLiquid core (no Apple SDK needed).
// Build & run:  make -C Tests
//
// These tests verify the physics/geometry/state-machine layer that both the
// tweak and the companion app link against. They do NOT and cannot verify GPU
// output or on-device behaviour.

#include <cstdio>
#include <cmath>
#include <cstring>

#include "OLPhysicsEngine.h"
#include "OLWaveSimulation.h"
#include "OLInputFilter.h"
#include "OLGeometry.h"
#include "OLStateMachine.h"

static int gFailures = 0;
static int gChecks = 0;

#define CHECK(cond) do { \
    ++gChecks; \
    if (!(cond)) { \
        std::printf("  FAIL  %s:%d  %s\n", __FILE__, __LINE__, #cond); \
        ++gFailures; \
    } \
} while (0)

#define CHECK_NEAR(a, b, eps) do { \
    ++gChecks; \
    const double _a = (double)(a), _b = (double)(b); \
    if (std::fabs(_a - _b) > (eps)) { \
        std::printf("  FAIL  %s:%d  |%f - %f| > %f  (%s)\n", __FILE__, __LINE__, _a, _b, (double)(eps), #a); \
        ++gFailures; \
    } \
} while (0)

static void testSpringConvergence() {
    std::printf("[spring] convergence and clamping\n");
    ol::PhysicsEngine e;
    ol::Params p;
    e.setParams(p);
    e.setTilt(1.0f, 0.0f);

    for (int i = 0; i < 600; ++i) e.update(1.0f / 60.0f);

    CHECK(std::isfinite(e.state().dispX));
    CHECK(e.state().dispX > 0.0f);
    CHECK(std::fabs(e.state().dispX) <= p.maxDisplacement + 1e-4f);
    // Must be effectively at rest.
    CHECK(std::fabs(e.state().velX) < 0.01f);
    CHECK(e.isIdle());
}

static void testSpringDoesNotExplodeOnHugeDt() {
    std::printf("[spring] huge dt after wake does not explode\n");
    ol::PhysicsEngine e;
    e.setTilt(0.8f, -0.6f);
    for (int i = 0; i < 20; ++i) e.update(5.0f); // simulate a 100 s stall

    CHECK(std::isfinite(e.state().dispX));
    CHECK(std::isfinite(e.state().dispY));
    CHECK(std::isfinite(e.state().bulge));
    CHECK(std::fabs(e.state().dispX) <= 0.056f);
    CHECK(std::fabs(e.state().dispY) <= 0.056f);
}

static void testRippleLifecycle() {
    std::printf("[ripple] spawn, expire, idle\n");
    ol::PhysicsEngine e;
    e.touchDown(0.5f, 0.5f);
    CHECK(e.activeRipples() == 1);
    CHECK(!e.isIdle());

    e.touchUp();
    for (int i = 0; i < 200; ++i) e.update(1.0f / 60.0f);
    CHECK(e.activeRipples() == 0);
    CHECK(e.isIdle());
}

static void testRipplePoolSaturation() {
    std::printf("[ripple] pool saturation recycles instead of overflowing\n");
    ol::PhysicsEngine e;
    for (int i = 0; i < 40; ++i) {
        e.touchDown(0.1f + 0.02f * i, 0.5f);
        e.touchUp();
        e.update(1.0f / 60.0f);
    }
    CHECK(e.activeRipples() <= ol::kMaxRipples);
    CHECK(e.activeRipples() > 0);
}

static void testTouchDragSpawnsLimitedRipples() {
    std::printf("[ripple] drag does not flood the pool\n");
    ol::PhysicsEngine e;
    e.touchDown(0.1f, 0.5f);
    for (int i = 0; i < 200; ++i) {
        e.touchMove(0.1f + 0.004f * i, 0.5f); // tiny increments
    }
    CHECK(e.activeRipples() <= ol::kMaxRipples);
}

static void testRippleUniformsArePacked() {
    std::printf("[ripple] uniforms compact active sources to the front\n");
    ol::WaveSimulation w;
    w.setLifetime(0.5f);

    w.spawn(0.1f, 0.1f, 1.0f, 0.0f);   // slot 0, expires first
    w.spawn(0.2f, 0.2f, 0.4f, 0.4f);   // slot 1
    w.spawn(0.3f, 0.3f, 0.6f, 0.4f);   // slot 2
    w.update(0.6f);                    // slot 0 gone, 1 and 2 alive

    CHECK(w.activeCount() == 2);
    float out[ol::kMaxRipples][4];
    int n = w.writeUniforms(out);
    CHECK(n == 2);
    // The shader reads exactly n entries starting at index 0. A hole at the
    // front used to hide both live ripples.
    CHECK_NEAR(out[0][3], 0.4f, 1e-6f);
    CHECK_NEAR(out[1][3], 0.6f, 1e-6f);
    CHECK_NEAR(out[2][3], 0.0f, 1e-6f);
}

static void testSoftResetClearsVelocity() {
    std::printf("[spring] soft reset clears velocity\n");
    ol::PhysicsEngine e;
    e.setTilt(1.0f, 1.0f);
    e.impulse(2.0f);
    e.update(1.0f / 60.0f);
    e.softReset();
    CHECK_NEAR(e.state().velX, 0.0f, 1e-6);
    CHECK_NEAR(e.state().velY, 0.0f, 1e-6);
    CHECK(e.activeRipples() == 0);
}

static void testInputFilterDeadZone() {
    std::printf("[filter] dead zone suppresses sensor noise\n");
    ol::InputFilter f;
    f.setSmoothing(0.5f);
    f.setDeadZone(0.04f);
    f.setHysteresis(0.01f);
    for (int i = 0; i < 300; ++i) f.push(0.001f * ((i % 3) - 1), 0.0f, 1.0f / 60.0f);
    CHECK(std::fabs(f.x()) < 0.005f);
    CHECK(!f.engaged());
}

static void testInputFilterEngagesAndClamps() {
    std::printf("[filter] engages above dead zone and clamps output\n");
    ol::InputFilter f;
    f.setSmoothing(0.6f);
    f.setDeadZone(0.03f);
    f.setSensitivity(1.0f);
    f.setMaxOutput(1.0f);
    for (int i = 0; i < 200; ++i) f.push(0.9f, 0.0f, 1.0f / 60.0f);
    CHECK(f.engaged());
    CHECK(f.x() > 0.3f);
    CHECK(f.x() <= 1.0f + 1e-5f);
}

static void testAspectFillTransform() {
    std::printf("[geometry] aspect fill covers the view without black bars\n");
    ol::Size2 img{1125.0f, 2436.0f};
    ol::Size2 view{1125.0f, 2436.0f};
    ol::UVTransform t = ol::makeAspectFillTransform(img, view, 1.0f, 0.0f, 0.0f);
    CHECK_NEAR(t.scaleX, 1.0f, 1e-5);
    CHECK_NEAR(t.scaleY, 1.0f, 1e-5);

    // Landscape image into portrait view: must crop horizontally, not stretch.
    ol::Size2 wide{2436.0f, 1125.0f};
    t = ol::makeAspectFillTransform(wide, view, 1.0f, 0.0f, 0.0f);
    CHECK(t.scaleY <= 1.0f + 1e-5f);
    CHECK(t.scaleX < t.scaleY);      // horizontal crop
    CHECK(t.scaleX > 0.0f);

    // Corners must map inside the texture.
    float u = 0.0f, v = 0.0f;
    ol::applyUV(t, 0.0f, 0.0f, &u, &v);
    CHECK(u >= -1e-5f && u <= 1.0f + 1e-5f);
    ol::applyUV(t, 1.0f, 1.0f, &u, &v);
    CHECK(u >= -1e-5f && u <= 1.0f + 1e-5f);
}

static void testAspectFillZoomAndPan() {
    std::printf("[geometry] zoom and pan stay inside bounds\n");
    ol::Size2 img{1000.0f, 2000.0f};
    ol::Size2 view{500.0f, 1000.0f};
    ol::UVTransform t = ol::makeAspectFillTransform(img, view, 2.0f, 1.0f, -1.0f);
    CHECK(t.scaleX < 1.0f);
    CHECK(t.scaleY < 1.0f);
    float u = 0.0f, v = 0.0f;
    ol::applyUV(t, 0.0f, 0.0f, &u, &v);
    CHECK(u >= -0.02f && u <= 1.02f);
    CHECK(v >= -0.02f && v <= 1.02f);
}

static void testDropletFromMask() {
    std::printf("[geometry] mask bounds produce a circular droplet\n");
    ol::Rect2 b{0.3f, 0.4f, 0.2f, 0.2f};
    ol::DropletDisc d = ol::dropletFromMaskBounds(b, 0.4618f); // 1125/2436
    CHECK(d.valid);
    CHECK_NEAR(d.centerX, 0.4f, 1e-5);
    CHECK_NEAR(d.centerY, 0.5f, 1e-5);
    CHECK(d.radius > 0.05f && d.radius <= 0.62f);

    ol::Rect2 empty{0.0f, 0.0f, 0.0f, 0.0f};
    CHECK(!ol::dropletFromMaskBounds(empty, 1.0f).valid);
}

static void testStateMachine() {
    std::printf("[state] transitions and render gating\n");
    ol::StateMachine sm;
    CHECK(sm.state() == ol::EngineState::Disabled);
    CHECK(!sm.shouldRender());
    CHECK(!sm.shouldRunDisplayLink());

    CHECK(sm.setState(ol::EngineState::Initializing, ol::StateReason::None));
    CHECK(sm.setState(ol::EngineState::VisibleIdle, ol::StateReason::None));
    CHECK(!sm.shouldRender());
    CHECK(!sm.shouldRunDisplayLink());
    CHECK(sm.shouldRunMotion());

    CHECK(sm.setState(ol::EngineState::ActiveRendering, ol::StateReason::None));
    CHECK(sm.shouldRender());
    CHECK(sm.shouldRunDisplayLink());

    // Illegal shortcut: Active -> Initializing is not allowed.
    CHECK(!sm.setState(ol::EngineState::Initializing, ol::StateReason::None));
    CHECK(sm.state() == ol::EngineState::ActiveRendering);

    CHECK(sm.setState(ol::EngineState::Suspended, ol::StateReason::ScreenOff));
    CHECK(!sm.shouldRender());
    CHECK(!sm.shouldRunMotion());
    CHECK(!sm.shouldRunDisplayLink());

    // Any state can hard-fail.
    CHECK(sm.setState(ol::EngineState::Error, ol::StateReason::MetalFailure));
    CHECK(!sm.shouldRender());
}

static void testStateMachineNoDuplicateCounts() {
    std::printf("[state] repeated identical transitions are idempotent\n");
    ol::StateMachine sm;
    sm.setState(ol::EngineState::Initializing, ol::StateReason::None);
    sm.setState(ol::EngineState::Initializing, ol::StateReason::None);
    sm.setState(ol::EngineState::Initializing, ol::StateReason::None);
    CHECK(sm.transitions() == 1);
}

int main() {
    std::printf("OriginLiquid core tests\n");
    std::printf("=======================\n");

    testSpringConvergence();
    testSpringDoesNotExplodeOnHugeDt();
    testRippleLifecycle();
    testRipplePoolSaturation();
    testRippleUniformsArePacked();
    testTouchDragSpawnsLimitedRipples();
    testSoftResetClearsVelocity();
    testInputFilterDeadZone();
    testInputFilterEngagesAndClamps();
    testAspectFillTransform();
    testAspectFillZoomAndPan();
    testDropletFromMask();
    testStateMachine();
    testStateMachineNoDuplicateCounts();

    std::printf("=======================\n");
    std::printf("%d checks, %d failures\n", gChecks, gFailures);
    return gFailures == 0 ? 0 : 1;
}
