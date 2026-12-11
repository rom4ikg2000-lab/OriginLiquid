# Status ledger

Every claim in this file is backed by something that was actually executed, or is explicitly
marked as unverified. Statuses:

`IMPLEMENTED` · `BUILD_VERIFIED` · `DEVICE_VERIFIED` · `EXPERIMENTAL` ·
`DEVICE_TEST_REQUIRED` · `BLOCKED` · `NOT_IMPLEMENTED`

**No item is `DEVICE_VERIFIED`.** There was no iPhone available in this build environment.

---

## Environment actually used

| Item | Value |
|---|---|
| Host | Windows 11 + WSL2 Ubuntu |
| Build path | `/home/roman/ol-build` (mirror of the workspace — Theos rejects spaces in paths) |
| Theos | `/home/roman/theos`, SDK `iPhoneOS16.5.sdk`, bundled clang 11.1.0 + `bin/ldid` |
| Metal compiler | **absent** (no macOS/Xcode) → build path B, runtime shader compilation |
| Host C++ tests | g++ 13, `make -C Tests run` |

---

## Verified in this environment

| Item | Status | Evidence |
|---|---|---|
| Portable core (physics, filter, geometry, state machine) | BUILD_VERIFIED + tested | `make -C Tests run` → **61 checks, 0 failures** |
| Tweak compiles and links (arm64) | BUILD_VERIFIED | `OriginLiquid.dylib`, 248 KB |
| Companion app compiles and links (arm64) | BUILD_VERIFIED | `OriginLiquidEditor`, 402 KB |
| Ad-hoc code signature on both binaries | BUILD_VERIFIED | `LC_CODE_SIGNATURE` present (Theos `bin/ldid`) |
| Rootless package layout | BUILD_VERIFIED | `dpkg-deb --contents` → `var/jb/...`, no writes to the system volume |
| Single-package install (tweak + app) | BUILD_VERIFIED | `com.originliquid.tweak_0.1.0-*_iphoneos-arm64.deb` |
| Uniform struct layout matches the shader | BUILD_VERIFIED | `static_assert`s in `OLUniforms.h` (320 bytes) |

## Implemented, not verifiable here

| Item | Status | Notes |
|---|---|---|
| Metal renderer, single full-screen pass, sRGB pipeline | DEVICE_TEST_REQUIRED | needs a GPU; runtime shader compile result is the first thing to check |
| 7 effects (Liquid Glass, Water Drop, Ripple, Jelly, Elastic, Soft Waves, Parallax) | DEVICE_TEST_REQUIRED | MSL written but **never compiled by a Metal compiler** |
| Adaptive FPS / idle freeze / dynamic resolution | DEVICE_TEST_REQUIRED | logic is unit-testable only partially |
| CoreMotion response with filtering | DEVICE_TEST_REQUIRED | gyro/accelerometer required |
| Mask painting, feather, undo, PNG persistence | DEVICE_TEST_REQUIRED | CoreGraphics path compiles |
| Theme store + ZIP import/export | DEVICE_TEST_REQUIRED | ZIP reader bounds-checked and CRC-verified |
| Configuration atomic write + corruption recovery | DEVICE_TEST_REQUIRED | path/permissions differ on device |
| Lock screen layer insertion | **EXPERIMENTAL** | runtime discovery; off by default; failure = no effect |

## Not implemented

| Item | Status | Reason |
|---|---|---|
| Home screen effect | NOT_IMPLEMENTED | lock screen first; `homeScreenEnabled` exists but is inert and documented as such |
| Automatic object segmentation (Vision / Core ML) | NOT_IMPLEMENTED | spec allows deferring; manual mask is the v1 path |
| Glass clock replacement | NOT_IMPLEMENTED | would require replacing the system clock; the editor clock is decorative and labelled |
| Frosted Glass, Caustics, Chromatic, Magnetic, Crystal, Oil, Rain Drops | NOT_IMPLEMENTED | planned after the base engine is proven on device |
| Own APT repository | NOT_IMPLEMENTED | packaging is ready for it |
| PreferenceBundle | NOT_IMPLEMENTED (by design) | settings live in the app to avoid injecting into Settings.app |

---

## Known risks, in order of likelihood

1. **Shader compilation on device.** The MSL has never been through a Metal compiler. If
   `newLibraryWithSource:` rejects it, the engine reports `ERROR` and draws nothing — no crash.
   `Settings → Check compatibility` compiles the library and prints the exact error.
2. **Wallpaper container discovery.** The class names used for scoring (`CSWallpaperView`,
   `PBUIWallpaperView`, `SBWallpaperEffectView`, `PLWallpaperView`) come from community dumps of
   iOS 16, not from Apple headers. Discovery is name-agnostic (any class containing "wallpaper"
   that covers the screen and has a shallow subview tree), so a rename degrades the score rather
   than breaking the lookup — but on a specific build it may still find nothing.
3. **Battery target (1–3 pp/day).** Unmeasured. The architecture is built for it (0 fps at rest,
   sensors off when the screen is off), but only a real 24 h A/B test can confirm it.
4. **Memory.** Wallpaper textures are capped at 2436 px on the long edge (~24 MB RGBA) and the
   mask is a single channel ≤ 768 px (~0.6 MB). Under the 50 MB goal in theory; unmeasured.
5. **`-Wno-deprecated-declarations`** is used for `UIImageJPEGRepresentation`. It works on iOS 16.

---

## Next steps (in order)

1. Install on the iPhone X, run `Settings → Check compatibility`, report the shader result.
2. Tune the Water Drop look against the reference frames in `ref_frames/`.
3. Measure frame time at each profile with the diagnostics overlay; confirm idle freeze.
4. 24 h battery A/B with the effect on/off at equal brightness.
5. Only then: enable the lock screen integration by default and move on to §8.8 effects.
