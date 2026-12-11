# Architecture

```
┌──────────────────────────── SpringBoard ────────────────────────────┐
│  SpringBoard.xm  (constructor only, no hooks)                        │
│        │                                                             │
│        ▼                                                             │
│  OLController ── OLLifecycle (Darwin: lockstate / hasBlankedScreen)   │
│        │        OLSafeMode (crash guard)                             │
│        │        OLWallpaperAdapter (runtime view-hierarchy probe)     │
│        ▼                                                             │
│  OLMetalView  (the engine host)                                      │
│   ├── OLRenderScheduler ── CADisplayLink (variable rate, stoppable)   │
│   ├── OLPhysicsEngine   ── springs + ripple sources (C++)             │
│   ├── OLMotionController── CMMotionManager (adaptive Hz)              │
│   ├── OLAdaptiveFPS / OLThermalController / OLPowerController         │
│   └── OLMetalRenderer   ── pipeline + textures + one uniform blob     │
│            │                                                          │
│            ▼                                                          │
│        OLMetalView.layer (CAMetalLayer, BGRA8_sRGB)                   │
└──────────────────────────────────────────────────────────────────────┘

┌────────────────────── OriginLiquid Editor.app ──────────────────────┐
│  UITabBarController                                                  │
│   ├── Home      → OLPreviewView (same OLMetalView)                   │
│   ├── Themes    → OLProjectStore, import/export, context menus       │
│   ├── Effects   → live preview + parameters                          │
│   └── Settings  → OLConfiguration, diagnostics, shader self-test     │
│  Editor (modal) → preview + 5 panels + OLMaskEditorViewController     │
└──────────────────────────────────────────────────────────────────────┘

Shared between both processes: /var/mobile/Library/OriginLiquid
    configuration.json · Themes/<uuid>/ · State/ · Logs/ · Cache/
```

## Why the engine lives in one view class

`OLMetalView` owns the *whole* runtime: display link, physics, sensors, policy and rendering.
Both processes instantiate the same class, so there is exactly one code path for the effect.
The only differences are injected by the host:

| | SpringBoard | Editor app |
|---|---|---|
| `interactive` | `NO` (system gestures must pass through) | `YES` (touch ripples) |
| lifecycle source | Darwin notifications | `viewWillAppear` / `viewDidDisappear` |
| size | wallpaper container bounds | preview bounds |

## Frame pipeline

```
tick(dt)
 ├─ dt clamp: > 0.5 s  → softReset() (device woke from sleep)
 ├─ physics.update(dt)         springs + ripple ageing, substepped at 1/120 s
 ├─ needsFrame?               physics.needsFrame() || paramsChanged
 │    └─ no → freeze: stop link, stop gyro, keep last frame on screen (0 fps)
 ├─ buildUniforms()           320 bytes, one struct, no per-frame allocation
 ├─ nextDrawable → one render pass, 3 vertices, 2 textures
 └─ updatePolicy()            fps + motion rate + internal resolution
```

There is exactly **one** pipeline state and **one** fragment function; the effect is selected by
`u.misc.y`. Switching effects in the editor therefore costs nothing.

## Rendering model

* **No height-field texture, no ping-pong, no compute pass.** The surface is analytic: a
  spherical cap for the droplet plus N analytic ring sources. The CPU only tracks *sources*
  (centre, start time, amplitude) — the cost is O(active ripples), not O(pixels).
* **Mask culling.** The fragment stage samples the mask first and returns the untouched
  wallpaper when `mask * intensity < 0.0015`. For a hand-painted region this skips almost all of
  the expensive work.
* **sRGB end to end.** Wallpaper texture and drawable are both `_srgb`, so filtering and lighting
  happen in linear space and the hardware does the encode.
* **Sampling safety.** Every sample is clamped half a texel inside the texture, which is what
  prevents the black border stripes that naive `uv + offset` refraction produces.

## Physics

`OLPhysicsEngine` (pure C++, no Apple frameworks) holds:

* a 2-D damped spring for the tilt/parallax displacement,
* a 1-D spring for the droplet bulge,
* up to 8 ripple sources in a round-robin pool.

`dt` is clamped to 1/30 s and split into ≤ 8 substeps of ≤ 1/120 s, so waking the device after
minutes of sleep cannot make the simulation explode. Energy (`|v| + |bulge'|`) drives both idle
detection and the adaptive frame rate.

The whole module is compiled and executed on the host by `Tests/test_core.cpp` — that is why the
spring and ripple behaviour is the only part of this project with real test evidence.

## State machine

```
DISABLED → INITIALIZING → VISIBLE_IDLE ⇄ ACTIVE_RENDERING ⇄ SETTLING
                                   ↘ SUSPENDED (screen off / unlocked / background)
                                   ↘ LOW_POWER / THERMAL_LIMITED
                                   ↘ ERROR (any state, terminal until re-enable)
```

Transitions are validated against an explicit table (`OLStateMachine.cpp`); an illegal
transition is counted and rejected instead of silently putting the engine into a rendering state
with no resources.

## Configuration and data

`OLConfiguration` writes `configuration.json` atomically (temp file + rename), versioned with
`formatVersion`, and quarantines a corrupt file to `.corrupt` instead of refusing to start.
Changes propagate to SpringBoard through the Darwin notification
`com.originliquid.config.changed` — no respring.

Themes are directories (`Themes/<uuid>/manifest.json` + `wallpaper.jpg` + `mask.png` +
`thumbnail.jpg`). The `.originliquid` export is a ZIP with STORED entries; the reader accepts
STORED and DEFLATE (zlib), verifies CRCs, rejects absolute/traversal paths and enforces a 64 MB
total limit.

## Mask coordinate space

Masks are stored in **image UV space**, not screen space. Consequences:

* resizing the preview never shifts the mask (spec §11),
* the shader samples the mask with the same `uvTransform` it uses for the wallpaper,
* changing the crop keeps the mask glued to the photo.

The mask is single-channel (≤ 768 px on the long edge, ~0.6 MB) and uploaded as `r8Unorm` only
when `isDirty` is set.
