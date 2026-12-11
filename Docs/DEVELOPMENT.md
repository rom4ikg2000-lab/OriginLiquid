# Development notes

## Reading the reference

The 35-second reference clip was extracted to `ref_frames/` (18 frames, 2 s apart) plus a contact
sheet. What it establishes, and what it does not:

**Observed**
* A photographic wallpaper (orange fabric) with a real water droplet resting on it.
* The droplet has a strong specular highlight at the upper left, a dark contact shadow below, and
  the fabric pattern is visible *inside* it, magnified and compressed at the rim.
* A tall condensed cream clock above the droplet.
* Editor: `Отмена` / `Готово`, a rounded canvas, a hint line, a brush/eraser/clear toolbar and a
  brush-size slider.
* A bottom sheet `Украшение` with tabs `Динамические эффекты` / `Область эффекта`, an effect card
  row and a `Преломление` slider.
* Area options: `Настенный фон` (wallpaper), `Основной объект` (main object), `Весь экран`
  (whole screen).

**Not observable** — do not claim otherwise
* the actual algorithm behind the effect (vivo does not publish it),
* whether touch or tilt interaction exists on the lock screen,
* the exact refraction/lighting model.

The implementation therefore targets the *appearance*: spherical-cap surface, lens magnification,
rim compression, Fresnel edge, key-light specular, contact shadow. Nothing is copied from vivo.

## Frame-by-frame targets for tuning

When the build runs on the device, compare against `ref_frames/f_09.jpg` (the clearest droplet):

| Feature | Expected look |
|---|---|
| Highlight | one small, bright, slightly elongated spot at 10–11 o'clock |
| Rim | thin bright ring, brighter at the bottom right (secondary light) |
| Interior | fabric visible, magnified ~1.15×, pattern compressed near the rim |
| Shadow | soft, offset down-left, ~40 % darkening |
| Edge | crisp but anti-aliased over ~2 px |

Knobs that move these: `highlight` (specular), `depth` (rim absorption + shadow strength),
`refraction` (lens displacement), `amplitude` (bulge height).

## Coordinate conventions

* View UV: `(0,0)` top-left, `(1,1)` bottom-right. Metal's `[[position]]` y is flipped once in the
  vertex stage (`p * float2(0.5, -0.5) + 0.5`), after which everything is consistent.
* Image UV: same orientation, row 0 = top of the bitmap (`MTKTextureLoader` preserves this).
* Mask UV: image UV. Never screen UV.
* Aspect-corrected space inside shaders: `q = (uv - center) * float2(aspect, 1)` so circles stay
  circles on a 19.5:9 display.

## Adding an effect

1. Create `Shaders/YourEffect.metal` with one function
   `float3 ol_your_effect_apply(float2 uv, float2 imageUV, float3 baseColor, float maskValue, constant OLUniforms &u, texture2d<float> wp, float2 texelSize)`.
2. Add the file name to `ORDER` in `Scripts/embed_shaders.py` **before** `Composite.metal`.
3. Add a `case` in `Composite.metal`.
4. Add the id to `ol::EffectId` (`OLPhysicsParameters.h`), to `OLProject::sanitize` bounds, and to
   the UI lists (`OLEffectsViewController`, `OLEditorViewController`, `OLL10n`).
5. Rebuild — the shader is embedded automatically.

No new pipeline state is needed: one fragment function dispatches on `u.misc.y`.

## Debugging on device without Xcode

* `Settings → Check compatibility` — class availability, Metal device, **shader compile log**.
* `Settings → Export diagnostics` — 400 log lines + environment.
* `Settings → Debug logging` — also writes `/var/mobile/Library/OriginLiquid/Logs/originliquid.log`
  (capped at 512 KB).
* Engine state is shown live on the Home screen: `VISIBLE_IDLE` at rest is correct, continuous
  `ACTIVE_RENDERING` while nothing moves means idle detection is broken.

## Rules this codebase follows

* No fake functions, no dead buttons, no placeholder results.
* A feature that cannot be verified is labelled `DEVICE_TEST_REQUIRED`, not "done".
* Failure always degrades to "stock wallpaper", never to a broken lock screen.
* The CPU does control and light maths; the GPU does pixels.
