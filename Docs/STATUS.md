# Status ledger

Every claim in this file is backed by something that was actually executed, or is explicitly
marked as unverified. Statuses:

`IMPLEMENTED` · `BUILD_VERIFIED` · `DEVICE_VERIFIED` · `EXPERIMENTAL` ·
`DEVICE_TEST_REQUIRED` · `BLOCKED` · `NOT_IMPLEMENTED`

**The whole attach path is `DEVICE_VERIFIED` on iOS 16.7.16**: install, Settings pane writing through
to SpringBoard, wallpaper-container discovery, GPU handle in SpringBoard, runtime MSL compilation and
layer insertion into `PBUIWallpaperView`. v0.2.7 was the first build in the project's history to
compile the shaders and attach the layer on the device.

What is **not** yet verified is the picture itself: that the effect is visible and looks like water.
"Attached" means the layer is in the view hierarchy, not that the frame is correct.

### v0.2.7 run: attach succeeded, wallpaper did not

```
20:49:44 [INFO]  Metal device ready: Apple A11 GPU via MTLCreateSystemDefaultDevice
20:49:44 [INFO]  shader library compiled in 283.6 ms
20:49:44 [INFO]  renderer ready (pixelFormat=81, gpu=Apple A11 GPU)
20:49:45 [ERROR] wallpaper upload failed: Image decoding failed
20:49:45 [ERROR] wallpaper load failed: Image decoding failed
20:49:45 [INFO]  engine visible
20:49:45 [INFO]  layer attached to PBUIWallpaperView
```

`Image decoding failed` originates inside `MTKTextureLoader`, which calls ImageIO; `UIImage` had
already produced a `CGImage`. The theme directory contained only `manifest.json`, `thumbnail.jpg`
and `wallpaper.jpg` — **no mask file**. The renderer's header promised `nil means "no mask" =
full-image effect`, but the draw path bound a dark 18/18/20 placeholder, reducing coverage to
roughly 7%. Even with a working wallpaper the effect would have been invisible.

0.2.8 replaces `MTKTextureLoader` with a direct `CGBitmapContext` + `replaceRegion:` upload (the
same mechanism `OLMaskEngine` already uses), adds a white mask placeholder, and refuses to attach
an opaque layer when no wallpaper bitmap exists — previously that could cover the lock screen with
a dark rectangle.

### v0.2.8 run: the wallpaper fix is confirmed

```
07:50:52 evaluate attach (screen on): locked=1 blanked=0 shouldAttach=1
07:50:53 wallpaper container found: UIImageView (score 34)
07:50:53 shader library compiled in 2.7 ms          <- cached on the second attach
07:50:53 renderer ready (pixelFormat=81, gpu=Apple A11 GPU)
07:50:53 wallpaper uploaded 1827x2436 (17.0 MB)     <- absent in 0.2.7, now present
07:50:53 engine visible
07:50:53 layer attached to UIImageView
```

The manual BGRA8 upload works on the device. Downscaling to the 2436 px cap also works. The
second attach reused the cached library in 2.7 ms instead of recompiling.

A screenshot settled the remaining question: the lock screen showed the user's **own** wallpaper,
while the active theme contains a different photo. So the layer was attached but **not visible** —
`insertLayer:` added it as a subview of the matched `UIImageView`, and the real wallpaper was drawn
by a view above it.

0.2.9 inserts the layer with `insertSubview:aboveSubview:` into the matched view's superview, and
logs every plausible candidate (class, depth, frame, score) at attach time. That both fixes the
likely placement bug and makes the hierarchy visible in the log if it fails again.

The companion-app preview still shows a decorative clock and a black background: Metal returns
`nil` there, so the preview cannot render. That is a separate, unfixed task.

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

## Device evidence collected (v0.2.1 – v0.2.6)

Each release below removed exactly one hypothesis. None of this is inferred from source code; every
line is real device output.

| Observation | Consequence |
|---|---|
| Every log line now carries `process:pid`; the `no Metal device` error came from `OriginLiquidEditor:1799`, **not** SpringBoard | The renderer was never being set up in SpringBoard at all. Fixed by the attach pipeline, not by the GPU layer. |
| `MTLCopyAllDevices` is absent on iOS (`dlsym` returns NULL) | Removed as a fallback path; it is a macOS-only symbol. |
| SpringBoard: `device ok via MTLCreateSystemDefaultDevice - Apple A11 GPU (apple4)` | **GPU access works in SpringBoard.** The engine can render. |
| App process: `device nil` even at +1 s and +3 s | Not a race. The companion app cannot get a Metal device on this jailbreak, and no amount of retrying changes it. |
| Adding `com.apple.private.security.no-sandbox` changed nothing: `HOME=/var/mobile`, container `(none)`, 365 Preferences entries readable — identical to SpringBoard | **Sandbox is not the cause.** The entitlement was added on a hypothesis and is kept only because it is harmless. |
| `csops` flags `0x2600100f` (valid\|platform\|signed) and the `MTLCreateSystemDefaultDevice` address `0x1c561f760` are **identical** in both processes | **Code signing is not the cause.** Same function, same address, same flags, different result. |
| `IOServiceMatching("IOAccelerator")` → 0 services in SpringBoard, where Metal works | The probe was broken, not the GPU: `IOServiceMatching` matches exact class names. Corrected to `AGXAccelerator`. |
| With the corrected name: `AGXAccelerator -> 1 service(s)`, class `AGXAcceleratorG10P_B0` | IOKit is visible to the app process too. IOKit is not the wall. |
| `evaluate attach (screen on): locked=1 blanked=0 shouldAttach=1` | The attach pipeline fires correctly on lock. |
| `wallpaper container found: PBUIWallpaperView (score 108)` | **Lock-screen container discovery works** on iOS 16.7.16 — the biggest naming risk did not materialise. |
| `engine setup failed: program_source:348:17: warning: unused variable 'aspect'` | The pipeline reached runtime MSL compilation and the Metal compiler rejected the source. See v0.2.7 below. |

### v0.2.7: the shader defect, found and fixed

The reported message was a **warning**, which cannot fail a compile alone. Metal returns the whole
diagnostic list as one string with warnings first, so the single-line log showed the first entry and
hid the error underneath. The log formatter also dropped the `process:pid` tag on every line after
the first, which is why the error never appeared.

The actual error was `Shaders/SoftWaves.metal:35`:

```metal
float3 normal = normalize(float3(-slope * 0.6f, 1.0f));   // two scalars — invalid
```

`slope` is a scalar, so that is a two-scalar `float3` constructor. Metal accepts `float3(f)`,
`float3(f,f,f)`, `float3(f2,f)` and `float3(f,f2)` only. Every other `float3(vector, scalar)` in the
shaders is legal; this was the sole exception. A second defect, a dead `const float aspect` in
`ol_water_drop_apply`, produced the masking warning.

Both are now detected mechanically by `Scripts/validate_shaders.py` (type-aware constructor arity
plus dead-local detection), verified by reintroducing the bugs into a scratch copy and confirming a
non-zero exit. The shipped `0.2.7` dylib was checked byte-wise for the fixed expression.

**Still unproven:** that the effect renders. That needs one device run.

### v0.2.7 on device: compiled and attached

The run that closed the loop:

```
20:39:11 [SpringBoard:2092] [ERROR] shader compile failed (335.1 ms): ... unused variable 'aspect'
20:46:47 [SpringBoard:2092] [ERROR] shader compile failed (90.8 ms):  ... unused variable 'aspect'
20:48:05 [SpringBoard:2092] [ERROR] shader compile failed (88.3 ms):  ... unused variable 'aspect'
20:49:44 [SpringBoard:2171] [INFO] shader library compiled in 283.6 ms
20:49:45 [SpringBoard:2171] [INFO] layer attached to PBUIWallpaperView
```

Four failures, then a clean compile and an attach one second later. Note that the old log lines
*still* show only the `unused variable` warning — that is the 0.2.6 binary, and it is exactly the
masking that 0.2.7 fixes. The 0.2.7 process has no warning at all.

Remaining question for the next run: whether `wallpaper uploaded WxH` and `engine visible` appear
between the compile and the attach. Without a wallpaper texture the layer attaches but shows
nothing.

---

## Verified in this environment (v0.2.11)

| Item | Status | Evidence |
|---|---|---|
| Portable core (physics, filter, geometry, state machine) | BUILD_VERIFIED + tested | `make -C Tests run` (inside WSL) → **66 checks, 0 failures** |
| Tweak compiles and links (arm64) | BUILD_VERIFIED | `OriginLiquid.dylib`, 252,512 B |
| Manual BGRA8 wallpaper upload compiled in | BUILD_VERIFIED | dylib contains `Implausible wallpaper dimensions`, `Could not create wallpaper bitmap context` |
| `MTKTextureLoader` removed from the tweak | BUILD_VERIFIED | `newTextureWithCGImage` selector absent from the dylib |
| Attach fail-safe compiled in | BUILD_VERIFIED | UTF-16LE `wallpaper undecodable — effect inactive…` present |
| Companion app compiles and links (arm64) | BUILD_VERIFIED | `OriginLiquidEditor`, 425,600 B |
| Preference bundle compiles and links (arm64) | BUILD_VERIFIED | `OriginLiquidPrefs`, 108,416 B |
| Shader source passes static structural checks | BUILD_VERIFIED | `validate_shaders.py`: 11 files, 738 lines, 27 functions — balance, ordering, duplicates, constructor arity, dead locals |
| The fixed expression is inside the shipped dylib | BUILD_VERIFIED | byte-wise search of the packaged `.dylib` for `float3(-slope * 0.6f * dir, 1.0f)` = 1 hit; the broken two-scalar form = 0 hits |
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
| Settings pane (`Settings → OriginLiquid`) | **DEVICE_VERIFIED** | the row renders and its cells write values — confirmed by the config change reaching SpringBoard |
| Companion app launch after the Auto Layout fix | **DEVICE_VERIFIED** | app launches, creates `Themes/`, and logs as `OriginLiquidEditor:<pid>` |
| App icon rendering | DEVICE_TEST_REQUIRED | PNGs generated locally and embedded; never confirmed visually on the home screen |
| Settings changes reaching SpringBoard without a respring | **DEVICE_VERIFIED** | `configuration reloaded (enabled=1 experimental=1)` in the SpringBoard process |
| Lock-screen wallpaper container discovery | **DEVICE_VERIFIED** | `wallpaper container found: PBUIWallpaperView (score 108)` |
| Metal device acquisition in SpringBoard | **DEVICE_VERIFIED** | `device ok via MTLCreateSystemDefaultDevice - Apple A11 GPU (apple4)` |
| Runtime shader compilation | **DEVICE_VERIFIED** | `shader library compiled in 283.6 ms` — the first successful compile after four failures at 88–335 ms; cached compile on later attaches takes 2.7 ms |
| Wallpaper decode + GPU upload | **DEVICE_VERIFIED** | `wallpaper uploaded 1827x2436 (17.0 MB)` in 0.2.8; the same line was an error in 0.2.7 |
| Lock screen layer insertion | **DEVICE_VERIFIED** | `layer attached to PBUIWallpaperView` (0.2.7) and to `UIImageView` (0.2.8, no-passcode device) |
| Metal renderer, single full-screen pass, sRGB pipeline | DEVICE_TEST_REQUIRED | pipeline builds and the layer is attached; **no frame has been visually confirmed** |
| 7 effects (Liquid Glass, Water Drop, Ripple, Jelly, Elastic, Soft Waves, Parallax) | DEVICE_TEST_REQUIRED | MSL compiled on device in 0.2.7; no effect frame visually confirmed |
| Adaptive FPS / idle freeze / dynamic resolution | DEVICE_TEST_REQUIRED | logic is unit-testable only partially |
| CoreMotion response with filtering | DEVICE_TEST_REQUIRED | gyro/accelerometer required |
| Mask painting, feather, undo, PNG persistence | DEVICE_TEST_REQUIRED | CoreGraphics path compiles |
| Theme store + ZIP import/export | DEVICE_TEST_REQUIRED | ZIP reader bounds-checked and CRC-verified |
| Lock screen integration (opt-in switch) | **EXPERIMENTAL** | the layer now attaches; the feature stays behind the `Экспериментальная интеграция` switch until the effect is confirmed to look right |

## Known limitation: no Metal device in the companion app

`MTLCreateSystemDefaultDevice()` returns a valid device in SpringBoard and `nil` in
`OriginLiquidEditor`, on the same build, with identical code-signing flags, identical sandbox
state, identical function address and full IOKit visibility. Every hypothesis tried on device
(sandbox, signature, race, IOKit) was measured and eliminated.

| Item | Status | Consequence |
|---|---|---|
| GPU rendering inside the editor app | **BLOCKED** | `OLMetalView` reports `no Metal device` there and falls back cleanly |
| Editor preview | IMPLEMENTED (CPU fallback) | since 0.2.11 the editor renders a real CoreGraphics preview with a simplified droplet lens and a `· CPU` tag when Metal is unavailable; not visually confirmed on device |
| GPU-accurate editor preview | BLOCKED | Metal returns nil inside the app process on this jailbreak; sandbox, signature, race and IOKit were each eliminated by measurement |

The planned workaround is a Core Graphics / CPU preview in the editor while the GPU path stays in
SpringBoard, where it is proven to work. That is not implemented yet.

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

1. **Shader compilation on device.** **Resolved in 0.2.7.** The compiler rejected the source in
   0.2.6 over a two-scalar `float3` in `SoftWaves.metal`; the fix compiles in 283.6 ms and the
   layer attaches. `Scripts/validate_shaders.py` now blocks that class of error at build time.
   Residual risk: a future shader edit could introduce a defect the static checks do not model —
   the compiler remains the only authority, and `Logs/shader-compile.log` captures its full output.
2. **Wallpaper container discovery.** **Resolved for iOS 16.7.16**: `PBUIWallpaperView` scored 108
   and was accepted. The scoring list still comes from community dumps rather than Apple headers,
   so a future build could rename things, but on this device the risk is retired.
3. **No Metal device in the companion app.** Measured and unexplained. SpringBoard renders, the
   editor does not. Sandbox, signature, race and IOKit were each eliminated by device evidence.
   The editor degrades cleanly; a CPU preview is the planned workaround.
4. **PreferenceLoader handshake.** Resolved in practice — the pane appears and writes work.
5. **Battery target (1–3 pp/day).** Unmeasured. The architecture is built for it (0 fps at rest,
   sensors off when the screen is off), but only a real 24 h A/B test can confirm it.
6. **Memory.** Wallpaper textures are capped at 2436 px on the long edge (~24 MB RGBA) and the
   mask is a single channel ≤ 768 px (~0.6 MB). Under the 50 MB goal in theory; unmeasured.

---

## Next steps (in order)

1. ~~Install `0.2.7` and read the log~~ — **done**: `shader library compiled in 283.6 ms`,
   `layer attached to PBUIWallpaperView`.
2. Confirm the effect is **visible** on the lock screen and that `wallpaper uploaded WxH` and
   `engine visible` appear in the log. Attached is not the same as drawn.
3. Tune the Water Drop look against the reference frames in `ref_frames/`.
4. Measure frame time at each profile with the diagnostics overlay; confirm idle freeze.
5. Decide the editor preview strategy (CPU preview vs. solving the app-side Metal refusal).
6. 24 h battery A/B with the effect on/off at equal brightness.
7. Only then: enable the lock screen integration by default and move on to §8.8 effects.

## Audit pass (v0.2.10)

A full read-through of all 131 files found and fixed eight defects:

1. `OLWaveSimulation::writeUniforms` did not compact active ripples. The shader reads exactly
   `u.misc.x` entries from index 0, so live ripples in slots 3 and 5 were invisible. Fixed, with a
   regression test (`testRippleUniformsArePacked`).
2. `OLLifecycle` never read the initial Darwin state; a respring while locked left `isLocked == NO`
   until the next lock event. Fixed with `notify_get_state()` at start.
3. The Settings pane's "Open editor" button used `canOpenURL:`, which always fails when called
   from Settings.app because `LSApplicationQueriesSchemes` cannot be declared there. Fixed by
   trusting `openURL:`'s completion handler.
4. `OLProject initWithManifest:` read missing keys as 0 instead of defaults, silently disabling
   the effect. Fixed by merging with defaults and checking types.
5. `OLProjectStore activeProject:` did not check the JSON root type and could throw on an array.
6. `OLProjectStore duplicateProject:` could pass nil to `stringByAppendingPathComponent:`.
7. `OLMetalView` kept a stale tilt reference because it only updated on wake-up.
8. The injection filter still contained the temporary diagnostic bundles
   (`com.apple.Preferences`, `com.apple.mobileslideshow`); only SpringBoard remains.

Not fixed: Metal is still nil inside the companion app (CPU preview is the planned workaround);
`OLZip` skips CRC validation when the stored CRC is 0; `deleteProject:` uses a weak `hasPrefix:`
path check. These are documented, not silently ignored.


## Final audit pass (v0.2.11)

Completed the remaining items from the 0.2.10 audit:

- CPU preview in the editor: CoreGraphics rendering of the wallpaper with a
  simplified droplet lens, labelled with a CPU tag. Replaces the opaque black
  Metal surface when Metal is unavailable in the app process.
- OLPreviewView: repeating NSTimer now uses a weak block target, breaking a
  retain cycle that prevented deallocation.
- OLHomeViewController, OLThemesViewController, OLEffectsViewController:
  notification observers removed in dealloc.
- OLZip: CRC verified even when the stored value is zero.
- OLProjectStore.deleteProject: identifier checked as a single safe path
  component and parent must equal the canonical Themes directory, instead of
  a weak hasPrefix check.
- Docs/TROUBLESHOOTING.md: candidate list comes from the log, not from the
  Settings compatibility pane; black-preview section rewritten for CPU.
- README.md: removed the stale claim that 0.2.8 wallpaper upload was untested.

Checks: 66/66 host tests, shader validator, build, verify_package (1 warning),
byte-wise verification of the new code paths in the shipped binaries.

The only remaining limitation is the GPU preview inside the companion app:
Metal returns nil there. The CPU fallback is the supported replacement. No
frame of the lock-screen effect has been visually confirmed yet.
