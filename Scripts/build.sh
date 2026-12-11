#!/usr/bin/env bash
# OriginLiquid build driver (WSL / Linux).
#
# Why a staging directory: Theos refuses to build from a path that contains
# spaces, and the project lives inside a Windows workspace whose path does.
# This script mirrors the sources into a space-free directory, builds the
# companion app and the tweak there, stages the .app into the tweak's layout
# and produces ONE rootless package containing both.
#
# Usage:
#   Scripts/build.sh              # debug build
#   Scripts/build.sh final        # FINALPACKAGE=1
#   Scripts/build.sh clean        # clean only
#
# Environment:
#   THEOS          path to Theos (default: $HOME/theos)
#   OL_BUILD_DIR   staging directory (default: $HOME/ol-build)

set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="${OL_BUILD_DIR:-$HOME/ol-build}"
THEOS_DIR="${THEOS:-$HOME/theos}"
MODE="${1:-debug}"

if [ ! -d "$THEOS_DIR" ]; then
  echo "error: Theos not found at $THEOS_DIR" >&2
  exit 1
fi
export THEOS="$THEOS_DIR"

# The version lives in four places (control, OL_VERSION_STRING, both
# Info.plists). 0.2.0 shipped with OL_VERSION_STRING still saying "0.1.0-dev",
# so the diagnostics report lied about which build was running. Fail the build
# instead of shipping that again. Sources may have CRLF endings, hence the
# octal \015 strip rather than a literal carriage return in the script.
cr() { tr -d '\015'; }

CTL_VERSION="$(sed -n 's/^Version:[[:space:]]*//p' "$SRC/control" | head -1 | cr)"
HDR_VERSION="$(sed -n 's/.*OL_VERSION_STRING[[:space:]]*@"\([^"]*\)".*/\1/p' "$SRC/Shared/OLConstants.h" | head -1 | cr)"
APP_VERSION="$(sed -n '/CFBundleShortVersionString/{n;s/.*<string>\(.*\)<\/string>.*/\1/p;}' "$SRC/app/Resources/Info.plist" | head -1 | cr)"
PREFS_VERSION="$(sed -n '/CFBundleShortVersionString/{n;s/.*<string>\(.*\)<\/string>.*/\1/p;}' "$SRC/prefs/Resources/Info.plist" | head -1 | cr)"

for pair in "control:$CTL_VERSION" "OLConstants.h:$HDR_VERSION" \
            "app/Info.plist:$APP_VERSION" "prefs/Info.plist:$PREFS_VERSION"; do
  name="${pair%%:*}"; value="${pair#*:}"
  if [ "$value" != "$CTL_VERSION" ]; then
    echo "error: version mismatch - control says '$CTL_VERSION' but $name says '$value'" >&2
    exit 1
  fi
done
echo "version: $CTL_VERSION (control, OLConstants.h, app, prefs all agree)"

echo "== OriginLiquid build =="
echo "source : $SRC"
echo "staging: $BUILD"
echo "theos  : $THEOS"
echo "mode   : $MODE"
echo

mkdir -p "$BUILD"
rsync -a --delete \
  --exclude '.theos' \
  --exclude 'packages' \
  --exclude '*.deb' \
  --exclude 'Tests/ol_core_tests' \
  "$SRC/" "$BUILD/"

cd "$BUILD"

if [ "$MODE" = "clean" ]; then
  make clean
  ( cd app && make clean ) || true
  exit 0
fi

# Regenerate the embedded shader source from Shaders/*.metal.
python3 Scripts/validate_shaders.py "$BUILD"
python3 Scripts/embed_shaders.py "$BUILD"

FINAL_FLAG=""
if [ "$MODE" = "final" ]; then
  FINAL_FLAG="FINALPACKAGE=1"
fi

echo "== generating app icons =="
python3 Scripts/make_icon.py "$BUILD/app/Resources"

echo "== building companion app =="
( cd app && make THEOS_PACKAGE_SCHEME=rootless ARCHS=arm64 $FINAL_FLAG )

APP_PATH="$BUILD/app/.theos/obj/OriginLiquidEditor.app"
if [ ! -d "$APP_PATH" ]; then
  echo "error: staged app not found at $APP_PATH" >&2
  exit 1
fi

echo "== building preference bundle =="
( cd prefs && make THEOS_PACKAGE_SCHEME=rootless ARCHS=arm64 $FINAL_FLAG )

PREFS_PATH="$BUILD/prefs/.theos/obj/OriginLiquidPrefs.bundle"
if [ ! -d "$PREFS_PATH" ]; then
  echo "error: staged preference bundle not found at $PREFS_PATH" >&2
  exit 1
fi

echo "== staging app + prefs into tweak layout =="
rm -rf layout/Applications layout/Library/PreferenceBundles
mkdir -p layout/Applications layout/Library/PreferenceBundles
cp -a "$APP_PATH" layout/Applications/
cp -a "$PREFS_PATH" layout/Library/PreferenceBundles/

# Maintainer scripts must stay executable inside the package.
chmod 0755 layout/DEBIAN/postinst layout/DEBIAN/prerm layout/DEBIAN/postrm 2>/dev/null || true

echo "== building tweak package =="
if [ "$MODE" = "final" ]; then
  make clean >/dev/null
fi
# Drop previous artifacts so the package revision does not keep incrementing.
rm -rf packages
# Debug builds would otherwise get an auto-incremented `-N` revision from
# package_version.sh, which makes the artifact name change on every build and
# breaks download links. Pin it to the version in `control` instead.
PKG_VERSION="$(sed -n 's/^Version:[[:space:]]*//p' control | head -1)"
make package THEOS_PACKAGE_SCHEME=rootless ARCHS=arm64 PACKAGE_VERSION="$PKG_VERSION" $FINAL_FLAG

mkdir -p "$SRC/packages"
shopt -s nullglob
for deb in packages/*.deb; do
  # When build.sh runs from inside the staging dir (SRC == BUILD) the copy is a
  # no-op that cp reports as an error, so only copy across directories.
  if [ "$(cd "$(dirname "$deb")" && pwd)" != "$(cd "$SRC/packages" && pwd)" ]; then
    cp -f "$deb" "$SRC/packages/"
  fi
  echo "package: $(basename "$deb")"
done
