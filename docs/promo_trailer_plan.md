# Paper Rally: trailer script and shot list (draft for approval)

Tone: starts calm and crafty, builds into fast action, ends on the postcard. No voice-over: music, sound effects and on-screen text only (so it works with sound off).
Formats: one 45 second widescreen trailer (Google Play and YouTube), plus three 15 second vertical cut-downs.

## Widescreen trailer, 45 seconds

| Time | Shot | Stage and look | What it shows | Capture |
|---|---|---|---|---|
| 0:00-0:04 | Pop-up scenery unfolds as the camera glides along a quiet road | Meadow or Pinewood, dawn, dry | The paper craft look and the pop-up trees | New: slow dolly shot (tool move "glide") |
| 0:04-0:07 | Close-up: headlights come on as the sun sets | Taiga, dusk | Lights and glow | New: wheel/lamp close camera and a time-of-day change |
| 0:07-0:11 | Trackside pass, car drives by, snow spray | Twilight Taiga, dusk snow | Mood shot, snow and sunset | Existing: "pass" |
| 0:11-0:14 | Cockpit view, dashboard and mirror, rain on the glass | Pinewood Deluge, rain | Cockpit, wipers, real mirror | Existing: "cockpit" |
| 0:14-0:17 | Birds lift off as the car passes | Meadow, day | Little surprises | Existing: "pass" on a stage with birds |
| 0:17-0:21 | Jump with the dolly-zoom | A stage with a ramp or crest | The air time effect | New: scripted jump moment, existing view |
| 0:21-0:24 | Mud and water ford spray | Forest or rallycross ford | Surfaces | New: close wheel camera |
| 0:24-0:28 | Rallycross start, cars side by side, joker lane split | Rallycross circuit, day | Racing with rivals | Existing: "front" and "orbit" |
| 0:28-0:32 | Night stadium, floodlights, crowd, video screens | Champions Stadium, night | Stadium, screens | Existing: "pass2" and "rise" |
| 0:32-0:35 | Hard hit on a barrier, panel flies off, slow motion | Any, dusk | Damage | New: scripted impact, slow motion |
| 0:35-0:38 | Tumbleweed rolls across; a snowman cut-in | Sand and snow stages | Humour | New: two short captures |
| 0:38-0:42 | Fast montage: four 1 second cuts of bonnet, low chase, far chase, slide | Mixed | Variety of views | Existing: views |
| 0:42-0:45 | Postcard result screen stamps in, title card | Results screen | The souvenir postcard and the logo | Screen capture, plus title card |

## On-screen text (one line per beat, 2 seconds each)
- "A rally game made of paper."
- "Every stage unfolds."
- "Day. Dusk. Night." (over the headlight shot)
- "Rain, snow and mud."
- "Race the rivals." (rallycross)
- "Every knock leaves a mark." (damage)
- "Collect the postcards." (end card), then the title and "Coming to Google Play".

## Music (needs a commercial licence)
- 0:00-0:20 gentle, warm acoustic or lo-fi build.
- 0:20-0:42 drums and bass come in with the action.
- A short stop at 0:32 for the slow-motion hit, then it lands back in for the end card.
- Sound effects: engine, wind, gravel, rain, splash, a paper "pop" on each unfold. Recorded in-game audio plus a few ElevenLabs effects.

## Vertical cut-downs (15 seconds each, 9:16)
1. **"Paper world":** pop-up scenery, headlights on, snow pass, postcard stamp.
2. **"Action":** jump, mud spray, slide, hit in slow motion.
3. **"Surprises":** birds, tumbleweed, snowman, stadium screens.

## Camera features (built in tools/promo_capture.gd)
Done: glide dolly, close lamp / wheel / tail cameras that travel with the car, the lights reveal (cockpit, the driver's hand, cut to outside), commands for lights, slow motion, a hit, a jump, time of day and loading another stage mid-list.
Also: ramp (trackside, car seen leaving the ground), camera clearance checks against trees, signs and fences. Jumps on rally stages are short hops (about 0.8 s) because the AI slows for the ramp. Still to do: screen captures of the postcard result and one menu; vertical framing (crop in the editor for now); a close camera for the dashboard and mirror (the cockpit view covers it).

## Before release: checks
- Music, effects and any voices must have a commercial licence for ads and store pages.
- Do not use the OmniVoice voice-pack weights (non-commercial).
- Footage should be real gameplay, not AI-generated fake gameplay.

## Cut v2 notes (feedback round)
- Labels use the game's own cardboard title plates (`tools/promo_labels.gd`), tilted and dropped in at the corners, never on the subtitle strip.
- No start-line footage except the concept shot. Races start mid-stage (`--start=500` and so on). Shots avoid crashes into solid scenery.
- Slow motion: `!slow=0.1` etc. (the game's own step, because `Engine.time_scale` does nothing under `--write-movie`). Used for the jump and the wheel.
- New capture commands: `!sweep=from/to/seconds` (time of day slides, 0 day, 1 dusk, 2 night), `!go` (release the cars when started with `--start=-1`), `!dmg=front|rear|left|right`, `!corner1[=metres]`, shots `handon` and `screen` (drone screen, High preset or above).
- The wheel shot is square on to the sidewall so the tyre printing reads (`--wheelwide=1` for the old wide angle).
- Assembly: `tools/promo_edit.py <recordings> <labels> <out.mp4>` cuts each clip by the frame marks in its log and joins them with wipes.
- Not yet done: fence smash-through, mud and water spray, stadium night wide, tumbleweed and snowman cut-ins, postcard capture, music and sound.

## Cut v3 notes (second feedback round)
- Opens on the game's own title art (logo and "A cut-and-fold rally game"), then the start-line cockpit. Ends on the same art with "Available on Google Play" (text plate until the official badge file is supplied) and "Polymorphic Studio".
- New capture options and commands: `--gap=` (space between cars), `--car=<id>` and `!car=<id>` (choose the player's car), `!stageid=<id>/TOD/WX/START`, `!slowjump=0.2` (slow motion from take-off to landing), `!fold` (folds the pop-up scenery flat so the shot shows it unfolding), shots `rise`, `side` (level side-on view for suspension), `frontclose` (close damage view). The grid hold keeps the wheel straight until `!go`, and the world's lights follow the driver's flick.
- The drone screen feed is raised to 1920x1080 with 4x anti-aliasing for the recording only.
- Known weak spots: the lake and canyon surface shots are partly blocked by a sign and an arch; the official Google Play badge is not in yet; no music or sound.

## Cut v4 notes (third feedback round)
- Day-dusk-night shortened (sweep 2.4 s) and ends on a close-up of the lit headlamp straight after the driver's hand flicks the switch.
- Brake glow: `!heat=1` holds the discs hot and fading slowly; used on the night wheel close-up. Suspension: shot `susp` dollies from a low side view over the driver's shoulder to the front suspension arms and spring.

## Cut v5 notes
- Lights stay off at nightfall (`!lights=off` forces all cars off); the driver's flick turns lamps and dash on.
- Legible-tyre wheel clip restored early; brake-glow clip re-shot mid-race at night and placed late.
- Suspension is one continuous dolly (`susp` shot, camera smoothed in car-relative space).

## Cut v6 notes
- Music: the game's own menu track (audio/music/menu_music.ogg) laid under the whole cut (`promo_edit.py ... <music file>`), 1 s fade in, 3 s fade out. Check the track's rights cover ads and store pages before publishing.
- Brake-glow shot replaced by `brake` shot: a yellow Mule Trophy brakes hard towards a low roadside camera at night on Meadow Run (`--opp=0 --car=mule --tod=2 --shots='!heat=1,!slow=0.6,brake:5'`).

## Cut v7 notes
- Wheel shot: car held on the grid, wheels turned by hand (`!spin=6`), brighter late-dusk light (`!sweep=1.3/1.3/0.05`), so the body stays still.
- New overhead shot `top` (canyon_long, `!hairpin=75,top:5.5`): `!hairpin` measures the road itself for the tightest bend with a climb/drop.
- New `drone` shot (champions_stadium, `!corner1=110,drone:5`): a drone chases the cars, then pans up to the big screens; cuts to the `screen` close-up (the picture only shows cars near the first corner).
- End card takes the official Google Play badge as a 6th argument to `promo_edit.py` (kept out of the repo). Music is the 5th argument.

## Cut v8 notes
- Wheel shot: the brake calliper no longer turns with the wheel (`docs/promo_wheel_caliper.patch`, applied only in the capture worktree; it splits the red calliper triangles out of the wheel mesh and parents them to the steer node). The wheel now starts static, eases into a spin, and kicks gravel out to the right (`!spin`, CPUParticles in `_update_gravel`).
- Jump: slow-motion is eased in and out (no stutter), starts only just before the lip, and the cars are clearly different (small light-blue open car in front, larger yellow estate behind).
- Brake shot: clip cropped (`TAIL`) so it ends as the car comes to a stop, before reversing.
- Drone: chase path kept, then a slow peel-off and a single blended move onto the video board. The screen feed only renders correctly with certain start/skip patterns (see `--start=200` + `!corner1=100`).
- Drone/screen: the stadium screen feed renders as a flat cream picture whenever the drone is the main camera (not caused by feed resolution, texture dumps or hold time; cause not found). The cut therefore dissolves from the drone's arrival at the board into the earlier `j_screen` clip, whose board shows the proper night picture from the same camera pose (`promo_edit.py` supports `(rec, shot, head, tail, dissolve)` pieces). New capture flags: `--feedhd=0|1|2`, `--dronehold=<s>`.

## Cut v9 notes
- Jump stutter: the car's world position only updates at the 60 Hz physics rate (only the body pose is interpolated), so scaling the sim step for slow motion made it move in jerks. The jump (and the new circuit gap jump) is now recorded in real time at 60 fps (`rec` with `--fps=60 --fixed-fps 60`, no `!slowjump`) and slowed 3x in `promo_edit.py` (`SLOW`, motion-interpolated).
- Landing: wheels no longer pass through the bodywork. `docs/promo_landing_sink.patch` limits the body's visual sink to 5 cm (`car.gd` `_sync_visual`); applied in the capture copy only, not pushed to the game.
- `docs/promo_wheel_caliper.patch` was applied to `wip/shadow-proxy`.
- New section after the drone: "Plus racing circuits" (Timberline Crest pack start in rain, Apex Ridge gap jump) and "And stadium events" (Turbine Hall duel: start, then orbit through the banked corner and arch). Labels 11 and 12 (`tools/promo_labels.gd`).

## Cut v10 notes
- Circuits section gains a Funnel Ring clip: bumper cam (car body hidden so only the road shows) under the bridge, then a smooth pull-back to a high chase cam through the corner and an overhead view across the bridge (`funnel` shot in `tools/promo_capture.gd`).
- "Working suspension" now ends on a close-up of the front-left spring (`suspspring` shot).
- Stadium section gains a short all-buggy clip racing to the base of the Turbine corkscrew (`cork` shot, `--entrants` hack).
- Known weak spot: the spring close-up is partly occluded by the nose panel/pod geometry.

## Cut v11 notes
- Suspension scene: the front-on spring close-up is gone. The side dolly is kept and now settles, smoothly, at a side-above view of the front-left spring (`--spoff=0.8/1.4/0.3 --spfov=40 --e6a=0.30 --e6b=0.62`), with the coil clear of the strut and pod.

## Cut v12 notes
- Suspension scene now runs over a real rough section of Pinewood (mud patches then a crest, `--start=3300`). The spring view is held in a steady frame that follows only the car's position and heading (`--level=1`, `--spoff=1.0/1.7/0.6 --spfov=48`), so body roll, spring travel and steering visibly move inside the picture instead of riding rigidly with the body. Last 12 frames trimmed.
- `!probe` now also lists a stage's features and loose-surface patches.

## Cut v13 notes
- Measured: in the real game the front spring only changes length by about 10 cm (0.60-0.70 m), too subtle on screen. For the video only, wheel/spring travel is multiplied by 4 (`PROMO_GAIN=4.0`, a capture-copy-only edit to `car.gd`: `wnode.position.y = ... + travel * pgain`). The game itself is unchanged. Camera is slightly tighter (`--spoff=0.9/1.4/0.4 --spfov=38`).
- `--springlog=1` prints the spring length per frame.

## Cut v14 notes
- Brake-disc glow shot: the car no longer slides. The old shot applied handbrake 0.5 and steering 0.35, which measured 20-75 degrees of sideways slip. It is now straight hard braking (`--bhand=0 --bsteer=0` defaults), slip under 1 degree. `--slog=1` prints slip angle. Clip trimmed to end as the car stops (TAIL 62).

## Cut v15 notes
- Label 10 now reads "WITH WORKING SUSPENSION".
- New "AND DYNAMIC AERO" scene (`aero` shot) straight after the suspension scene: chase cam follows a big-winged car (`wraith`) on Timber into a hairpin; the shot takes over for a straight-line hard brake (`--abr=0.6`, the AI driver only brakes lightly), the camera settles on the rear wing as its flap tips up, and the driver takes over again for the corner. `--hps/--alead/--arel` set the hairpin, braking start and release speed; `--alog=1` logs braking. `!probe` also lists hairpins.
- Corkscrew buggies: same shot, re-recorded with the twin rear fans capped at 20 rad/s (`PROMO_FAN=20`, capture-copy-only edit to `car.gd`) so the 30 fps video shows them turning rather than aliasing. Cars and camera match the previous take.
