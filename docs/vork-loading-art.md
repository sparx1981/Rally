# Loading-screen art with vork (plan)

[vork](https://github.com/voyager-so/vork) renders 3D and 2D motion graphics from scene code, on a local GPU (Apple Silicon, recent
NVIDIA/AMD on Linux, recent NVIDIA on Windows) or on vork cloud. It cannot run in the cloud container this game is built in (no GPU),
so the renders happen on your machine or on vork cloud; the game side only needs the finished video or image sequence.

Two options to compare, as agreed:

1. **Car showcase loop.** A slow orbit or push-in on a car, lit by a low sun, with paper-style titling. Built from the real cars:
   `godot --headless --path . res://tools/export_cars_gltf.tscn -- --cars=24,4,10,23 --out=/some/folder` writes one `.glb` per car
   (paint as vertex colours, wheels included, glass translucent). vork imports glTF.
2. **Animated title card.** A 2D motion-graphics loop (logo, tagline, cut-paper shapes sliding in, the sponsor strip), no 3D needed.
   Cheapest to run and to ship.

## Paste this into your coding agent (with vork installed)

> Read `vork help`. Make two loading-screen loops for a papercraft rally game, 1920x1080, 6 seconds, seamless loop, 30 fps.
> (A) 3D: import the glTF car in `cars/verbena.glb`, put it on a plain warm-cream card ground, low golden sun, soft shadows, slow
> 40 degree orbit, a shallow depth of field, a hint of dust drifting in the light. Flat paper-like shading, no chrome.
> (B) 2D: the words "Paper Rally" in a heavy rounded sans, cut-paper rectangles in red (#c8553d), mustard (#e8b04a), teal (#2f8a8a)
> and dark brown (#2b2b2b) sliding in and settling, a thin dashed road line animating across the bottom, then holding.
> Render previews, look at the frames and fix them, then render final. Export `loading_a.mp4` and `loading_b.mp4`.

## How it gets into the game

The loading screen (`main.gd::_loading_stage`) is currently a cut-paper sunrise (`ui/loading_hero.png`) with the stage name on top.
A video would play behind the stage name through a `VideoStreamPlayer` (Godot reads Ogg Theora, not mp4, so re-encode with
`ffmpeg -i loading_a.mp4 -c:v libtheora -q:v 6 loading_a.ogv`), or an image sequence can be a looping `AnimatedTexture`/sprite sheet,
which is more robust on Android. Either is a small change once a clip exists. Keep the clip under about 6 MB so the APK stays small.

## Licence note

vork's licence and its bundled libraries should be checked before shipping rendered output commercially (see `LICENSE` and `NOTICE`
in the vork repository); the renders themselves are ours.
