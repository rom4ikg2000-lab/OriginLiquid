# Build

## Environment used for this build

```
Windows 11 + WSL2 Ubuntu 24.04
Theos           /home/roman/theos      (SDK iPhoneOS16.5.sdk)
Toolchain       theos/toolchain/linux/iphone/bin/clang 11.1.0
Signing         theos/bin/ldid         (bundled — no system ldid needed)
Target          iphone:clang:latest:16.0, ARCHS=arm64, rootless
```

### The space-in-path problem

Theos aborts with:

```
Your project is located at "...", which contains spaces. Spaces are not supported
```

The project lives inside a Windows workspace whose path contains a space, so `Scripts/build.sh`
mirrors it to `$HOME/ol-build` (space-free), builds there and copies the package back. This is a
build-system workaround, not a code requirement.

## Commands

```bash
THEOS=~/theos Scripts/build.sh          # debug build  → packages/*.deb
THEOS=~/theos Scripts/build.sh final    # FINALPACKAGE=1 (stripped)
THEOS=~/theos Scripts/build.sh clean    # clean both projects
```

Manual equivalent, from a space-free directory:

```bash
python3 Scripts/embed_shaders.py .
cd app && make && cd ..
cp -a app/.theos/obj/OriginLiquidEditor.app layout/Applications/
make clean && make package THEOS_PACKAGE_SCHEME=rootless ARCHS=arm64
```

## Metal: build path B (runtime compilation)

There is **no Apple Metal compiler on Linux**. `xcrun -sdk iphoneos metal` does not exist here, so
`.metal → .air → .metallib` is impossible in this environment.

Chosen approach:

1. `Shaders/*.metal` remain the single source of truth (11 files, concatenated in a fixed order).
2. `Scripts/embed_shaders.py` generates `Engine/Renderer/OLShaderSource.h` — the concatenated
   source as C string literals.
3. `OLShaderLibrary` compiles it **once per process** with
   `-[MTLDevice newLibraryWithSource:options:error:]` during engine initialisation and caches the
   `MTLLibrary`.

Why this is acceptable:

* compilation happens once, never during animation;
* the tweak and the app are guaranteed to use identical shader code;
* a failure is contained: the engine goes to `ERROR`, draws nothing, and the stock wallpaper
  stays visible.

Cost: ~0.3–1.5 s on first use on an A11 (measured only on device). The engine is initialised on
the lock screen *after* the wallpaper container is found, so this cost is not on the critical
unlock path.

If a macOS machine is available, pre-compiling is strictly better:

```bash
xcrun -sdk iphoneos metal -c Shaders/*.metal -o build/
xcrun -sdk iphoneos metallib build/*.air -o Resources/OriginLiquid.metallib
```

…then load with `newLibraryWithFile:` in `OLShaderLibrary.mm`. The rest of the engine does not
care which path produced the library.

## Package verification

```bash
dpkg-deb --info packages/*.deb
dpkg-deb --contents packages/*.deb
```

Expected layout (rootless):

```
var/jb/Applications/OriginLiquidEditor.app/OriginLiquidEditor
var/jb/Applications/OriginLiquidEditor.app/Info.plist
var/jb/Library/MobileSubstrate/DynamicLibraries/OriginLiquid.dylib
var/jb/Library/MobileSubstrate/DynamicLibraries/OriginLiquid.plist
```

Nothing is written outside `var/jb/`; the signed system volume is never touched.

Signature check without `otool`:

```python
import struct
d = open("OriginLiquid.dylib", "rb").read()
ncmds = struct.unpack("<I", d[16:20])[0]
off = 32
for _ in range(ncmds):
    cmd, sz = struct.unpack("<II", d[off:off + 8])
    if cmd == 0x1D:
        print("LC_CODE_SIGNATURE", struct.unpack("<II", d[off + 8:off + 16]))
    off += sz
```

## Host unit tests

```bash
make -C Tests run      # g++ only, no Apple SDK
```

Covers: spring convergence and clamping, huge-dt safety, ripple lifecycle and pool saturation,
drag flood protection, soft reset, filter dead zone/engagement, aspect-fill transform, mask
bounding box → droplet disc, state machine legality and gating.

## Installing on the device

```bash
scp packages/*.deb root@<iphone>:/var/mobile/
ssh root@<iphone>
dpkg -i /var/mobile/com.originliquid.tweak_*_iphoneos-arm64.deb
killall -9 SpringBoard
```

`mobilesubstrate` is not a hard dependency in `control`: palera1n rootless ships ElleKit, which
provides the injection. If nothing loads, check that the injection provider is installed.
