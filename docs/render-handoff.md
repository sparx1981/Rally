# Render handoff (Claude ⇄ ChatGPT)

A short working note so two assistants can improve the look of the game without
overwriting each other. Update it in the same change as the work it describes.

## Ground rules

1. **One builder at a time.** Whoever is building announces it at the top of
   "Current owner" below, finishes, pushes, then hands over.
2. **Separate branches.** Work on your own branch. Only the user merges to `main`,
   after trying the APK on the phone.
3. **The automatic tests are the quality gate.** Before handing over run, from the
   in-game Debug tab: *Compare Low, Medium, High, Ultra* and
   *Stability: forward stages (57)* (and *Reverse variety (57)* if roads or stage
   code changed). A change that adds a FLAG, CRASH, BACKGRND or EXIT result is not
   done.
4. **Do not claim a look is fixed unless it was seen.** Desktop renders are
   software GL and only show composition. Say what is unverified on the phone.
5. **Leave a line in the log** at the bottom when you finish.

## Current owner

Not set. Claude has the post shader and lighting; ChatGPT has cars and level assets.

## For ChatGPT: what Claude implemented on 2026-12-08 (read before you touch anything)

All of it is on `main`. Nothing here has been seen on the phone yet (desktop software-GL renders only), so treat the looks as
unverified. Details and caveats are in the Log at the bottom; this is the short version.

**Settings added** (`scripts/autoload/settings.gd`, in `GRAPHICS_KEYS` and the presets):
- `glow`: bloom around bright lights, Ultra only (own toggle, Off elsewhere).
- `depth_fx`: 0 off, 1 occlusion + haze, 2 also depth of field. Off in every preset; High and above only.

**Post pass** (`shaders/post.gdshader`, driven from `_apply_post` / `_process` in `scripts/main.gd`): gameplay bloom, sharpen,
chromatic fringe at speed, sun glare, per-weather storybook grade palettes (`GRADE_PALETTES`), rain grade, per-camera vignette,
eye adaptation in tunnels and under covered bridges (`Stage.cover_at`).

**Depth effects** (new): `scripts/fx/depth_fx.gd` + `shaders/depth_fx.gdshader`. A full-screen quad on the race camera reads the
depth texture. It checks that depth under the player's car matches the car's real distance and draws nothing if not, and it is
off in bonnet and cockpit views. If you add transparent or particle objects, they draw after it and stay crisp.

**World and road shaders** (small edits to files marked "ask first"): `variation.gdshaderinc` (noise-blended tone and tile-breaking
for `ground.gdshader` and `road.gdshader`, `variation` uniform, off on Low, dev flag `--novar`); damp-road darkening in
`road.gdshader`; snow glints in `ground.gdshader` when `winter` > 0.5.

**Files in your area that Claude touched (small, please review):**
- `scripts/car/car.gd`: lamp light wash on the road (`_wash_tail`, `_wash_head`, `_wash_wet`), brake swell in `_update_rear_lamps`,
  `_apply_halos` visibility. `scripts/fx/light_halo.gd` gained a static `road_wash()`.
- `scripts/race/race.gd`: bonnet excluded from the screen rain lens, `_apply_near_fade` fixed for particle meshes, `DepthFx` created
  after the camera.
- `scripts/world/stage.gd`: the sponsor arch LED strip now has a real `OmniLight3D` so cars under it are lit.
- `scripts/autotest.gd`: Cost breakdown has new lines "no screen glow (bloom)" and the two DEPTH EFFECTS lines.

**Dev tools added:** Settings > Debug > "Depth texture check (developer)"; flags `--lamptest`, `--glow=`, `--depthfx=`, `--depthdesktop` (desktop
software GL has a different depth mapping), `--nopost` (hide the post pass), `--novar`.

**Open items (needs the phone):** the Depth texture check result; whether the depth self-check passes on the Adreno; cost of glow and
depth effects (run Cost breakdown); the look of everything above. Next in the suggested order: wet-road reflection, cloud shadows on
the ground, headlight volumes. Anything needing new car or building geometry stays with you.

## File ownership (to avoid merge conflicts)

| Area | Files | Owner |
| --- | --- | --- |
| Full-screen post pass | `shaders/post.gdshader`, `_apply_post` / `_process` post parameters in `scripts/main.gd` | Claude |
| Fog, sun, sky, cloud and shadow settings | lighting and fog code in `scripts/world/stage.gd`, `shaders/sky.gdshader`, `shaders/mist.gdshader` | Claude |
| New shader files for screen or world effects | new files in `shaders/` | Claude |
| Car bodies, glass, cockpit props | `car_model.gd`, `coachwork.gd`, `car.gd`, `shaders/vehicle_glass.gdshader` | ChatGPT |
| Buildings, scenery pieces, roadside props | `pieces.gd`, `rx_props.gd`, `paper_kit.gd` | ChatGPT |
| Shared paper / road materials | `shaders/paper.gdshader`, `shaders/road.gdshader` | ask first, small edits only |
| Settings presets and tests | `scripts/autoload/settings.gd`, `scripts/autotest.gd` | ask first |

If you must touch a file you do not own, keep the edit small and say so in the log.

## Engine limits (do not plan around features that do not exist)

- Godot **4.4.1**, **GL Compatibility** renderer (OpenGL ES 3), Android landscape.
  Test phone: Galaxy SM-S948B, Adreno 840, 3120×1440 at 120 Hz.
- Not available in Compatibility: built-in SSAO, SSR, SDFGI, volumetric fog, TAA,
  depth-prepass effects, compute shaders. Anything like these has to be faked with
  a custom spatial or canvas shader.
- **Render resolution is locked at 100 %.** Lower scales (Ultra at 60 %) made the
  phone drop to a black screen. Automatic resolution was removed for the same reason.
  `Settings.scale_override` exists for the test suites only.
- GDScript warnings are errors. Lambdas capture by value.
- Keep Low cheap. Per-tap loops in the post shader must be gated by the preset
  (`Settings.fx_level()`).

## What the post shader already does (`shaders/post.gdshader`)

Before proposing a "new" screen effect check this list. Most of the cheap ones exist.

| Effect | Uniforms | Where it is switched on |
| --- | --- | --- |
| Tilt-shift blur | `taps`, `focus_y`, `band`, `ramp`, `max_blur_px` | preset / camera |
| Exposure, tint, contrast, saturation, green pull | `exposure`, `tint`, `contrast`, `saturation`, `green_pull` | weather table in `_apply_post` |
| Storybook split-tone grade | `grade_shadow`, `grade_shadow_amt`, `grade_high`, `grade_high_amt`, `grade_sky_cool`, `grade_sky_height` | `_apply_post`: shadow 0.35, highlight 0.6, sky-cool 0.7 (× 0.4 for snow and night; sky-cool only in low, bonnet and cockpit views) |
| Vignette with colour | `vignette`, `vig_color` | weather table |
| Film grain | grain uniform | preset |
| Shadow tint / highlight roll-off | `shadow_tint`, `highlight_roll` | weather table |
| Heat shimmer, hot-disc heat, road haze | `shimmer`, `disc_heat`, `road_haze` | weather / vehicles |
| Light shafts (sunset only, chase cameras) | `god`, `sun_uv` (16-tap radial) | High and above, computed in `_process` |
| Radial speed blur | `speed_blur` (4 taps) | High and above, with the Speed FX setting |
| Bloom (3 rings × 10 taps) | `bloom` | currently only loading-screen art |

Things **not** present yet (the first three exist now as the opt-in Depth effects, see the log): depth-based screen-space ambient occlusion, depth
aerial perspective in the post pass (fog is the engine's), depth-of-field driven
by depth rather than screen row, lens dirt/flare, a bloom pass for gameplay,
wet-road reflection, cloud shadows on the ground, headlight volumes (the
`beam_cone` shader is a cone mesh only).

## Proposal and mock-ups

The 13-technique rendering proposal, with before/after wipes made from real game
frames: <https://claude.ai/artifact/HgtRVj5iYaR6hEdJPGCTGr>

Earlier roadmap and research docs: `docs/visual-roadmap.md`,
`docs/research-graphics-round2.md`, `docs/research-visuals-performance.md`,
`docs/mockups/`.

Mock-up tooling (dev only): `--depthpass` saves `<shot>_depth.png` beside a
screenshot using `tools/lab/depth_view.gdshader` (red = coarse, green = fine of
`log(1+metres)/log(1+1500)`).

## Suggested order for the render work

1. Wire existing pieces to the right presets (bloom for bright lights and the sun
   on High/Ultra, grade strength per weather).
2. Depth-based aerial perspective and ambient occlusion in a new post pass
   (needs the depth texture; check it is available in Compatibility on the phone
   before building on it).
3. Wet-road reflection, cloud shadows and headlight volumes.
4. Anything that needs new car or building geometry belongs to the asset owner.

## Log

Newest first. Date, who, branch, what changed, tests run, what is unverified.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · (1) **Jolt on hard landings and hits** (all presets; the fringe is High and above):
  `ChaseCamera.punch` widens the lens briefly (less in bonnet and cockpit); `Race.jolt` drives a short vignette boost and colour
  fringe in `Main._process` (`_jolt`, dev flag `--jolt` holds it for a render). The landing dust ring, camera kick, sound and haptics
  already existed. (2) **Brake-disc light spill, Ultra only**: one orange `OmniLight3D` on the player car, no shadows, lights the
  arches and road beside the car after hard braking (the disc glow, bloom and post heat shimmer already existed). Both seen on
  desktop in forced renders (`--jolt`, `--heat`); unverified on the phone. (3) Wrote `docs/render-techniques-review.md`: what the
  game already does and a ranked list of what could be added.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · Three small world touches. (1) **Night sky** (`sky.gdshader`, all presets, night only):
  stars a little brighter, a soft halo round the paper moon, and a shooting star in about half of every 11-second cycle (0.8 s
  streak, placed 10 to 35 degrees above the horizon so low, bonnet and cockpit views can see it; the high chase views look down at
  the ground and never see it). Seen in a forced desktop render; the real timing is unverified. (2) **Raindrop rings on puddles,
  Ultra only** (`rings` uniform in `road.gdshader`, set in `Stage.apply_settings`): expanding rings in puddle patches within about
  38 m of the camera, two grid layers, no texture reads. (3) **Wind gusts roll across the land** (`sway` block in `paper.gdshader`,
  a file marked ask-first; small edit): a slow wave travelling downwind adds to each plant's own wobble, so gusts sweep through
  trees, bushes and tufts in turn. Plant sway and wheel spray already existed. Unverified on the phone.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · **Wet-road lamp streaks, Ultra only.** In `road.gdshader` (`streak` uniform, set in
  `Stage._update_wet_reflections` when the preset is `ultra`) the lamp reflections on a wet night road stretch into long narrow
  streaks toward the viewer instead of round blobs, strongest at low camera angles (so the low chase, bonnet and cockpit views;
  barely visible from the high chase). Same 8-lamp loop, no new taps of textures. Dev flag `--lamptest` invents eight lamps around
  the car so the effect can be seen on stages without street lamps. Headlight beam cones (`beam_cone.gdshader`) and tail-lamp
  streaks already existed, so were not redone. Seen on desktop only; unverified on the phone, and the look needs a stage with real lamps.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · **Depth effects (opt-in, off in every preset)**: Settings > Graphics >
  "Depth effects (experimental)" (High and Ultra only): "Shading + haze" = screen-space ambient occlusion (8 taps) and aerial
  haze toward the fog colour; "Shading, haze + focus" adds depth-of-field around the car (replaces the screen-row tilt-shift taps).
  Files: `scripts/fx/depth_fx.gd` (`DepthFx`, a full-screen quad on the race camera, priority -127 so particles/glass stay crisp),
  `shaders/depth_fx.gdshader`. **Safety**: the shader checks that the depth under the player's car matches the car's real
  distance; if not (depth texture differs on a device) it draws nothing. Off in bonnet and cockpit. Cost lines added to the Cost
  breakdown test. Desktop software-GL returns a depth texture that is not the documented one (about `near/z - 0.0047`), so the
  desktop dev flag `--depthdesktop` selects that mapping for renders; without it the effect self-disables on desktop. Dev flag
  `--nopost` hides the post pass (for reading raw values). Unverified on the phone: whether the self-check passes on the Adreno
  (run Settings > Debug > Depth texture check, then try the setting), the look, and the cost.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · **Per-weather colour identity**: `GRADE_PALETTES` in `scripts/main.gd`
  gives each stage weather id (dry_golden, dry_noon, rain_mist, rain_overcast, snow_bright, snow_ice; dry_day uses the
  default) its own shadow lean and highlight warmth in the storybook grade (`grade_shadow`, `grade_high`); amounts
  unchanged. Seen on desktop for snow_ice and rain_mist only. Everything else small that is left needs the depth texture
  (ambient occlusion, aerial perspective, depth of field): waiting on the Depth texture check result from the phone.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · (1) **Sun glare** (`post.gdshader` `glare`, `glare_uv`; set in
  `Main._process`): a soft warm halo around the sun when it is on screen and below 38 degrees altitude, any camera
  (weaker in bonnet/cockpit), not in rain; only drawn where the picture at the sun's position is itself bright, so
  trees and hills cut it off. Needs Ultra with Glow on. (2) **Snow glints** (`snow_glint` in `variation.gdshaderinc`,
  used by `ground.gdshader` when `winter` > 0.5, Medium and above): tiny twinkling sparkles on up-facing snow within about 55 m.
  Landing dust and the wet headlight streak were already covered (`Race._shockwave`, the lamp wash), so not redone.
  Desktop: glare is faint in my renders (sun at the frame corner behind the HUD); glints are subtle. Unverified on the phone.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · (1) **Eye adaptation**: `Stage.cover_at(station)` (tunnel 1.0,
  covered bridge 1.0, sponsor arch up to 0.4) drives `_eye` in `Main._process`, which multiplies the post
  `exposure` (`_base_exposure` x `_eye`; up to +16 % under cover, easing at 0.7/s, Medium and above), so entering
  cover is briefly dark and leaving it briefly bright. (2) **Dawn glow**: rendered dawn with glow on and off, no
  outlines, glow subtle. (3) **Damp road**: `road.gdshader` darkens 13 % and enriches colour 14 % as `wet`
  rises (smoothstep 0 to 0.8), under the existing puddles and sheen, so rain building up reads gradually.
  Desktop only: the eye adaptation was not seen in a render (needs a tunnel or covered bridge); check on the phone.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · Two post-shader touches, High and Ultra only: `sharpen`
  (4-tap unsharp mask, only inside the in-focus band, so the tilt-shift blur is untouched) and `chroma`
  (faint colour fringing toward the screen edges, scaled by the speed-blur amount, so only at speed).
  Plus a UI fix: the Customise drawer (`DRAWER_W` 640, grows back onto the screen) no longer runs off the
  right edge on the Conditions tab. Desktop checked for shader errors only; the look is unverified on the phone.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · **Noise-blended variation for ground and road**
  (`shaders/variation.gdshaderinc`, used by `ground.gdshader` and `road.gdshader`; `variation`
  uniform set in `Stage.apply_settings`, off on Low; dev flag `--novar`): the paper grain is shown
  straight and rotated 41 degrees, mixed by a slow noise so no tile repeat shows, and large soft
  patches shift tone and warmth (about 20 to 80 m across). No new art files. Effect is subtle by
  design; desktop before/after looked right, not yet seen on the phone. Also fixed a script error in
  `Race._apply_near_fade` (particle meshes that are `ArrayMesh` have no `material`), which logged an
  error at race start on some stages.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · Three small grade/light wins in `_apply_post`
  (`scripts/main.gd`) and `car.gd`: (1) rain gets an overcast grade (deeper teal shadows 0.5, warm
  highlights halved, cooler sky); the night check now reads the stage's real lighting mode instead of
  the raw setting, so stages that default to night are softened too; (2) lamp light bleeds over the
  road behind and ahead of the car at night and in rain (`LightHalo.road_wash`, tail wash swells
  under braking; stronger when wet); (3) bonnet and cockpit views take less vignette (+0.02 vs +0.06).
  Viewed on desktop at night in rain only; unverified on the phone.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · Dev-only **Depth texture check** button in
  Settings > Debug (`scripts/fx/depth_check.gd`, `shaders/depth_check.gdshader`): renders two walls at 10 m
  and 40 m in a sub-viewport and reports the raw depth values the shader sees. Run it on the phone and
  paste the result; nothing depth-based (fog, ambient occlusion, depth of field) should be built until it
  says PASS. On the desktop software renderer it reports FAIL with near-identical values, so the desktop
  result is not trustworthy either way; the phone result is the one that counts. Also: sponsor-arch LED
  strip now has a real light so cars under it are lit (unverified: arch not captured in a render);
  bonnet view no longer shows the screen-space rain lens.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · **Glow (gameplay bloom), Ultra only.** New
  `glow` setting (on in the Ultra preset, Off elsewhere, own toggle under Surface relief) drives
  `bloom` in `post.gdshader` (`bloom_peak`, `bloom_rings`, `bloom_n`: 2 rings x 8 taps, only light
  brighter than the pixel it spills onto). Off in full daylight, because the ground is already
  near white and glow just outlines dark objects there. Added "no screen glow (bloom)" to the
  Cost breakdown test. Checked on desktop software-GL at dusk, night and day; the effect is subtle
  (headlights, brake lights, sparks). Unverified on the phone: cost on Adreno (run Cost breakdown and
  compare the "no screen glow" line), and look at dawn.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · Created this note after merging
  `main`. No rendering changes yet.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · **Catch-up log for ChatGPT (everything since the glow entry; all
  desktop-render checked only, none verified on the phone yet).**
  - *Depth effects* (`shaders/depth_fx.gdshader`, `scripts/fx/depth_fx.gd`): ambient occlusion (8 taps), aerial haze, depth of
    field variant; opt-in (`depth_fx` setting is 0 in every preset) and self-checking: if the depth texture does not match the
    car's real distance the pass draws nothing. Waiting on the phone's Settings > Debug > Depth texture check.
  - *Lamp streaks, rain rings, wind gusts, shooting stars, jolt, disc light* (`road.gdshader`, `paper.gdshader`, `sky.gdshader`,
    `race.gd`, `chase_camera.gd`, `car.gd`): lamp reflection streaks and raindrop rings on the road, rolling gust waves in the
    foliage, brighter stars/moon halo/meteors, landing/impact FOV punch + vignette/chroma pulse, a soft red OmniLight under the
    car when braking at night (Ultra, player only).
  - *Wet-road screen reflection* (`road.gdshader` `//DEFINES` + `#ifdef SSR`, variant built in `stage.gd::_road_shader()`):
    mirrored-projection screen-texture reflection, Ultra and rain only, masked by puddles and wetness.
  - *Car-pushed foliage*: global shader uniform `car_push` (vec4 xz, strength, radius) declared in `project.godot`
    `[shader_globals]`, set each frame in `race.gd`, bends grass/plants in `paper.gdshader` (Fx level 1+).
  - *Car paint sheen* (dev flag `--carpaint=<0..3>`, `paper.gdshader` `car_paint`): stylised sky/horizon/sun reflection on car
    bodies, off by default. Mock-ups in `docs/mockups/car-paint-sheen-*.png`.
  - *Sponsor boards with real artwork* — **touches `scripts/paper/pieces.gd`, which you own; please keep this when you merge.**
    `Pieces.banner()` and `Pieces.billboard()` now check `SPONSOR_ART` (REPOSHELF.CO.UK, PLASMORA, MARBLIX). Those sponsors get a
    cream card with a printed texture quad (`out["decals"]`, drawn by `Scenery._make_decals`) instead of a colour card + text
    labels; the other sponsors are unchanged. Artwork: `assets/sponsors/*_billboard.png` (1024x512) and `*_banner.png` (1024x256),
    generated from `docs/mockups/sponsors/boards.py` (SVG, Inter font) with the **official Google Play badge**
    (`docs/mockups/sponsors/google-play-badge.png`, unmodified) on Plasmora and Marblix. Textures are VRAM compressed with
    mipmaps. Dev check: `--boardtest` (puts every variant beside the start line) and `res://tools/sponsor_preview.tscn`.
    The small rallycross barrier boards (`_sponsor_board` in `stage.gd`) still print text only.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · **Car paint clear coat fixed and switched on for Ultra.** The sheen block in
  `paper.gdshader` tested `rim < 0.5`, but the exterior car material is the one with `rim = 1`, so the sheen never applied to
  any car (that is why the first mock-ups looked identical to flat paper). It now tests `rim > 0.5` (the cockpit copy, rim 0.3,
  stays flat). Strength 1.0 on Ultra, 0 elsewhere, `--carpaint=<n>` overrides. Strength 3 washes bodies out to white; 0.4 to 1.0 is
  the useful range. Sheet: `docs/mockups/car-paint-sheen-v3-strengths.png`. Only cars whose meshes carry the coachwork mask
  (`Builder.mesh(true)`, UV2.x = 1) get it. Cost is a handful of ALU ops on car pixels only. Unverified on the phone.

- 2026-12-08 · Claude · `ccr-5fc0d721-ai4rui` · **Four render gaps from the roadmap, plus a gloss setting.** All Ultra/High only, all checked
  on desktop software-GL renders only (none seen on the phone).
  - *Settings added* (`settings.gd`, in `GRAPHICS_KEYS` and the presets, UI in `main.gd` > Graphics): `car_gloss` (0 / 0.5 / 1, Ultra 1),
    `film_look` (High, Ultra), `ink_lines` (off everywhere, experimental), `edge_sheen` (Ultra). Dev flags: `--carpaint=<n>`,
    `--filmlook=0|1`, `--ink=0|1`, `--edgesheen=0|1`, `--nowarm`. Autotest cost list has a line for each.
  - *Shader warm-up* (`scripts/fx/shader_warmup.gd`, called in `main.gd::_start_race` after `_apply_post`): draws a tiny quad for each
    lazily used effect shader (puffs, rain, tyre marks, wake, windscreen crack and weather, glass, beam cone, track write, water, mist,
    contact shadow) for 3 frames behind the loading screen, so the Compatibility renderer compiles them before the race. Skipped
    headless. Needs a phone to measure whether the first crash/puff hitch is gone.
  - *Film curve + colour look* (`post.gdshader`: `film`, `lut_a`, `lut_b`, `lut_mix`, `lut_amt`; `main.gd::_apply_look`): a soft toe,
    per-channel shoulder and a 16x16x16 lookup table per weather and light (`assets/luts/{day,golden,night,rain,snow}.png`, generated by
    `tools/make_luts.py`, easy to retune), crossfaded over 1.6 s when the look changes. Strength 0.6, film 0.5. Sheet:
    `docs/mockups/film-look-before-after.png`.
  - *Ink outlines and card layer shadows* (`depth_fx.gdshader` `FX_INK` define, `depth_fx.gd`): an outline on the nearer card where it
    overlaps a farther one (fades out by 80 m) and a short crisp shadow cast toward the light's screen direction. It uses the same depth
    self-check as the other depth effects, so it draws nothing if the phone's depth texture is not what we expect. On the desktop
    `--depthdesktop` mapping a far horizon line also gets inked; that is the non-standard depth mapping, not expected on the phone.
  - *Paper edge sheen* (`paper.gdshader` `edge_sheen`): a pale glint on bevels and cut edges that face the sun, faded out beyond 55 m.
    Honest note: it is subtle and only readable close up, because the card edges are thin.
  - *Lit rain and snow in headlight beams*: new global shader uniforms `beam_o` / `beam_d` (`project.godot`), pushed from
    `Car.push_beam_globals()` each frame (Fx 2+). `rain.gdshader` is updated and snow is now `shaders/snow.gdshader` (was a
    StandardMaterial3D billboard); drops and flakes inside a wide soft cone in front of the lamps glow warm, and rain and snow are dimmed
    at dusk and night (`Stage._air_dim()`) so the lit ones stand out. The dimming applies on every preset.
  - *Phone feedback round (2026-12-08)*:
    - Sponsor boards: `Paper Rally` and `Polyform Studio` now have printed billboard + banner art (`assets/sponsors/paperrally_*`, `polyform_*`; the
      Paper Rally art uses renders of the real cars made with `tools/car_render.gd`, the Polyform art is a house drawn as CAD lines fading to a render).
      Tyre-wall, armco and fence sponsor plates (`Stage._sponsor_board`) now lay the sponsor's banner art on the card (`Scenery.decal_material`) instead
      of Label3D text. Mock-up source: `docs/mockups/sponsors/boards.py` (+ `cars/*.png`).
    - Brake-disc heat haze: sized from the wheel's apparent size on screen (`post.gdshader` `disc_r`) and faded out when the wheels are small (chase
      cameras), so it no longer shimmers over the whole car. Disc glow: cools in about 3 s (was about 12 s) and is roughly half as bright.
    - Environmental dust (`Motes`, `Stage._make_ambient`): quads shrunk from 16 cm to 4.5 cm (and fewer), wheel debris cubes from 7.5 cm to 3 cm.
    - Cockpit steering wheel eases toward the steering input (`_wheel_vis`) instead of snapping.
    - Audio settings: `pop_vol` (exhaust pop, default 0) and `road_vol`. Tyre-on-surface noise is now layered per surface (`Sfx.LAYER_LEVEL`: wet, snow,
      cobble, tarmac, dirt, grass, sand, ice, bridge planks) from each wheel's surface in `Race._feedback`; the recorded gravel loop is unchanged.
      The new loops are synthesised (not recorded): first-pass sounds that need an ear test on the phone.
    - `supersample` setting (Graphics tab, only shown when the GPU is a PC-class one, so never on phone GPUs) renders at 1.25x to 2x and scales down.
  - *Depth effects on Ultra* (`Settings.PRESETS.ultra.depth_fx = 1`: contact shading + haze; focus blur stays a manual option). The depth self-check
    still switches it off by itself on a device whose depth texture is wrong. Saved settings carry `preset_rev`; anyone on a plain preset (not Custom)
    moves to that preset's new values once. New `popup_vol` setting (default 0) silences the scenery unfold "flap" sound (`Sfx.flap`); a slider is in
    Audio settings. Exhaust pop (`pop_vol`) stays at 0 until better sounds exist.

## New loading art: Strega B on Ultra (2026-12-08)
`ui/boot.png` (with the baked "Paper Rally" title) and `ui/loading_hero.png` (stage loading, car pushed right so the stage name has room) are
1920x1080 renders of the current Strega B at the Ultra preset (depth effects, ink outlines, film grade, bloom, relief, clear coat). Recipe (desktop
software GL, about 3 minutes each; `--camera=0` matters, the default camera is the cockpit view, which hides the car's body):

    xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --resolution 1920x1080 --path . -- \
      --shot=/tmp/out.png --view=race --mode=0 --preset=ultra --depthdesktop --stage=6 --time=1 --nohud --car=4 --at=330 --camera=0 \
      --hero --heroyaw=-50 --carturn=-0.9 --herodist=8.0 --heroh=1.0 --heroaim=1.2 --herofov=34 --herobloom=0.3 --herocut=0.9 \
      [--herotitle for boot.png]  [--heroshift=1.3 for loading_hero.png]  [--heroanchors prints wheel positions in art pixels]

`HeroFx.LAYOUTS` holds the pixel positions (wheels, lamps, windscreen, dust, beam) for each of the two pictures; the boot screen also lists the
Ultra graphics as tags (`Main._boot_features`). `hero_sky.gdshader` now drifts only the strip of sky above the dunes.
