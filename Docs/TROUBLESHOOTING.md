# Troubleshooting

## Nothing happens on the lock screen

Check, in order:

1. **Is the effect enabled at all?** `Settings → Enable OriginLiquid` **and**
   `Settings → Experimental integration` (off by default) **and**
   `Settings → Lock screen effect`.
2. **Is a theme applied?** Home screen must show a theme name, not "No theme selected".
3. **Was the container found?** `Settings → Check compatibility` prints every candidate with its
   score. If the list is empty, the probe found no view covering the screen whose class contains
   "wallpaper". That is a real finding, not a bug — send the report.
4. **Is the tweak loaded?** The dylib is in
   `/var/jb/Library/MobileSubstrate/DynamicLibraries/OriginLiquid.dylib`; if the injection
   provider is missing, nothing runs. `Settings → Export diagnostics` shows the process and the
   safe-mode state.

## The app shows a black preview

The preview is a Metal surface. In order of likelihood:

1. **Shader compilation failed.** `Settings → Check compatibility` compiles the library and shows
   the exact Metal error. This is the single most likely failure in this build, because the MSL
   was never through an Apple compiler during development.
2. **No wallpaper.** A new theme starts empty; the editor opens the photo picker automatically.
3. **Safe mode.** Two interrupted initialisations disable the engine. Clearing it:
   `rm /var/mobile/Library/OriginLiquid/State/failures.txt`.

## Respring loop after installing

Should be impossible: the constructor only schedules work, and safe mode trips after two
interrupted starts. If it happens anyway:

```bash
# from SSH, before the next respring
rm -f /var/mobile/Library/OriginLiquid/State/failures.txt
echo 2 > /var/mobile/Library/OriginLiquid/State/failures.txt   # force safe mode
killall -9 SpringBoard
```

Then remove the package. Safe mode is evaluated at injection time, so forcing it before the
respring prevents the engine from starting.

## Effect is invisible but the app works

* The mask may be empty **and** the effect is "Water Drop" with a mask bounding box of zero —
  in that case a default droplet at the centre is used. If you painted a mask somewhere else,
  the droplet follows the mask.
* `Intensity` at 0, or `Refraction` at 0, produces a visually identical image.
* Check the engine state string on the Home screen: `VISIBLE_IDLE` is normal at rest,
  `ERROR` is not.

## Battery drain

If drain is higher than expected:

1. Set the profile to **Battery Saver** (15 fps, minimal simulation resolution).
2. Keep **Idle freeze** on. With it off the engine renders continuously — that is the one setting
   that can realistically cost several percent per day.
3. Keep **Respect Low Power Mode** on.
4. Verify the screen-off path: lock the device and confirm the engine reports `SUSPENDED` in the
   diagnostics export.

## Importing a theme fails

The importer rejects: archives > 64 MB, wallpapers > 32 MB, absolute or `..` paths, unsupported
compression methods, CRC mismatches, and manifests from a newer format version. The alert shows
the specific reason. `.originliquid` files exported by OriginLiquid always re-import; ZIPs made by
desktop tools work if they contain `manifest.json` and a wallpaper.

## Logs

`Settings → Export diagnostics` produces a text report: version, device, iOS, safe-mode state,
the last 400 log lines, the compatibility summary and the shader compile result. Logging to a
file is off unless `Debug logging` is enabled; when enabled the file is
`/var/mobile/Library/OriginLiquid/Logs/originliquid.log` and is capped at 512 KB.
