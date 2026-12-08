#!/bin/bash
# Render a scripted engine scene to a WAV, offline and repeatable.
# usage: tools/render_audio.sh <out.wav> <scene> <style> <engineset 0|1|2> [depth] [extra audio_scene args...]
# Godot's movie writer has no WAV mode, so it writes a tiny AVI and ffmpeg pulls the audio out.
set -e
out="$1"; scene="$2"; style="$3"; set_="$4"; depth="${5:-0.8}"; shift 5 2>/dev/null || shift $#
case "$out" in /*) ;; *) out="$PWD/$out" ;; esac   # we cd to the repo below, so keep the output where the caller meant
tmp="$(mktemp --suffix=.avi)"
cd "$(dirname "$0")/.."
xvfb-run -a -s "-screen 0 160x120x24" godot --rendering-driver opengl3 --resolution 160x120 --path . res://tools/audio_scene.tscn \
  --write-movie "$tmp" --fixed-fps 60 -- --scene="$scene" --style="$style" --engineset="$set_" --depth="$depth" "$@" >/dev/null 2>&1
ffmpeg -y -loglevel error -i "$tmp" -vn -ac 2 "$out"
rm -f "$tmp"
echo "$out"
