# Private API register

Rule followed in this project: **no private symbol is a requirement.** Every private name is
either (a) used only for *scoring* a discovered view, or (b) merely reported by the diagnostics
screen. Nothing is swizzled.

| Symbol | Kind | Where used | Provenance | Confidence | iOS |
|---|---|---|---|---|---|
| `CSCoverSheetViewController` | class | reported only (`OLCompatibility`) | community dumps of CoverSheet | medium | 16.x |
| `CSWallpaperView` | class | scoring bonus in `OLWallpaperAdapter` | community dumps of CoverSheet | medium | 16.x |
| `PBUIWallpaperView` | class | scoring bonus | PaperBoardUI (public framework, private class) | medium-high | 13–16 |
| `SBWallpaperEffectView` | class | scoring bonus | SpringBoardUI | medium | 13–16 |
| `PLWallpaperView` | class | scoring bonus | PhotosUI/legacy wallpaper | low | old |
| `SBLockScreenManager` | class | reported only | SpringBoardUI | high (exists), unused | 16.x |

Confidence levels are honest guesses from open-source tweaks and class dumps; **none were
verified against a live iOS 16.7.16 device in this environment.** That is precisely why the
adapter does not depend on them.

## What is actually used at runtime

Only public API:

| Mechanism | Purpose |
|---|---|
| `notify_register_dispatch("com.apple.springboard.lockstate")` | locked / unlocked |
| `notify_register_dispatch("com.apple.springboard.hasBlankedScreen")` | display off |
| `notify_register_dispatch("com.apple.springboard.lockcomplete")` | lock animation finished |
| `notify_post` (own names) | config/theme changes without a respring |
| `objc_getClass` / `class_respondsToSelector` | availability guards |
| `UIApplication.windows` + view-tree walk | find the wallpaper container |
| `UIView addSubview` | insert the effect layer |

Darwin notification names are not API either, but they are stable across iOS versions for years
and — critically — a missing notification degrades to "the layer is never attached", which is a
safe no-op.

## Container discovery rules

A view is a candidate when all of these hold:

1. its class name contains `wallpaper` (case-insensitive) **or** it is a `UIImageView`;
2. its frame covers ≥ 90 % of the window area;
3. it is visible (`!hidden`, `alpha ≥ 0.01`);
4. it has ≤ 8 subviews and none of them is a `UILabel` / `UITextView`
   (a container holding the clock is never a safe host).

Scoring: known class name (+100 − 5·index), `UIImageView` (+25), depth (capped at +20).

If no candidate is found the adapter returns `nil`, `OLController` sets
`status = "wallpaper container not found — effect inactive"` and the stock wallpaper remains
untouched. The compatibility screen in the app prints the full candidate report so a device test
can reveal the real hierarchy in one pass.

## What OriginLiquid deliberately does not do

* No hook on `SpringBoard`, `CSCoverSheetViewController`, the lock screen manager or the wallpaper
  controller.
* No global overlay window.
* No gesture recognizer installed on the lock screen (system gestures are untouched by
  construction, because the layer is `userInteractionEnabled = NO`).
* No modification of system files, the signed system volume, Secure Enclave, Face ID or passcode
  handling.
* No entitlement requests beyond the companion app's jailbreak-typical
  `platform-application` / `no-container`, which are only meaningful on an already-relaxed device.
