#!/usr/bin/env bash
# Google Play refuses updates whose 64-bit libraries are not lined up for 16 KB memory pages (from 1 February 2027), and no
# released Godot 4.4 is. This builds 4.4.1's own arm64 engine library with NDK r28b, which lines it up, and swaps it into a
# copy of the official Android template. Everything else in the template (Java, 32-bit libraries) stays official.
#
# Needs: git, curl, python3, about 8 GB of free disk and the Godot 4.4.1 export templates. Takes about 20 minutes on 4 cores.
# Writes android_source_16kb.zip next to the official templates; tools/setup_android_build.sh picks it up from there.
set -euo pipefail
WORK="${1:-/tmp/godot-16kb}"
TOOLS="$(cd "$(dirname "$0")" && pwd)"
TEMPLATES="$HOME/.local/share/godot/export_templates/4.4.1.stable"
NDK_VERSION=28.1.13356709
[ -f "$TEMPLATES/android_source.zip" ] || { echo "Install the Godot 4.4.1 export templates first"; exit 1; }
mkdir -p "$WORK/home/ndk"
cd "$WORK"
[ -d android-ndk-r28b ] || { curl -sSfL -o ndk.zip https://dl.google.com/android/repository/android-ndk-r28b-linux.zip; python3 -c "import zipfile, os
z = zipfile.ZipFile('ndk.zip')
for i in z.infolist():
    p = z.extract(i); mode = i.external_attr >> 16
    if mode & 0o170000 == 0o120000:
        target = open(p).read(); os.remove(p); os.symlink(target, p)
    elif mode & 0o777:
        os.chmod(p, mode & 0o777)"; rm ndk.zip; }
ln -sfn "$WORK/android-ndk-r28b" "home/ndk/$NDK_VERSION"
[ -d godot ] || git clone -q --depth 1 --branch 4.4.1-stable https://github.com/godotengine/godot.git godot
python3 -m venv venv && venv/bin/pip install -q scons py7zr
# Frame pacing, as in the official builds. Without it the game's frame timing on the phone would change.
if [ ! -f godot/thirdparty/swappy-frame-pacing/arm64-v8a/libswappy_static.a ]; then
	curl -sSfL -o swappy.7z https://github.com/godotengine/godot-swappy/releases/download/from-source-2025-01-31/godot-swappy.7z
	venv/bin/python -m py7zr x swappy.7z godot/thirdparty/swappy-frame-pacing/
fi
# The two changes NDK r28 needs (from the engine's own 4.4 branch, pull request 110926).
python3 - <<'PY'
def sub(path, old, new):
    s = open(path).read()
    if new not in s:
        assert s.count(old) == 1, (path, old)
        open(path, "w").write(s.replace(old, new))
sub("godot/platform/android/detect.py", 'return "23.2.8568313"', 'return "28.1.13356709"')
sub("godot/platform/android/SCsub",
    'str(env["ANDROID_NDK_ROOT"]) + "/sources/cxx-stl/llvm-libc++/libs/" + lib_arch_dir + "/libc++_shared.so"',
    'str(env["ANDROID_NDK_ROOT"]) + "/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so"')
PY
cd godot
export ANDROID_HOME="$WORK/home"
unset ANDROID_NDK_ROOT ANDROID_NDK_HOME || true
for kind in release debug; do
	"$WORK/venv/bin/scons" -j"$(nproc)" platform=android target=template_$kind arch=arm64 production=yes swappy=yes debug_symbols=no generate_apk=no
	mkdir -p "$WORK/out/$kind/arm64-v8a"
	mv platform/android/java/lib/libs/$kind/arm64-v8a/*.so "$WORK/out/$kind/arm64-v8a/"
done
python3 "$TOOLS/pack_engine_16kb.py" "$TEMPLATES/android_source.zip" "$WORK/out" "$TEMPLATES/android_source_16kb.zip"
