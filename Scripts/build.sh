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

echo "== building companion app =="
( cd app && make THEOS_PACKAGE_SCHEME=rootless ARCHS=arm64 $FINAL_FLAG )

APP_PATH="$BUILD/app/.theos/obj/OriginLiquidEditor.app"
if [ ! -d "$APP_PATH" ]; then
  echo "error: staged app not found at $APP_PATH" >&2
  exit 1
fi

echo "== staging app into tweak layout =="
rm -rf layout/Applications
mkdir -p layout/Applications
cp -a "$APP_PATH" layout/Applications/

echo "== building tweak package =="
if [ "$MODE" = "final" ]; then
  make clean >/dev/null
fi
# Drop previous artifacts so the package revision does not keep incrementing.
rm -rf packages
make package THEOS_PACKAGE_SCHEME=rootless ARCHS=arm64 $FINAL_FLAG

mkdir -p "$SRC/packages"
shopt -s nullglob
for deb in packages/*.deb; do
  cp -f "$deb" "$SRC/packages/"
  echo "package: $(basename "$deb")"
done
