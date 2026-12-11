# Changelog

## 0.2.0 — settings where they belong, and an app that opens

Everything here came out of the first device run of 0.1.0. Three of the five items are bug fixes
for defects that were reported from the phone, not from tests.

### Fixed

* **The companion app no longer crashes on launch.** The device log showed
  `NSLayoutConstraintIsPotentiallyDanglyInContainer`: a constraint between the preview card and
  the root view was activated while the card was still detached. The card is now added to its
  stack view before any constraint touches it.
* **The app icon is real.** 0.1.0 shipped without `CFBundleIcons`, so iOS drew the generic white
  placeholder. Three PNGs (`60x60@2x`, `60x60@3x`, 1024) are now generated at build time by
  `Scripts/make_icon.py` — a dependency-free PNG writer, so the build works on a machine with no
  Pillow and no ImageMagick.
* **`uicache` runs in `postinst`**, so the app is registered with LaunchServices immediately
  instead of after the next respring.

### Added

* **A real PreferenceBundle: `Settings → OriginLiquid`.** 26 specifiers in 6 groups — master
  switch, lock-screen toggle, motion and touch toggles, performance profile picker, adaptive FPS /
  idle freeze / Low Power Mode switches, four sliders (tilt sensitivity, effect intensity,
  refraction, physics damping), a logging switch, and six action buttons (open editor, reload
  configuration, compatibility check, export diagnostics, restore stock wallpaper, reset
  settings). Installed to `/var/jb/Library/PreferenceBundles`, `preferenceloader` declared as a
  dependency.
* **One settings store, three processes.** Configuration moved from a JSON file to CFPreferences
  domain `com.originliquid.tweak`, which is the only store that the Settings pane, SpringBoard and
  the companion app can all read and write. The old JSON path is deleted by `postinst` on upgrade.
  Every preference cell posts `com.originliquid.config.changed`, and SpringBoard re-reads the
  configuration on each lock-state change, so toggling a switch takes effect on the next lock
  without a respring.
* `originliquid://` URL scheme, so the Settings pane can open the editor directly.
* `Scripts/verify_package.py` — a standard-library-only static verifier for the `.deb`. It parses
  the `ar` archive, checks every maintainer script is executable, confirms all payload is under
  `var/jb/`, verifies `LC_CODE_SIGNATURE` on all three Mach-O binaries, parses `Root.plist` and
  cross-checks every specifier key against `OLConfiguration`. It exists because "it built" has
  twice not meant "it works".

### Changed

* The companion app is now explicitly an **editor** — photo import, mask painting, crop, theme
  library. All toggles live in the Settings pane. The app's own Settings tab is a labelled mirror
  that says so at the top.
* `Version: 0.2.0`; `Depends: firmware (>= 16.0), preferenceloader`; `Recommends: mobilesubstrate`.

### Known limitations

* Unchanged from 0.1.0: the Metal shaders have still never been through an Apple Metal compiler.
  The first device run must confirm `newLibraryWithSource:` accepts them.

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
