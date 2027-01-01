#!/usr/bin/env bash
# Builds the signed release bundle (.aab) for Google Play.
# Needs: GODOT (path to the Godot 4.4.1 binary), and the upload key in these variables (never commit them):
#   GODOT_ANDROID_KEYSTORE_RELEASE_PATH, GODOT_ANDROID_KEYSTORE_RELEASE_USER, GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
# Run tools/setup_android_build.sh and tools/stamp_build.sh first. Output: build/PaperRally-<version>.aab
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GODOT:?set GODOT to the Godot binary}"
: "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:?set the upload keystore path}"
: "${GODOT_ANDROID_KEYSTORE_RELEASE_USER:?set the key alias}"
: "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:?set the key password}"
ver=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
out="build/PaperRally-${ver}.aab"
cp export_presets.cfg "$PWD/build/export_presets.bak"
trap 'cp build/export_presets.bak export_presets.cfg' EXIT
sed -i 's#gradle_build/export_format=0#gradle_build/export_format=1#' export_presets.cfg
for i in 1 2 3 4 5 6; do   # Maven Central sometimes answers 429: just retry
  "$GODOT" --headless --export-release Android "$out" && [ -s "$out" ] && break
  sleep 40
done
[ -s "$out" ] || { echo "Export failed"; exit 1; }
# Play refuses updates whose 64-bit libraries are not lined up for 16 KB pages, and the stock Godot 4.4.1 ones are not.
python3 tools/check_16kb.py "$out" || { mv "$out" "$out.not-16kb"; exit 1; }
echo "Built $out"
