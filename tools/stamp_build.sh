#!/bin/bash
# Writes build_id.txt (short git hash + date) so logs and benchmark reports name the exact build. Run before exporting.
cd "$(dirname "$0")/.." || exit 1
echo "$(git rev-parse --short HEAD)-$(date -u +%m%d%H%M)" > build_id.txt
cat build_id.txt
# Keep the Android version name and code in step with config/version (Google Play needs the code to rise every upload).
VER=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
IFS=. read -r V1 V2 V3 <<< "$VER"
sed -i "s/^version\/code=.*/version\/code=$((V1 * 1000000 + V2 * 1000 + V3))/; s/^version\/name=.*/version\/name=\"$VER\"/" export_presets.cfg
# The class that shakes a hand-held controller (tools/pad_motor) goes into the Android project afresh each time, so no build is without it.
if [ -d android/build ]; then
	rm -rf android/build/src/com/paperrally
	cp -r tools/pad_motor/com/paperrally android/build/src/com/
fi
grep -q 'custom_features="pad_motor"' export_presets.cfg || { echo "export_presets.cfg has lost the pad_motor feature"; exit 1; }
