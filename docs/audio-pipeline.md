# Audio test pipeline (offline renders + Gemini judge)

Goal: tune engine/surface sounds without a person listening to every build. I (Claude) can't hear audio; this gives me
repeatable renders, objective numbers and a second opinion from Gemini, which can.

## Pieces

| Tool | What it does |
| --- | --- |
| `tools/audio_scene.gd/.tscn` | Scripted driving scenes (`idle`, `ramp`, `pull`, `lift`, join with `+`) played through the real `Sfx` autoload. |
| `tools/render_audio.sh` | Renders a scene to WAV offline (Godot movie writer -> AVI -> ffmpeg), deterministic, no speakers. `tools/render_audio.sh out.wav pull gt4` |
| `tools/audio_metrics.py` | Octave-band tonal balance of candidates vs a reference (whole clip, quiet quarter, loud quarter). |
| `tools/audio_judge.py` | Sends the reference and candidate WAVs (loudness-matched) to Gemini with a fixed rubric; returns scores + suggested control changes as JSON. Key from `$GEMINI_API_KEY` or `$GEMINI_API_KEY_FILE`; never commit a key. |
| Settings > Audio > "Record engine test" | Plays the same scenes on the device and saves `audio_test_<set>.wav` (Downloads if allowed, else app storage) so phone/PC audio can go through the same judge. |

## How to use it

1. Render the candidates: `tools/render_audio.sh ...` (parallel is fine).
2. `python3 -I tools/audio_metrics.py ref.wav cand1.wav cand2.wav`
3. `python3 tools/audio_judge.py --model gemini-pro-latest --ref ref.wav --cand a.wav --cand b.wav --runs 3`
4. Change one control, repeat. Finish with a human listen.

## What the judge is and isn't good for (measured, not assumed)

* Scores are only meaningful **within one batch**: the same file scored 7.3 overall in one batch and 3.3 in another.
* Per-dimension scores for things I didn't change (e.g. shift transients) wandered between 1 and 8: treat single dimensions as noise.
* It is reliable for **catching bad extremes** (bark 90%, depth 100%, pitch 80% were clearly ranked worst) and for the
  direction it names repeatedly across runs (it asked for more depth/bark on every candidate).
* Run `--runs 3` or more, compare candidates in the same call, and never trust a single number.
* The objective metrics are a cheap guard (a muffled mix shows as large negative dB from 2 kHz up) but compare unmatched
  scenes, so they are a rough guide only.

## Caveats

* Reference clips are Epidemic Sound recordings (private, git-ignored `audio/trial/`, scratch folders). Sending them to a
  third-party AI service is a licensing question to check before regular use.
* Phone speakers barely reproduce the octave below ~150 Hz, so "depth" on a phone has to come from harmonics at 150-500 Hz.

## Engines

The four engines in `audio/engines/` come from Paper Racers (`tools/engines.py` there makes them) and `scripts/audio/engines.gd` says
which car has which. Change them there first, then copy them here, so that both games keep the same sounds. The 17 older voices in
`audio/el/engine/` and the engine loops in `audio/recorded/` are no longer used and are left out of the app by `export_presets.cfg`.

Set `loud` on a `LoopPlayer` for anything whose loudness changes while it plays. Never change `volume_db` on a playing sound and never
use Godot's 3D sound players: in Godot 4.4 both can stop the game with a memory fault (`scripts/audio/loop_player.gd` says why).
