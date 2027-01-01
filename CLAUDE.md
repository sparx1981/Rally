# Paper Rally: rules for anyone working on this game

This file is read automatically by Claude Code. `AGENTS.md` holds the same rules for other assistants (ChatGPT/Codex).
Keep the two in step: change both, or neither.

## 1. The game in one paragraph

Landscape Android rally game, Godot **4.4.1**, **GL Compatibility** renderer, GDScript only. Everything is built from
code at run time (paper cards, cars, stages); there are almost no imported meshes. Target phone: Samsung SM-S948B
(Adreno 840, 120 Hz). Any change must keep that phone smooth on its chosen preset.

## 2. Where things live

| Area | Files |
|---|---|
| Boot, starting a race, title, pause, colour grading (`class App`) | `scripts/main.gd` |
| Menu pages: events, stages and championships / settings / results | `scripts/menu/event_pages.gd` / `settings_pages.gd` / `results_pages.gd` |
| Menu building pieces (buttons, option rows, controller focus) | `scripts/menu/menu_parts.gd` |
| Benchmark page and runner / development screenshots and circuit measurements | `scripts/menu/benchmark_pages.gd` / `dev_shots.gd`, `dev_rallycross.gd` |
| Benchmark catalogue, scenarios, reports | `scripts/autotest.gd` |
| Settings, presets, test switches | `scripts/autoload/settings.gd` |
| Car choice page / card row for stages and series | `scripts/ui/car_page.gd` (its pictures: `tools/car_page_art.gd`; run it again with `THUMBS=1` after changing how a car looks) / `scripts/ui/menu_cards.gd` |
| Race flow, cameras, HUD hookup | `scripts/race/` (`race.gd`, `chase_camera.gd`) |
| Sound: effects and tyres / engines (which car has which) / rivals / every loop that changes loudness | `scripts/autoload/sfx.gd` / `scripts/audio/engines.gd`, `engine_voice.gd` / `rival_engines.gd` / `loop_player.gd` |
| What a controller or phone feels: road and blows / how it reaches a Razer Kishi (`docs/controller-feedback.md`) | `scripts/race/road_feel.gd`, `scripts/autoload/haptics.gd` / `scripts/autoload/pad_feel.gd`, `tools/pad_motor/` |
| Cars: physics and lights / body and cockpit build | `scripts/car/car.gd` / `scripts/car/car_model.gd`, `interior.gd` |
| Stage: build order, materials, sky, lights, per-frame update | `scripts/world/stage.gd` |
| Stage builders, one per subject | `scripts/world/stage_road.gd`, `stage_banks.gd` (snow and sand), `stage_barriers.gd`, `stage_bridges.gd`, `stage_tunnels.gd`, `stage_coast.gd`, `stage_roadside.gd` (arches, gantries, stands, service park), `stage_weather.gd`, `stage_debris.gd` |
| Pop-up scenery and props | `scripts/world/scenery.gd`, `scripts/world/rx_props.gd` (rallycross/stadium) |
| Data: cars, stages, circuits | `scripts/data/catalog.gd`, `scripts/data/rallycross.gd` |
| Dev probes (not shipped in play) | `tools/` (`perf_probe`, `draw_probe`, `promo_capture`, `cockpit_render`, ...) |
| Notes and plans | `docs/` |

Read only the part of a big file you need (search first, then read a line range).

The menu and stage files above are helpers owned by `App` and `Stage`: each is a small object that keeps a reference to its owner
(`app` or `stage`) and is reached through a field on it (`stage.edge_banks.bank_surface(...)`, `events._stage_carousel(...)`). Put new code
in the helper it belongs to and keep state there unless several helpers need it. Do not grow `main.gd` or `stage.gd` again.

## 3. Code rules (Godot warnings are treated as errors)

- Give every variable a type or `:=` with a typed value. Type loop variables over untyped arrays (`for c: Node in ...`).
- No integer division with `/` on ints (use `float()` or `int(x / y)` deliberately). Do not shadow Node properties or
  parent-class methods (`name`, `position`, `_arg_str` in main.gd, ...).
- After any script change run `godot --headless --import` and make sure there is no `SCRIPT ERROR` / `Parse Error`.
- Comments explain *why* in plain words. No dead code: delete it rather than comment it out.
- Never change `volume_db` on a playing sound and never use 3D sound players: both can crash Godot 4.4. Use `LoopPlayer` and set `loud`.
- New per-frame work must be cheap: no allocations or tree searches in `_process`; throttle with a timer when possible.
- Read developer command-line switches through `DevArgs` (never `OS.get_cmdline_user_args()` in `scripts/`): it ignores them in
  release builds, because some unlock everything, and is cheap enough to ask every frame.
- Settings must be listed in `Settings` defaults or they will not load. Test-only switches are named for what they
  turn off and default to the shipped behaviour.
- Never revert someone else's change (another assistant also edits this repo). Rebase on `origin/main` before pushing.

## 4. Phone performance rules

- GL Compatibility on Android: positional light shadows are off on phones; the player's headlamp is the only
  shadowed local light (short 26 m reach). Fixed lamps: at most `Stage.FIXTURE_BUDGET` light the world at once.
- Extra cameras (the drone screens) re-draw the scene: give them a cull mask and no shadows. There is no rear-view mirror:
  it was removed because its second render cost frame time; do not add it back. Layers (`RenderLayers`): bit 15 the player's car (`CockpitLamps`), 16 ground,
  17 small props/particles, 18 sun, 19 video screens, 20 skid depth. Bits above 19 are invisible to normal cameras.
- Prefer MultiMesh / one draw for repeated things, `visibility_range` for distance, glow quads instead of lights,
  and simplified shadow proxies for heavy shapes.
- Heat throttles the phone after a few minutes (about 39-40 C battery): compare performance only with the
  benchmark's cool-down and temperature columns, never one hot run against one cool run.
- Desktop probes (`tools/perf_probe`, add `--phonelike`) give draw, triangle and light counts only; desktop frame
  times mean nothing. Probe settings persist between runs: always pass every `--set=` you depend on.

## 5. Look and content rules

- Papercraft style: thick cut cards, printed dark cut edges, matte wrap lighting, tinted (never grey) shadows.
- All names, brands, cars and sponsors are fictional. No real logos, liveries or badges.
- Reference photos are visual guides only; never copy them into the game.
- Pop-up scenery and the windscreen rain/dust effect are signature features: keep them on, never trade them away for
  speed without asking.

## 6. Version, build and release steps

1. Commit work first, then `git fetch origin main && git rebase origin/main`.
2. Bump `config/version` in `project.godot` (one step per build sent to the owner).
3. Commit with a plain description of what changed and why.
4. Push the working branch (`wip/shadow-proxy` at present). Push to `main` **only when the owner says so**.
5. `tools/build_engine_16kb.sh` (once per machine: the stock 4.4.1 engine library is not lined up for 16 KB pages, which
   Google Play requires; the release script refuses such a bundle), then
   `tools/setup_android_build.sh` (once per checkout: installs the Gradle build template Google Play Billing needs), then
   `tools/stamp_build.sh`, then `godot --headless --export-debug Android build/PaperRally-<version>-test.apk`.
   Maven Central sometimes answers 429 (too many requests) in the cloud container: just run the export again.
6. Tell the owner what to test on the phone and which benchmark to run.

- The Debug tab and pause-menu Debug log are hidden from players: tap the Paper Rally logo on the title screen (not the
  "tap to start" page) **7 times** to show them until the app closes (`docs/debug-menu.md`). Keep new test and debug tools behind this unlock.

- The game is free with one "Full game" purchase. What is free or locked lives in `scripts/autoload/unlock.gd`
  (see `docs/monetisation.md`). Anything new that should be paid goes through `Unlock`, never a separate check.

## 7. Licences and data

- OmniVoice voice-pack weights are CC-BY-NC: never use them in promo material or a commercial release.
- Music and sound for promos need a commercial licence (for example Epidemic Sound) before use.
- Never put the owner's personal details in code, commits, logs or requests to outside services.

## 8. Working with the owner

- Ask clarifying questions before larger changes, as short multiple-choice questions in plain language.
- Show before/after screenshots for visual changes that trade looks for speed, and get approval first.
- Report results honestly, including what was not tested on the phone.
