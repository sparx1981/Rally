"""Ask Gemini to listen to our engine renders next to a real reference recording and score them on a fixed rubric.

Never put an API key in the repo: it is read from $GEMINI_API_KEY, or from the file named in $GEMINI_API_KEY_FILE.

    python3 tools/audio_judge.py --ref ref.wav --cand pull_a.wav [--cand pull_b.wav] [--runs 3] [--model gemini-2.5-pro]

Both clips are loudness-matched first so level differences don't bias the verdict. Output is JSON (also printed as a
short table). An LLM's ears are noisy, so use --runs >= 3 and treat the result as a relative A/B opinion, not absolute truth;
tools/audio_metrics.py gives the objective numbers that back it up.
"""

import argparse
import base64
import json
import os
import statistics
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

API = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"

DIMENSIONS = {
    "depth_low_end": "Chest-thump body and weight below ~250 Hz; how deep the idle and low revs feel.",
    "rasp_midrange": "Raspy, metallic intake/exhaust bark between 400 Hz and 2 kHz.",
    "top_end_sizzle": "Turbo / exhaust sizzle and edge above 2.5 kHz at high revs.",
    "firing_pulse": "At idle and low revs, are individual cylinder firings audible as a rhythmic chug (not a smooth hum)?",
    "load_contrast": "Does opening the throttle change the timbre (louder bark, more saturation) differently from just pitch changing?",
    "shift_transients": "Is there a short torque-cut dip or clunk at gear changes?",
    "lift_off_character": "On lift-off: turbo flutter / wastegate chirp, overrun burble and pops.",
    "clean_playback": "Free of loop seams, clicks, warbling crossfades, buzzing or obviously synthetic artefacts (10 = clean).",
    "overall_similarity": "How close the overall character is to the reference engine.",
}
CONTROLS = ["engine_depth", "engine_gain", "bank_choice", "low_shelf_gain", "low_pass_cutoff", "shift_cut_depth",
            "shift_cut_ms", "lift_flutter_level", "throttle_bark_amount", "pop_gain", "crossfade_width", "other"]

PROMPT = """You are an experienced motorsport sound designer reviewing the engine audio of a rally video game.
Audio 1 is the REFERENCE: a real recording of the engine we are trying to imitate (microphone placement and level differ,
ignore those). {n} further clip(s) follow, labelled CANDIDATE 1..{n}: they are rendered from the game with scripted driving
(idle, throttle ramps, gear changes with a short torque cut, lift-offs). Judge CHARACTER, not exact timing or loudness
(all clips were loudness-matched).

Score every candidate 1-10 on each dimension (10 = as good as or better than the real reference, 1 = absent/wrong):
{dims}

Then list up to 4 concrete changes ranked by expected benefit. Each change names ONE control from this list and a direction:
{controls}. Be specific and honest; if a clip is hard to judge, say so in 'caveats'. Do not invent features you cannot hear."""

SCHEMA = {
    "type": "OBJECT",
    "properties": {
        "candidates": {"type": "ARRAY", "items": {"type": "OBJECT", "properties": {
            "scores": {"type": "OBJECT", "properties": {k: {"type": "INTEGER"} for k in DIMENSIONS},
                       "required": list(DIMENSIONS)},
            "notes": {"type": "STRING"},
            "changes": {"type": "ARRAY", "items": {"type": "OBJECT", "properties": {
                "control": {"type": "STRING", "enum": CONTROLS},
                "direction": {"type": "STRING", "enum": ["increase", "decrease", "add", "remove"]},
                "reason": {"type": "STRING"}}, "required": ["control", "direction", "reason"]}},
        }, "required": ["scores", "notes", "changes"]}},
        "best_candidate": {"type": "INTEGER"},
        "caveats": {"type": "STRING"},
    },
    "required": ["candidates", "best_candidate", "caveats"],
}


def api_key():
    key = os.environ.get("GEMINI_API_KEY", "").strip()
    path = os.environ.get("GEMINI_API_KEY_FILE", "")
    if not key and path:
        key = open(path).read().strip()
    if not key:
        sys.exit("Set GEMINI_API_KEY or GEMINI_API_KEY_FILE")
    return key


def prepare(path, max_s=30.0):
    """Mono 24 kHz, loudness-matched, trimmed: small enough to send inline."""
    out = tempfile.NamedTemporaryFile(suffix=".wav", delete=False).name
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(path), "-t", str(max_s), "-ac", "1", "-ar", "24000",
                    "-af", "loudnorm=I=-22:TP=-2:LRA=11", out], check=True)
    data = open(out, "rb").read()
    os.unlink(out)
    return base64.b64encode(data).decode()


def call(model, parts, key, retries=4):
    body = {"contents": [{"parts": parts}],
            "generationConfig": {"temperature": 0.2, "responseMimeType": "application/json", "responseSchema": SCHEMA}}
    req = urllib.request.Request(API.format(model=model), data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json", "x-goog-api-key": key})
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(req, timeout=180) as r:
                reply = json.load(r)
            return json.loads(reply["candidates"][0]["content"]["parts"][0]["text"])
        except urllib.error.HTTPError as e:
            if e.code in (429, 500, 503) and attempt < retries - 1:
                time.sleep(4 * (attempt + 1))
                continue
            sys.exit(f"Gemini HTTP {e.code}: {e.read().decode()[:400]}")
    return None


def judge(ref, cands, model, runs):
    key = api_key()
    parts = [{"text": PROMPT.format(n=len(cands), dims="\n".join(f"- {k}: {v}" for k, v in DIMENSIONS.items()),
                                    controls=", ".join(CONTROLS))},
             {"text": "REFERENCE:"}, {"inline_data": {"mime_type": "audio/wav", "data": prepare(ref)}}]
    for i, c in enumerate(cands, 1):
        parts += [{"text": f"CANDIDATE {i}:"}, {"inline_data": {"mime_type": "audio/wav", "data": prepare(c)}}]
    return [r for r in (call(model, parts, key) for _ in range(runs)) if r]


def summarise(results, names):
    print(f"{len(results)} run(s)")
    for i, name in enumerate(names):
        print(f"\n== {name}")
        for dim in DIMENSIONS:
            vals = [r["candidates"][i]["scores"][dim] for r in results if i < len(r["candidates"])]
            if vals:
                spread = f" (+/-{statistics.pstdev(vals):.1f})" if len(vals) > 1 else ""
                print(f"  {dim:20s} {statistics.mean(vals):4.1f}{spread}")
        for r in results[:1]:
            print("  notes:", r["candidates"][i]["notes"])
        counts = {}
        for r in results:
            for ch in r["candidates"][i]["changes"]:
                counts[(ch["control"], ch["direction"])] = counts.get((ch["control"], ch["direction"]), 0) + 1
        print("  suggested changes (times named):", ", ".join(f"{c} {d} x{n}" for (c, d), n in sorted(counts.items(), key=lambda kv: -kv[1])))
    if len(names) > 1:
        wins = [sum(1 for r in results if r["best_candidate"] == i + 1) for i in range(len(names))]
        print("\nbest-candidate votes:", dict(zip(names, wins)))
    print("caveat:", results[0]["caveats"])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ref", required=True)
    ap.add_argument("--cand", action="append", required=True)
    ap.add_argument("--runs", type=int, default=3)
    ap.add_argument("--model", default="gemini-2.5-pro")
    ap.add_argument("--json", help="write full results here")
    a = ap.parse_args()
    results = judge(a.ref, a.cand, a.model, a.runs)
    if not results:
        sys.exit("no result")
    if a.json:
        json.dump(results, open(a.json, "w"), indent=1)
    summarise(results, [os.path.basename(c) for c in a.cand])


if __name__ == "__main__":
    main()
