# Status ledger

Every claim in this file is backed by something that was actually executed, or is explicitly
marked as unverified. Statuses:

`IMPLEMENTED` · `BUILD_VERIFIED` · `DEVICE_VERIFIED` · `EXPERIMENTAL` ·
`DEVICE_TEST_REQUIRED` · `BLOCKED` · `NOT_IMPLEMENTED`

**Nothing in the render path is `DEVICE_VERIFIED`.** The device has run v0.1.0 and reported two
crashes/defects, both diagnosed and fixed in v0.2.0 — but v0.2.0 itself has not been run yet.
"Builds" is not "works".

---

## Environment actually used

| Item | Value |
|---|---|
| Host | Windows 11 + WSL2 Ubuntu |
| Build path | `/home/roman/ol-build` (mirror of the workspace — Theos rejects spaces in paths) |
| Theos | `/home/roman/theos`, SDK `iPhoneOS16.5.sdk`, bundled clang 11.1.0 + `bin/ldid` |
| Metal compiler | **absent** (no macOS/Xcode) → build path B, runtime shader compilation |
| Host C++ tests | g++ 13, `make -C Tests run` |
| Target device | iPhone X (`iPhone10,6`), A11, **iOS 16.7.16 (20H392)**, palera1n rootless |
| Device injection | ellekit 1.2, preferenceloader 2.2.8, Sileo 2.5.1 |

---

## Device evidence collected (v0.1.0)

Real output from the iPhone, not assumptions:

| Observation | Consequence |
|---|---|
| App launched, then died with `SIGABRT` / `NSLayoutConstraintIsPotentiallyDanglyInContainer` | **Root cause found:** a constraint between `previewCard` and `self.view` was activated before `previewCard` joined the hierarchy. Fixed in `OLHomeViewController.m` by adding the arranged subview first. |
| Home screen icon was the generic white placeholder (four diagonal circles) | `Info.plist` had no `CFBundleIcons`. Fixed: three generated PNGs + `CFBundleIcons`. |
| Settings had no OriginLiquid row | v0.1.0 shipped no PreferenceBundle at all. Fixed in v0.2.0. |
| Tweak dylib loaded into SpringBoard with the expected entitlements | Injection filter and packaging are correct. |
| App launched and saved a theme (`Themes/` created 22:56) | The Auto Layout crash is gone. |
| `[ERROR] no Metal device` in the shared log, process unknown | v0.2.0 could not attribute the line. v0.2.1 tags every line with `process:pid` and falls back to `MTLCopyAllDevices()`. |
| `evaluate attach ... shouldAttach=0` on every lock | Correct: `Экспериментальная интеграция` was off. Not a defect. |
| `/var/mobile/Library/OriginLiquid/` created on first run | Data-directory creation path works. |

---

## Verified in this environment (v0.2.0)

| Item | Status | Evidence |
|---|---|---|
| Portable core (physics, filter, geometry, state machine) | BUILD_VERIFIED + tested | `make -C Tests run` → **61 checks, 0 failures** |
| Tweak compiles and links (arm64) | BUILD_VERIFIED | `OriginLiquid.dylib`, 235 KB |
| Companion app compiles and links (arm64) | BUILD_VERIFIED | `OriginLiquidEditor`, 408 KB |
| Preference bundle compiles and links (arm64) | BUILD_VERIFIED | `OriginLiquidPrefs`, 107 KB |
| Ad-hoc code signature on all three binaries | BUILD_VERIFIED | `LC_CODE_SIGNATURE` present on each (`Scripts/verify_package.py`) |
| Rootless package layout | BUILD_VERIFIED | all 10 payload files under `var/jb/`, nothing on the system volume |
| Maintainer scripts executable | BUILD_VERIFIED | `postinst`, `prerm`, `postrm` at mode 0755 |
| `Root.plist` is valid XML plist | BUILD_VERIFIED | parses with `plistlib`; **26 specifiers, 6 groups, 14 keys** |
| Every specifier key exists in `OLConfiguration` | BUILD_VERIFIED | cross-checked by script — no orphan keys in either direction |
| Every preference cell writes to `com.originliquid.tweak` | BUILD_VERIFIED | single shared CFPreferences domain |
| Slider bounds / list values complete | BUILD_VERIFIED | each `PSSliderCell` has `min`/`max`/`default`; `PSListItemsCell` has 4 values + 4 titles |
| Uniform struct layout matches the shader | BUILD_VERIFIED | `static_assert`s in `OLUniforms.h` (320 bytes) |

## Implemented, not verifiable here

| Item | Status | Notes |
|---|---|---|
| Settings pane (`Settings → OriginLiquid`) | DEVICE_TEST_REQUIRED | bundle is complete and signed; needs `preferenceloader` (declared as a dependency) |
| Companion app launch after the Auto Layout fix | DEVICE_TEST_REQUIRED | crash cause identified from the device log; fix is a two-line reorder |
| App icon rendering | DEVICE_TEST_REQUIRED | PNGs generated locally and visually inspected, then embedded |
| Settings changes reaching SpringBoard without a respring | DEVICE_TEST_REQUIRED | CFPreferences + `com.originliquid.config.changed`, re-read on every lock-state change |
| Metal renderer, single full-screen pass, sRGB pipeline | DEVICE_TEST_REQUIRED | needs a GPU; runtime shader compile result is the first thing to check |
| 7 effects (Liquid Glass, Water Drop, Ripple, Jelly, Elastic, Soft Waves, Parallax) | DEVICE_TEST_REQUIRED | MSL written but **never compiled by a Metal compiler** |
| Adaptive FPS / idle freeze / dynamic resolution | DEVICE_TEST_REQUIRED | logic is unit-testable only partially |
| CoreMotion response with filtering | DEVICE_TEST_REQUIRED | gyro/accelerometer required |
| Mask painting, feather, undo, PNG persistence | DEVICE_TEST_REQUIRED | CoreGraphics path compiles |
| Theme store + ZIP import/export | DEVICE_TEST_REQUIRED | ZIP reader bounds-checked and CRC-verified |
| Lock screen layer insertion | **EXPERIMENTAL** | runtime discovery; off by default; failure = no effect |

## Not implemented

| Item | Status | Reason |
|---|---|---|
| Home screen effect | NOT_IMPLEMENTED | lock screen first; the `homeScreen` key exists in `OLConfiguration` but is deliberately absent from `Root.plist` so no switch lies to the user |
| Automatic object segmentation (Vision / Core ML) | NOT_IMPLEMENTED | spec allows deferring; manual mask is the v1 path |
| Glass clock replacement | NOT_IMPLEMENTED | would require replacing the system clock; the editor clock is decorative and labelled |
| Frosted Glass, Caustics, Chromatic, Magnetic, Crystal, Oil, Rain Drops | NOT_IMPLEMENTED | planned after the base engine is proven on device |
| Own APT repository | NOT_IMPLEMENTED | packaging is ready for it |

---

## Known risks, in order of likelihood

1. **Shader compilation on device.** The MSL has never been through a Metal compiler. If
   `newLibraryWithSource:` rejects it, the engine reports `ERROR` and draws nothing — no crash.
   `Settings → OriginLiquid → Проверить совместимость` compiles the library and prints the exact
   error.
2. **Wallpaper container discovery.** The class names used for scoring (`CSWallpaperView`,
   `PBUIWallpaperView`, `SBWallpaperEffectView`, `PLWallpaperView`) come from community dumps of
   iOS 16, not from Apple headers. Discovery is name-agnostic (any class containing "wallpaper"
   that covers the screen and has a shallow subview tree), so a rename degrades the score rather
   than breaking the lookup — but on a specific build it may still find nothing.
3. **PreferenceLoader handshake.** The bundle is installed to
   `/var/jb/Library/PreferenceBundles` and declares `NSPrincipalClass`. If the row still does not
   appear, the cause is almost always a missing `preferenceloader` or a stale Settings process —
   `killall -9 Settings` from the maintainer script covers the second case.
4. **Battery target (1–3 pp/day).** Unmeasured. The architecture is built for it (0 fps at rest,
   sensors off when the screen is off), but only a real 24 h A/B test can confirm it.
5. **Memory.** Wallpaper textures are capped at 2436 px on the long edge (~24 MB RGBA) and the
   mask is a single channel ≤ 768 px (~0.6 MB). Under the 50 MB goal in theory; unmeasured.

---

## Next steps (in order)

1. Install `0.2.0` on the iPhone X and confirm three things: the app launches, the icon renders,
   `Settings → OriginLiquid` appears.
2. Run `Проверить совместимость` and report the shader result — this is the single biggest unknown.
3. Tune the Water Drop look against the reference frames in `ref_frames/`.
4. Measure frame time at each profile with the diagnostics overlay; confirm idle freeze.
5. 24 h battery A/B with the effect on/off at equal brightness.
6. Only then: enable the lock screen integration by default and move on to §8.8 effects.
