#!/bin/bash
# Installs Godot's Android build template (needed for the Gradle export that Google Play Billing requires).
# The template is about 200 MB and is not kept in git: run this once per checkout.
set -e
cd "$(dirname "$0")/.."
GODOT_VERSION="${GODOT_VERSION:-4.4.1.stable}"
TEMPLATES="$HOME/.local/share/godot/export_templates/$GODOT_VERSION"
# The copy with the 16 KB engine library (tools/build_engine_16kb.sh) wins: Google Play needs it for updates.
ZIP="${ANDROID_SOURCE_ZIP:-$TEMPLATES/android_source_16kb.zip}"
[ -n "${ANDROID_SOURCE_ZIP:-}" ] || [ -f "$ZIP" ] || { ZIP="$TEMPLATES/android_source.zip"; echo "No 16 KB engine: run tools/build_engine_16kb.sh before a release"; }
[ -f "$ZIP" ] || { echo "Missing $ZIP (install the Godot $GODOT_VERSION export templates first)"; exit 1; }
if [ -f android/.build_version ] && [ "$(cat android/.build_version)" = "$GODOT_VERSION" ] && [ -d android/build ] \
	&& [ "$(cat android/.template_zip 2>/dev/null)" = "$(basename "$ZIP")" ]; then
	echo "Android build template $GODOT_VERSION already installed"; exit 0
fi
rm -rf android/build
mkdir -p android/build
unzip -q "$ZIP" -d android/build
echo "$GODOT_VERSION" > android/.build_version
basename "$ZIP" > android/.template_zip
touch android/build/.gdignore
# Google Play Billing 9 and Play's target-API rule need a newer toolchain than Godot 4.4.1's template ships with.
sed -i "s/androidGradlePlugin: '[0-9.]*'/androidGradlePlugin: '8.13.2'/; s/compileSdk         : [0-9]*/compileSdk         : 36/; s/targetSdk          : [0-9]*/targetSdk          : 36/; s/buildTools         : '[0-9.]*'/buildTools         : '35.0.0'/; s/kotlinVersion      : '[0-9.]*'/kotlinVersion      : '2.2.21'/" android/build/config.gradle
# The template insists on JDK 17; a newer JDK builds the same Java 17 code, so the check is switched off.
sed -i 's/if (JavaVersion.current() != versions.javaVersion) {/if (false) {/' android/build/build.gradle
sed -i 's/gradle-8.2-bin.zip/gradle-8.14.3-bin.zip/' android/build/gradle/wrapper/gradle-wrapper.properties
# Apps that target Android 16 no longer get the old Back call Godot 4.4 listens for, so Back would close the game instead of
# pausing it or going up a menu. This switches the old behaviour back on.
sed -i 's/android:appCategory="game"/android:appCategory="game"\n        android:enableOnBackInvokedCallback="false"/' android/build/AndroidManifest.xml
grep -q enableOnBackInvokedCallback android/build/AndroidManifest.xml || { echo "Could not patch the Back setting"; exit 1; }
echo "Installed the Android build template ($GODOT_VERSION)"
