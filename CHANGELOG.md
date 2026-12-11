# Changelog

## 0.1.0 — first development build

### Added

* Rootless Theos tweak (`com.originliquid.tweak`) injecting into SpringBoard only.
* Companion app `OriginLiquidEditor` installed to `/var/jb/Applications`.
* Metal engine: single full-screen pass, sRGB pipeline, runtime-compiled shader library, one
  320-byte uniform blob, no per-frame allocation.
* Seven effects: Liquid Glass, Water Drop, Water Ripple, Jelly, Elastic, Soft Waves,
  Motion Parallax. Water Drop uses an analytic spherical cap with lens magnification, rim
  compression, Fresnel edge, key-light specular and a contact shadow.
* Physics: damped springs for tilt and droplet bulge, up to 8 analytic ripple sources,
  substepped integration, huge-dt protection, energy-based idle detection.
* CoreMotion input with low-pass filtering, dead zone, hysteresis, sensitivity and an adaptive
  sampling rate (12 Hz idle → 60 Hz active).
* Mask engine: single-channel bitmap, soft brush and eraser with gap-free interpolation,
  feathering, invert, clear, bounded undo history, PNG persistence, `r8Unorm` upload.
* Editor: full-screen preview with decorative clock, Wallpaper / Effects / Area / Physics / Clock
  panels, photo import from Photos and Files, crop (zoom/pan), mask painting.
* Theme library: create, edit, duplicate, rename, delete, apply, export and import
  `.originliquid` ZIP containers with CRC verification and path validation.
* Configuration: atomic JSON writes, versioning, corruption quarantine, cross-process reload via
  Darwin notification (no respring).
* Performance policy: adaptive FPS, idle freeze (0 fps at rest), dynamic resolution, thermal and
  Low Power Mode handling, complete shutdown on screen off.
* Safety: crash guard with safe mode after two interrupted initialisations, Metal/shader/config
  validation, duplicate-layer protection, graceful degradation to the stock wallpaper.
* Diagnostics: engine state, FPS, frame time, ripple count, texture memory, thermal state,
  shader compile log, exportable report.
* Host unit tests for the portable core (61 checks).
* Documentation: architecture, build, compatibility, performance, private API register,
  troubleshooting, status ledger.

### Known limitations

* The Metal shaders have never been compiled by an Apple Metal compiler (none available on the
  build host) — first device run must confirm `newLibraryWithSource:` accepts them.
* Lock screen integration is experimental and disabled by default; it depends on runtime
  discovery of a private wallpaper container.
* No home screen effect, no automatic object segmentation, no system clock replacement.
* Battery, memory and frame time targets are engineering goals, not measurements.
