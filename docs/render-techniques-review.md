# Rendering techniques review (2026-12-08, Claude)

What the game already does, and what it could still add. Everything is bound by the engine limits in
`docs/render-handoff.md` (Godot 4.4.1 GL Compatibility, Android, no SSAO/SSR/TAA/compute). "Seen" means a desktop software-GL
render; nothing here has been confirmed on the phone unless it says so.

## Already in the game

**Lighting and shadows**
- Wrap-lit "paper" diffuse model with shadows that leak the world's colour instead of going black (`paper.gdshader`, `ground.gdshader`).
- Directional sun with 1 or 2 shadow cascades by preset, shadow distance 48 to 75 m; moon and dusk key light; lightning flashes.
- Real spot lights for headlamps (shadow casting only at night, off in rain) and a real omni light for the sponsor arch; contact shadow blobs under cars and props.
- Lamp light wash painted on the road, brake-light swell, brake-disc glow with an Ultra light spill.

**Atmosphere**
- Procedural cut-paper sky with three cloud decks, sun/moon discs, halo, stars, shooting stars, light shafts, rainbow, storm deck.
- Engine fog plus mist sheets in valleys; drifting cloud shadows on the ground (`ground.gdshader`).
- Per-weather colour palettes, time-of-day journey (dawn to night), eye adaptation in tunnels, sun glare.
- Optional depth effects: ambient occlusion, aerial haze, depth of field (opt-in, self-checking).

**Surfaces**
- Noise-blended ground and road variation (breaks tiling), fibre grain, tarmac and gravel relief, cobbles, ruts.
- Deformable snow and dirt tracks written into a track map (`track_write`, `track_depth`), skid marks, tyre marks.
- Wet road: damp darkening, puddles, sheen, lamp and tail-lamp reflections, Ultra streaks and raindrop rings.
- Snow glints, water with swells and a path-based wake, vehicle glass shader (reflections, cracks, frost, rain, wipers, dust).

**Post pass (one full-screen shader)**
- Tilt-shift blur, grade (split-tone, saturation, contrast, tint), vignette, grain, radial speed blur, bloom/glow (Ultra), sharpen, chromatic fringe, hot-disc heat, jolt pulse on hard hits.

**Motion and life**
- Plant sway with rolling gusts, flags and cloth flutter, birds, butterflies, helicopters, leaf litter, motes, volumetric paper puffs for dust, smoke, spray, snow.
- Camera: speed FOV, shake, roll, dolly-zoom on jumps, lens punch on landings.

**Performance machinery**
- Presets low to ultra, MultiMesh scenery, visibility ranges, chunk streaming, density and draw distance scaling, automatic test suites with cost breakdown.

## What we could add (ranked)

Effort is for me; cost is on the phone GPU; risk is the chance it does not work or looks wrong on the Adreno.

| # | Technique | Gain | Cost | Risk | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | **Cheap screen-space reflection on wet road**: sample the already drawn screen mirrored around the road plane, fade by puddle mask and fresnel | High (rain looks "real") | Low to medium | Medium | Needs the screen texture in the road shader, which moves the road into the later pass; check with the Debug depth test first. Ultra only |
| 2 | **Planar reflection via a second camera** (SubViewport at half size, cars and sky only) | Very high on puddles and glass | High (second scene pass) | High | Only if 1 is not enough; Ultra only, maybe cars only |
| 3 | **Interactive foliage**: grass and bushes bend away as the car passes (car position as a shader uniform) | Medium | Very low | Low | Lives in `paper.gdshader` (ask first) |
| 4 | **Edge anti-aliasing in post** (luma-edge blur, FXAA-lite) for Low and Medium where MSAA is off or 2x | Medium (jagged edges) | Low | Low | Frees MSAA cost on Ultra; replaces nothing today |
| 5 | **Colour LUT grading**: one small texture per weather and time of day instead of parameters | Medium (art direction) | Very low | Low | Needs authored LUTs; could generate from current grade |
| 6 | **Shore foam and water depth tint** using the depth texture | Medium on coastal stages | Low | Medium | Depends on the depth check passing on the phone |
| 7 | **Headlight projector cookie** (textured beam with a cutoff line) | Medium at night | Low | Medium | Spot light projector support in Compatibility needs checking |
| 8 | **Wheel motion blur discs** at speed (cheap fake of rotating wheels) | Small to medium | Very low | Low | Car files belong to ChatGPT |
| 9 | **Baked vertex ambient occlusion** on buildings and props | Medium | Zero at runtime | Low | Asset side, ChatGPT |
| 10 | **Lens flare ghosts** to go with the sun glare | Small | Low | Low | Easy to overdo; Ultra only |
| 11 | **Light probes by region**: tint ambient from the stage region (forest green, desert warm) | Small to medium | Very low | Low | Mostly there via palettes |
| 12 | **Rain streak refraction on the screen** (drops warping the picture near the camera) | Medium in rain | Medium | Medium | Windscreen already has it; this is for chase views |

Not worth it on this engine: real SSAO/SSR/TAA (not available), volumetric fog (compute), full GI, ray tracing, per-pixel motion blur
(no velocity buffer), GPU particle compute.

## Suggested next steps

1. Run **Depth texture check** and try **Depth effects** on the phone. Items 1, 6 and parts of the existing depth effects depend on it.
2. Do 3 (interactive foliage) and 4 (post anti-aliasing): cheap, safe, visible.
3. Prototype 1 on desktop and phone, Ultra only; only go to 2 if 1 is not convincing.
