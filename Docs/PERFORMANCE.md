# Performance

Targets are engineering goals, not measurements. Nothing in this file was measured on a device.

| Metric | Target | How it is achieved | Measured |
|---|---|---|---|
| FPS, Balanced | 30 while animating | `OLAdaptiveFPS` picks 30 and only 60 on the Performance profile | no |
| FPS, idle | **0** | display link stopped, no command buffers issued | no |
| FPS, screen off | **0** | `hasBlankedScreen` → `SUSPENDED`, link + gyro stopped | no |
| Frame time @30 | ≤ 33.3 ms | single pass, one pipeline, mask culling | no |
| Extra memory | ≤ 50 MB | wallpaper ≤ 2436 px long edge (~24 MB), mask ≤ 768 px (~0.6 MB), one 320-byte uniform blob | no |
| Extra battery / day | 1–3 pp | idle freeze + sensors off + reduced internal resolution | no |

## Levers, in order of impact

1. **Idle freeze.** When the physics energy stays under threshold for 0.35 s the engine draws the
   resting frame once and then stops everything. A static lock screen costs literally nothing.
2. **Screen-off shutdown.** Rendering, physics, display link, motion updates and timers all stop.
   This is enforced by the state machine, not by convention.
3. **Motion rate.** 12 Hz while idle, up to 60 Hz only while the liquid is actually moving. A
   gyro at 60 Hz forever is the classic way to destroy standby time.
4. **Mask culling.** Unmasked pixels return before any ripple/refraction work.
5. **Dynamic resolution.** Internal render scale 0.55 (Battery) … 1.0 (Maximum). The drawable is
   smaller than the display; CoreAnimation upscales.
6. **Ripple pool.** Max 8 sources, round-robin. Dragging a finger spawns a source only every
   3.5 % of travel, so a 2-second drag cannot allocate 120 sources.
7. **No per-frame allocation.** The uniform struct is stack-allocated and passed with
   `setFragmentBytes:`; textures are uploaded once and re-uploaded only when the mask is dirty.
8. **Thermal and Low Power.** `NSProcessInfoThermalState` ≥ Serious caps the frame rate; Critical
   stops animation; Low Power Mode caps fps and the motion rate and shortens the idle window.

## Diagnostics (real data, no invented numbers)

The app exposes: engine state, average FPS, average frame time, active ripple count, texture
memory estimate, thermal state, low-power state, and the shader compile log with its duration.

Deliberately **not** shown: battery drain per hour, "GPU utilisation", power in watts. iOS does
not expose those to a sandboxed app, and printing a fabricated number would be worse than
printing nothing.

## How to measure the battery claim

1. Charge to 100 %, disable Background App Refresh, fix brightness at 50 %, airplane mode on.
2. Day A: OriginLiquid disabled (`Enable OriginLiquid` off). Record battery at 08:00 and 20:00.
3. Day B: identical usage pattern, effect enabled and attached, same screen-on time.
4. Compare percentage points, not absolute mAh. Repeat twice; a single pair of days is noise.
5. Separately measure standby: 8 h overnight, screen off, effect attached. Expect ≈ 0 pp/h.
