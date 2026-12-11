# Compatibility

## Target

| | |
|---|---|
| Device | iPhone X (`iPhone10,3` / `iPhone10,6`) |
| SoC | Apple A11 Bionic, arm64 |
| RAM | 3 GB |
| Display | 1125 × 2436 |
| OS | iOS 16.7.16 |
| Jailbreak | rootless (palera1n) |

## Supported matrix

| OS | Status |
|---|---|
| iOS 16.x | primary target — the only version the code was written against |
| iOS 17.x | accepted by `OLCompatibility::isSupportedOS`; untested |
| iOS ≤ 15 | refused: the engine stays off and logs why |
| iOS ≥ 18 | refused |

Refusal is deliberate. `OLCompatibility` returns `NO`, `OLController` logs
`unsupported iOS version` and never touches the view hierarchy. A wrong guess there is a
SpringBoard crash; a refused start is a normal phone.

## Jailbreaks

| Environment | Notes |
|---|---|
| palera1n rootless (`/var/jb`) | the tested layout; package installs to `var/jb/...` |
| dopamine / roothide | `/var/jb` is probed first, so path resolution should follow |
| rootful (`/Library/...`) | `OLJailbreakPrefix()` falls back to `""`; the package itself is rootless-only |
| unc0ver / Taurine (iOS 14) | out of scope |

Injection provider: the tweak filter targets `com.apple.springboard` only. ElleKit (shipped with
palera1n) provides the loader; `control` intentionally does not hard-depend on
`mobilesubstrate` so an install cannot fail on a provider name mismatch.

## Hardware notes

* **A11 / 3 GB.** The renderer targets 30 fps at 0.75 internal scale on this class of hardware.
  The `Maximum` profile (60 fps, full resolution) is marked experimental and should not be a
  default.
* **Notch devices** (iPhone X and later) are fine: the layer is a subview of the wallpaper
  container, so the clock and the notch region are untouched.
* **Home-button devices** (iPhone 8 and earlier) are untested; nothing in the code assumes a notch.

## What breaks the effect (by design)

| Condition | Result |
|---|---|
| Metal unavailable | `ERROR`, nothing drawn, stock wallpaper intact |
| Shader compilation fails | `ERROR`, error text shown in Settings → Check compatibility |
| Wallpaper container not found | layer never attached, `status` explains it |
| No active theme | nothing drawn |
| Safe mode active (2 interrupted inits) | engine never starts |
| Corrupt `configuration.json` | quarantined, defaults used, engine starts normally |
| Missing wallpaper file for the active theme | theme skipped, `no active theme` |

None of these produce a respring loop.

## Interoperability

* Coexists with wallpaper tweaks as long as they do not replace the lock screen container the
  adapter picks. If another tweak's view scores higher in the probe, OriginLiquid may attach to it
  — check `Settings → Check compatibility` for the candidate list.
* Does not hook SpringBoard, so it cannot conflict with tweaks that do.
* No private framework is linked; everything is resolved at runtime.
